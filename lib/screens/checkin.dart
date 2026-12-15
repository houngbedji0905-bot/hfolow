import 'package:flutter/material.dart';

import '../models.dart';
import '../safety.dart';
import '../services/db.dart';
import '../services/reminders.dart';
import '../services/voix.dart';
import '../theme.dart';

/// LE parcours patient, en 3 étapes :
///   1. Pris / Pas pris / +15 min (ou la valeur d'une mesure)
///   2. Les questions du soignant (une fois par jour)
///   3. Envoyé au soignant
/// Les seuils sont ceux du soignant ; l'application n'interprète rien pour le patient.
class CheckInScreen extends StatefulWidget {
  final String uid;
  final String caregiverId;
  final String urgence;
  final PlanItem item;
  final List<Question> questions;
  final bool questionsDejaPosees;

  /// Réponse déjà donnée depuis la notification (« pris » ou « pas_pris ») :
  /// l'écran s'ouvre directement sur les questions du soignant.
  final String? statutInitial;

  const CheckInScreen({
    super.key,
    required this.uid,
    required this.caregiverId,
    required this.urgence,
    required this.item,
    required this.questions,
    required this.questionsDejaPosees,
    this.statutInitial,
  });

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  int _etape = 1;
  String? _statut;
  double? _valeur;
  final _champValeur = TextEditingController();
  final Map<String, String> _reponses = {};
  bool _envoi = false;
  bool _alerte = false;

  List<Question> get _questions => widget.questionsDejaPosees ? const [] : widget.questions;

  @override
  void initState() {
    super.initState();
    final s = widget.statutInitial;
    if (s != null) {
      _statut = s;
      _etape = 2;
      if (_questions.isEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _envoyer());
      }
    }
  }

  @override
  void dispose() {
    Voix.arreter();
    _champValeur.dispose();
    super.dispose();
  }

  String get _texteRappel =>
      widget.item.isMesure ? 'Notez votre mesure : ${widget.item.label}' : 'Prenez : ${widget.item.label}';

  void _choisirStatut(String s) {
    setState(() {
      _statut = s;
      _etape = 2;
    });
    if (_questions.isEmpty) _envoyer();
  }

  void _validerMesure() {
    final v = double.tryParse(_champValeur.text.replaceAll(',', '.').trim());
    if (v == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Entrez une valeur en chiffres.')));
      return;
    }
    _valeur = v;
    _choisirStatut('fait');
  }

  Future<void> _reporter() async {
    await Reminders.snooze(widget.item);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Nouveau rappel dans 15 minutes.')));
    Navigator.of(context).pop();
  }

  String _nombre(double v) =>
      (v == v.roundToDouble() ? v.toInt().toString() : v.toString()).replaceAll('.', ',');

  /// Raisons factuelles, fondées uniquement sur les règles écrites par le soignant.
  List<String> _raisons() {
    final r = <String>[];
    final it = widget.item;
    final v = _valeur;
    final u = it.unit ?? '';
    if (v != null && it.low != null && v < it.low!) {
      r.add('${it.label} ${_nombre(v)} $u, sous le seuil bas fixé (${_nombre(it.low!)}).');
    }
    if (v != null && it.high != null && v > it.high!) {
      r.add('${it.label} ${_nombre(v)} $u, au-dessus du seuil haut fixé (${_nombre(it.high!)}).');
    }
    for (final q in _questions) {
      if (q.alertIf != null && _reponses[q.id] == q.alertIf) {
        r.add('Réponse « ${q.alertIf} » à : ${q.text}');
      }
    }
    return r;
  }

  Future<void> _envoyer() async {
    setState(() => _envoi = true);
    final raisons = _raisons();
    final reponses = {
      for (final q in _questions)
        if (_reponses[q.id] != null) q.text: _reponses[q.id]!,
    };
    await Db.sendEntry(
      patientUid: widget.uid,
      caregiverId: widget.caregiverId,
      item: widget.item,
      status: _statut!,
      value: _valeur,
      answers: reponses,
      alertReasons: raisons,
    );
    if (!mounted) return;
    setState(() {
      _alerte = raisons.isNotEmpty;
      _envoi = false;
      _etape = 3;
    });
  }

  @override
  Widget build(BuildContext context) {
    final nbEtapes = _questions.isEmpty ? 2 : 3;
    final numero = _etape == 3 ? nbEtapes : (_etape == 2 && _questions.isEmpty ? 2 : _etape);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: _etape != 3,
        title: Text('Étape $numero sur $nbEtapes', style: const TextStyle(fontSize: 15)),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: numero / nbEtapes,
                  minHeight: 8,
                  backgroundColor: const Color(0xFFD1FAE5),
                ),
              ),
              const SizedBox(height: 20),
              Expanded(child: _contenu()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _contenu() {
    if (_envoi || (_etape == 2 && _questions.isEmpty)) {
      return const Center(child: CircularProgressIndicator());
    }
    return switch (_etape) { 1 => _etapePrise(), 2 => _etapeQuestions(), _ => _etapeEnvoye() };
  }

  Widget _etapePrise() {
    final it = widget.item;
    return ListView(
      children: [
        Text('Rappel de ${it.time.replaceFirst(':', ' h ')}',
            style: const TextStyle(fontSize: 15, color: Couleurs.texteDoux)),
        const SizedBox(height: 6),
        Text(it.label, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
        Align(alignment: Alignment.centerLeft, child: BoutonEcouter(texte: _texteRappel)),
        const SizedBox(height: 16),
        if (!it.isMesure) ...[
          FilledButton(onPressed: () => _choisirStatut('pris'), child: const Text('Pris')),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: () => _choisirStatut('pas_pris'), child: const Text('Pas pris')),
        ] else ...[
          TextField(
            controller: _champValeur,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 22),
            decoration: InputDecoration(labelText: 'Votre mesure', suffixText: it.unit),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _validerMesure, child: const Text('Continuer')),
        ],
        const SizedBox(height: 10),
        TextButton(onPressed: _reporter, child: const Text('Me le rappeler dans 15 minutes')),
      ],
    );
  }

  Widget _etapeQuestions() {
    final toutRepondu = _questions.every((q) => _reponses[q.id] != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Questions de votre soignant',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        const Text('Vos réponses lui sont envoyées.',
            style: TextStyle(fontSize: 15, color: Couleurs.texteDoux)),
        Align(
          alignment: Alignment.centerLeft,
          child: BoutonEcouter(
            texte: _questions.map((q) => q.text).join('. '),
            libelle: 'Écouter les questions',
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView(
            children: [
              for (final q in _questions)
                Card(
                  elevation: 0,
                  color: Colors.white,
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(q.text,
                                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
                            ),
                            IconButton(
                              tooltip: 'Écouter',
                              onPressed: () => Voix.lire(q.text),
                              icon: const Icon(Icons.volume_up_outlined),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SegmentedButton<String>(
                          emptySelectionAllowed: true,
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: 'oui', label: Text('Oui')),
                            ButtonSegment(value: 'non', label: Text('Non')),
                          ],
                          selected: {if (_reponses[q.id] != null) _reponses[q.id]!},
                          onSelectionChanged: (s) => setState(() {
                            if (s.isEmpty) {
                              _reponses.remove(q.id);
                            } else {
                              _reponses[q.id] = s.first;
                            }
                          }),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        FilledButton.icon(
          onPressed: toutRepondu ? _envoyer : null,
          icon: const Icon(Icons.send),
          label: const Text('Envoyer à mon soignant'),
        ),
      ],
    );
  }

  Widget _etapeEnvoye() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 32),
        const CircleAvatar(
          radius: 44,
          backgroundColor: Color(0xFFD1FAE5),
          child: Icon(Icons.check, size: 44, color: Couleurs.vert),
        ),
        const SizedBox(height: 16),
        const Text('C\'est envoyé',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        Text(
          // Même phrase figée, alerte ou non : aucune interprétation pour le patient.
          _alerte ? PhrasesFigees.transmise(widget.urgence) : PhrasesFigees.envoye(widget.urgence),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, color: Couleurs.texteDoux),
        ),
        Center(
          child: BoutonEcouter(
            texte: 'C\'est envoyé. ${_alerte ? PhrasesFigees.transmise(widget.urgence) : PhrasesFigees.envoye(widget.urgence)}',
          ),
        ),
        const Spacer(),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Retour à ma journée'),
        ),
      ],
    );
  }
}
