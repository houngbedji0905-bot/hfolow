import 'package:flutter/material.dart';

import '../models.dart';
import '../services/db.dart';
import '../templates.dart';
import '../theme.dart';

/// Le soignant écrit le plan : médicaments et mesures (heure, seuils), puis questions.
/// Aucun seuil n'existe tant que le soignant ne l'a pas saisi.
class PlanEditor extends StatefulWidget {
  final String caregiverId;
  final String patientId;
  const PlanEditor({super.key, required this.caregiverId, required this.patientId});

  @override
  State<PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends State<PlanEditor> {
  bool _charge = false;
  String _maladie = '';
  List<PlanItem> _items = [];
  List<Question> _questions = [];

  @override
  void initState() {
    super.initState();
    Db.planStream(widget.patientId).first.then((p) {
      if (!mounted) return;
      setState(() {
        _maladie = p.disease;
        _items = [...p.items];
        _questions = [...p.questions];
        _charge = true;
      });
    });
  }

  String _id() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);

  void _appliquerModele(Modele m) {
    setState(() {
      _maladie = m.nom;
      for (final it in m.items) {
        if (!_items.any((e) => e.label == it.label)) {
          _items.add(PlanItem(
              id: _id() + it.id, type: it.type, label: it.label, time: it.time, unit: it.unit));
        }
      }
      for (final q in m.questions) {
        if (!_questions.any((e) => e.text == q.text)) {
          _questions.add(Question(id: _id() + q.id, text: q.text));
        }
      }
    });
  }

  Future<void> _editerElement([PlanItem? existant]) async {
    final res = await showDialog<PlanItem>(
      context: context,
      builder: (_) => _DialogueElement(existant: existant, nouvelId: _id()),
    );
    if (res == null) return;
    setState(() {
      final i = _items.indexWhere((e) => e.id == res.id);
      if (i >= 0) {
        _items[i] = res;
      } else {
        _items.add(res);
      }
    });
  }

  Future<void> _editerQuestion([Question? existante]) async {
    final res = await showDialog<Question>(
      context: context,
      builder: (_) => _DialogueQuestion(existante: existante, nouvelId: _id()),
    );
    if (res == null) return;
    setState(() {
      final i = _questions.indexWhere((e) => e.id == res.id);
      if (i >= 0) {
        _questions[i] = res;
      } else {
        _questions.add(res);
      }
    });
  }

  Future<void> _enregistrer() async {
    await Db.savePlan(widget.patientId, widget.caregiverId,
        CarePlan(disease: _maladie, items: _items, questions: _questions));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Plan enregistré. Les rappels du patient sont mis à jour.')));
    Navigator.of(context).pop();
  }

  String _seuils(PlanItem it) {
    if (!it.isMesure) return 'Médicament';
    if (it.low == null && it.high == null) return 'Mesure · aucun seuil';
    return 'Mesure · seuils ${it.low ?? '—'} à ${it.high ?? '—'} ${it.unit ?? ''}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Plan de suivi')),
      floatingActionButton: _charge
          ? FloatingActionButton.extended(
              onPressed: _enregistrer, icon: const Icon(Icons.save), label: const Text('Enregistrer'))
          : null,
      body: !_charge
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                  children: [
                    DropdownMenu<Modele>(
                      width: 360,
                      label: const Text('Partir d\'un modèle de maladie'),
                      dropdownMenuEntries: [
                        for (final m in modeles) DropdownMenuEntry(value: m, label: m.nom),
                      ],
                      onSelected: (m) {
                        if (m != null) _appliquerModele(m);
                      },
                    ),
                    if (_maladie.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('Suivi : $_maladie',
                            style: const TextStyle(color: Couleurs.texteDoux)),
                      ),
                    const SizedBox(height: 24),
                    _titre('Rappels quotidiens', () => _editerElement()),
                    for (final it in _items)
                      Card(
                        elevation: 0,
                        color: Colors.white,
                        child: ListTile(
                          title: Text('${it.time} · ${it.label}'),
                          subtitle: Text(_seuils(it)),
                          onTap: () => _editerElement(it),
                          trailing: IconButton(
                            tooltip: 'Retirer',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => setState(() => _items.remove(it)),
                          ),
                        ),
                      ),
                    const SizedBox(height: 24),
                    _titre('Questions (une fois par jour)', () => _editerQuestion()),
                    for (final q in _questions)
                      Card(
                        elevation: 0,
                        color: Colors.white,
                        child: ListTile(
                          title: Text(q.text),
                          subtitle: Text(q.alertIf == null
                              ? 'Aucune alerte'
                              : 'Alerte si « ${q.alertIf} »'),
                          onTap: () => _editerQuestion(q),
                          trailing: IconButton(
                            tooltip: 'Retirer',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => setState(() => _questions.remove(q)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _titre(String texte, VoidCallback ajouter) => Row(
        children: [
          Expanded(
              child:
                  Text(texte, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
          TextButton.icon(onPressed: ajouter, icon: const Icon(Icons.add), label: const Text('Ajouter')),
        ],
      );
}

class _DialogueElement extends StatefulWidget {
  final PlanItem? existant;
  final String nouvelId;
  const _DialogueElement({required this.existant, required this.nouvelId});

  @override
  State<_DialogueElement> createState() => _DialogueElementState();
}

class _DialogueElementState extends State<_DialogueElement> {
  late String _type = widget.existant?.type ?? 'med';
  late final _label = TextEditingController(text: widget.existant?.label ?? '');
  late final _unite = TextEditingController(text: widget.existant?.unit ?? '');
  late final _bas = TextEditingController(text: widget.existant?.low?.toString() ?? '');
  late final _haut = TextEditingController(text: widget.existant?.high?.toString() ?? '');
  late TimeOfDay _heure = widget.existant == null
      ? const TimeOfDay(hour: 8, minute: 0)
      : TimeOfDay(hour: widget.existant!.hour, minute: widget.existant!.minute);

  double? _nombre(TextEditingController c) =>
      double.tryParse(c.text.replaceAll(',', '.').trim());

  @override
  Widget build(BuildContext context) {
    final hhmm =
        '${_heure.hour.toString().padLeft(2, '0')}:${_heure.minute.toString().padLeft(2, '0')}';
    return AlertDialog(
      title: Text(widget.existant == null ? 'Nouveau rappel' : 'Modifier le rappel'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'med', label: Text('Médicament')),
                ButtonSegment(value: 'mesure', label: Text('Mesure')),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _label,
              decoration: InputDecoration(
                  labelText: _type == 'med' ? 'Médicament et dose prescrite' : 'Mesure'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.schedule),
              label: Text('Heure : $hhmm'),
              onPressed: () async {
                final t = await showTimePicker(context: context, initialTime: _heure);
                if (t != null) setState(() => _heure = t);
              },
            ),
            if (_type == 'mesure') ...[
              const SizedBox(height: 12),
              TextField(controller: _unite, decoration: const InputDecoration(labelText: 'Unité')),
              const SizedBox(height: 12),
              const Text('Seuils d\'alerte (facultatifs, fixés par vous)',
                  style: TextStyle(color: Couleurs.texteDoux)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                    child: TextField(
                        controller: _bas,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Seuil bas'))),
                const SizedBox(width: 12),
                Expanded(
                    child: TextField(
                        controller: _haut,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Seuil haut'))),
              ]),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () {
            if (_label.text.trim().isEmpty) return;
            final mesure = _type == 'mesure';
            Navigator.pop(
              context,
              PlanItem(
                id: widget.existant?.id ?? widget.nouvelId,
                type: _type,
                label: _label.text.trim(),
                time: hhmm,
                unit: mesure && _unite.text.trim().isNotEmpty ? _unite.text.trim() : null,
                low: mesure ? _nombre(_bas) : null,
                high: mesure ? _nombre(_haut) : null,
              ),
            );
          },
          child: const Text('OK'),
        ),
      ],
    );
  }
}

class _DialogueQuestion extends StatefulWidget {
  final Question? existante;
  final String nouvelId;
  const _DialogueQuestion({required this.existante, required this.nouvelId});

  @override
  State<_DialogueQuestion> createState() => _DialogueQuestionState();
}

class _DialogueQuestionState extends State<_DialogueQuestion> {
  late final _texte = TextEditingController(text: widget.existante?.text ?? '');
  late String _alerte = widget.existante?.alertIf ?? 'aucune';

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Question oui / non'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _texte,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Question posée au patient'),
          ),
          const SizedBox(height: 12),
          const Text('M\'alerter si la réponse est :', style: TextStyle(color: Couleurs.texteDoux)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'aucune', label: Text('Jamais')),
              ButtonSegment(value: 'oui', label: Text('Oui')),
              ButtonSegment(value: 'non', label: Text('Non')),
            ],
            selected: {_alerte},
            onSelectionChanged: (s) => setState(() => _alerte = s.first),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () {
            if (_texte.text.trim().isEmpty) return;
            Navigator.pop(
              context,
              Question(
                id: widget.existante?.id ?? widget.nouvelId,
                text: _texte.text.trim(),
                alertIf: _alerte == 'aucune' ? null : _alerte,
              ),
            );
          },
          child: const Text('OK'),
        ),
      ],
    );
  }
}
