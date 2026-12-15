import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models.dart';
import '../safety.dart';
import '../services/db.dart';
import '../services/reminders.dart';
import '../theme.dart';
import 'checkin.dart';
import 'compte.dart';

/// Écran unique du patient : la journée, dans l'ordre des heures.
class PatientToday extends StatefulWidget {
  final String uid;
  final Map<String, dynamic> profil;
  const PatientToday({super.key, required this.uid, required this.profil});

  @override
  State<PatientToday> createState() => _PatientTodayState();
}

class _PatientTodayState extends State<PatientToday> {
  String? _signaturePlan;
  final Set<String> _manquesEnvoyes = {};
  final Set<String> _alertesStockMontrees = {};
  StreamSubscription<NotificationResponse>? _abonnement;

  /// Réponse à une notification, traitée dès que le plan et les envois du jour sont chargés.
  NotificationResponse? _reponseATraiter;
  bool _traitementPrevu = false;

  @override
  void initState() {
    super.initState();
    _reponseATraiter = Reminders.reponseDeDemarrage;
    Reminders.reponseDeDemarrage = null;
    _abonnement = Reminders.reponses.listen((r) {
      if (mounted) setState(() => _reponseATraiter = r);
    });
  }

  @override
  void dispose() {
    _abonnement?.cancel();
    super.dispose();
  }

  /// Bouton « Pris », « Pas pris » ou « +15 min » touché dans la notification.
  Future<void> _traiterNotification(
      NotificationResponse r, CarePlan plan, Map<String, String> statut, bool questionsDejaPosees) async {
    PlanItem? trouve;
    for (final i in plan.items) {
      if (i.id == r.payload) trouve = i;
    }
    if (trouve == null) return;
    final PlanItem item = trouve;
    final messager = ScaffoldMessenger.of(context);
    final navigateur = Navigator.of(context);
    if (statut.containsKey(item.id)) {
      messager.showSnackBar(SnackBar(content: Text('${item.label} : déjà enregistré aujourd\'hui.')));
      return;
    }
    final action = r.actionId;
    if (action == Reminders.actionReporter) {
      await Reminders.snooze(item);
      messager.showSnackBar(const SnackBar(content: Text('Nouveau rappel dans 15 minutes.')));
      return;
    }
    final direct = (action == Reminders.actionPris || action == Reminders.actionPasPris) && !item.isMesure;
    final resteQuestions = plan.questions.isNotEmpty && !questionsDejaPosees;
    if (direct && !resteQuestions) {
      await Db.sendEntry(
          patientUid: widget.uid, caregiverId: _caregiverId, item: item, status: action!);
      HapticFeedback.mediumImpact();
      messager.showSnackBar(SnackBar(
          content: Text(action == Reminders.actionPris
              ? '« Pris » enregistré et envoyé à votre soignant.'
              : '« Pas pris » enregistré et envoyé à votre soignant.')));
      return;
    }
    navigateur.push(MaterialPageRoute(
      builder: (_) => CheckInScreen(
        uid: widget.uid,
        caregiverId: _caregiverId,
        urgence: _urgence,
        item: item,
        questions: plan.questions,
        questionsDejaPosees: questionsDejaPosees,
        statutInitial: direct ? action : null,
      ),
    ));
  }

  /// Rappel de renouvellement : au plus une notification par jour et par médicament.
  void _verifierStocks(CarePlan plan, Map<String, Map<String, dynamic>> boites) {
    final aujourdhui = jourDe(DateTime.now());
    for (final label in _medicaments(plan)) {
      final cle = cleMedicament(label);
      final data = boites[cle];
      final stock = Stock.fromMap(data);
      if (stock == null) continue;
      final jours = stock.jours(_prisesParJour(plan, label));
      final dejaMontre = data?['alerteLe'] == aujourdhui || _alertesStockMontrees.contains('$aujourdhui-$cle');
      if (jours <= joursAvantRenouvellement && !dejaMontre) {
        _alertesStockMontrees.add('$aujourdhui-$cle');
        Reminders.renouvellement(label, jours);
        Db.noterAlerteStock(widget.uid, label);
      }
    }
  }

  static List<String> _medicaments(CarePlan plan) {
    final vus = <String>{};
    return [
      for (final it in plan.items)
        if (!it.isMesure && vus.add(cleMedicament(it.label))) it.label,
    ];
  }

  static int _prisesParJour(CarePlan plan, String label) => plan.items
      .where((i) => !i.isMesure && cleMedicament(i.label) == cleMedicament(label))
      .length;

  Future<void> _indiquerBoite(String label) async {
    final res = await showDialog<(int, int)>(
      context: context,
      builder: (_) => _DialogueBoite(label: label),
    );
    if (res == null) return;
    await Db.indiquerBoite(widget.uid, label, res.$1, res.$2);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Boîte de $label enregistrée.')));
  }

  String get _urgence => (widget.profil['emergencyNumber'] as String?) ?? '911';
  String get _caregiverId => widget.profil['caregiverId'] as String;

  /// Reprogramme les rappels seulement quand le plan change vraiment.
  void _synchroniserRappels(CarePlan plan) {
    final sig = plan.items.map((e) => '${e.id}@${e.time}:${e.label}').join('|');
    if (sig == _signaturePlan) return;
    _signaturePlan = sig;
    Reminders.scheduleDaily(plan);
  }

  /// Une prise sans réponse 60 minutes après l'heure prévue est enregistrée « manquée ».
  void _marquerManques(CarePlan plan, Set<String> faits) {
    final now = DateTime.now();
    for (final it in plan.items) {
      final prevue = DateTime(now.year, now.month, now.day, it.hour, it.minute);
      final cle = '${jourDe(now)}-${it.id}';
      if (!faits.contains(it.id) &&
          now.isAfter(prevue.add(const Duration(minutes: 60))) &&
          !_manquesEnvoyes.contains(cle)) {
        _manquesEnvoyes.add(cle);
        Db.sendEntry(
            patientUid: widget.uid, caregiverId: _caregiverId, item: it, status: 'manque');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final prenom = ((widget.profil['name'] as String?) ?? '').split(' ').first;
    return Scaffold(
      appBar: AppBar(
        title: Text('Bonjour $prenom', style: const TextStyle(fontWeight: FontWeight.w600)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Couleurs.alerte,
                minimumSize: const Size(0, 44),
              ),
              onPressed: () => launchUrl(Uri(scheme: 'tel', path: _urgence)),
              icon: const Icon(Icons.call),
              label: const Text('Urgence'),
            ),
          ),
          MenuCompte(uid: widget.uid, role: 'patient'),
        ],
      ),
      body: StreamBuilder<CarePlan>(
        stream: Db.planStream(widget.uid),
        builder: (context, planSnap) {
          final plan = planSnap.data;
          if (plan == null) return const Center(child: CircularProgressIndicator());
          _synchroniserRappels(plan);
          if (plan.items.isEmpty) {
            return const _Message(
                'Votre soignant n\'a pas encore préparé votre plan de suivi. '
                'Vos rappels apparaîtront ici.');
          }
          return StreamBuilder<List<Map<String, dynamic>>>(
            stream: Db.todayEntries(widget.uid),
            builder: (context, entSnap) {
              final envois = entSnap.data ?? [];
              final statut = <String, String>{
                for (final e in envois) (e['itemId'] as String): (e['status'] as String),
              };
              if (entSnap.hasData) _marquerManques(plan, statut.keys.toSet());
              final questionsDejaPosees =
                  envois.any((e) => (e['answers'] as Map?)?.isNotEmpty ?? false);
              final reponse = _reponseATraiter;
              if (entSnap.hasData && reponse != null && !_traitementPrevu) {
                _traitementPrevu = true;
                WidgetsBinding.instance.addPostFrameCallback((_) async {
                  _reponseATraiter = null;
                  if (mounted) await _traiterNotification(reponse, plan, statut, questionsDejaPosees);
                  _traitementPrevu = false;
                });
              }
              final items = [...plan.items]..sort((a, b) => a.time.compareTo(b.time));
              final faits = items.where((i) => statut.containsKey(i.id)).length;
              return StreamBuilder<Map<String, Map<String, dynamic>>>(
                stream: Db.stocks(widget.uid),
                builder: (context, stockSnap) {
              final boites = stockSnap.data ?? const <String, Map<String, dynamic>>{};
              if (stockSnap.hasData) _verifierStocks(plan, boites);
              final meds = _medicaments(plan);
              return ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text('$faits sur ${items.length} faits aujourd\'hui',
                      style: const TextStyle(fontSize: 15, color: Couleurs.texteDoux)),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: items.isEmpty ? 0 : faits / items.length,
                      minHeight: 8,
                      backgroundColor: const Color(0xFFD1FAE5),
                    ),
                  ),
                  const SizedBox(height: 16),
                  for (final it in items)
                    _Ligne(
                      item: it,
                      statut: statut[it.id],
                      onTap: statut.containsKey(it.id)
                          ? null
                          : () => Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => CheckInScreen(
                                  uid: widget.uid,
                                  caregiverId: _caregiverId,
                                  urgence: _urgence,
                                  item: it,
                                  questions: plan.questions,
                                  questionsDejaPosees: questionsDejaPosees,
                                ),
                              )),
                    ),
                  if (meds.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    const Text('Mes boîtes de médicaments',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    const Text('Pour être prévenu avant la fin d\'une boîte.',
                        style: TextStyle(fontSize: 13, color: Couleurs.texteDoux)),
                    const SizedBox(height: 8),
                    for (final label in meds)
                      _LigneBoite(
                        label: label,
                        stock: Stock.fromMap(boites[cleMedicament(label)]),
                        prisesParJour: _prisesParJour(plan, label),
                        onIndiquer: () => _indiquerBoite(label),
                      ),
                  ],
                  const SizedBox(height: 16),
                  const Text(PhrasesFigees.aucunAvis,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Couleurs.texteDoux)),
                ],
              );
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _Ligne extends StatelessWidget {
  final PlanItem item;
  final String? statut;
  final VoidCallback? onTap;
  const _Ligne({required this.item, required this.statut, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final (texte, couleur) = switch (statut) {
      'pris' => ('Pris', Couleurs.vert),
      'fait' => ('Fait', Couleurs.vert),
      'pas_pris' => ('Pas pris', Couleurs.orange),
      'manque' => ('Manqué', Couleurs.alerte),
      _ => ('À faire', Couleurs.texteDoux),
    };
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        minVerticalPadding: 14,
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: item.isMesure ? const Color(0xFFFFEDD5) : const Color(0xFFDBEAFE),
          child: Icon(item.isMesure ? Icons.monitor_heart_outlined : Icons.medication_outlined,
              color: item.isMesure ? const Color(0xFFC2410C) : const Color(0xFF1D4ED8)),
        ),
        title: Text(item.label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
        subtitle: Text(item.time.replaceFirst(':', ' h ')),
        trailing: onTap == null
            ? Text(texte, style: TextStyle(color: couleur, fontWeight: FontWeight.w600))
            : FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                onPressed: onTap,
                child: const Text('Répondre'),
              ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final String texte;
  const _Message(this.texte);
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(texte,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, color: Couleurs.texteDoux)),
        ),
      );
}

/// Une boîte de médicament : comprimés restants, jours restants, bouton pour une nouvelle boîte.
class _LigneBoite extends StatelessWidget {
  final String label;
  final Stock? stock;
  final int prisesParJour;
  final VoidCallback onIndiquer;
  const _LigneBoite({
    required this.label,
    required this.stock,
    required this.prisesParJour,
    required this.onIndiquer,
  });

  @override
  Widget build(BuildContext context) {
    final s = stock;
    final jours = s?.jours(prisesParJour);
    final bas = jours != null && jours <= joursAvantRenouvellement;
    final detail = s == null
        ? 'Boîte non indiquée'
        : '${s.restant} comprimé${s.restant > 1 ? 's' : ''} restant${s.restant > 1 ? 's' : ''}'
            ' · environ $jours jour${(jours ?? 0) > 1 ? 's' : ''}';
    return Card(
      elevation: 0,
      color: bas ? Couleurs.orangePale : Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        leading: Icon(Icons.inventory_2_outlined, color: bas ? Couleurs.orange : Couleurs.vert),
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
        subtitle: Text(bas ? '$detail · pensez à renouveler' : detail,
            style: TextStyle(color: bas ? Couleurs.orange : Couleurs.texteDoux)),
        trailing: TextButton(
          onPressed: onIndiquer,
          child: Text(s == null ? 'Indiquer' : 'Nouvelle boîte'),
        ),
      ),
    );
  }
}

/// Le patient indique sa boîte : nombre de comprimés et comprimés par prise.
class _DialogueBoite extends StatefulWidget {
  final String label;
  const _DialogueBoite({required this.label});

  @override
  State<_DialogueBoite> createState() => _DialogueBoiteState();
}

class _DialogueBoiteState extends State<_DialogueBoite> {
  final _comprimes = TextEditingController();
  final _parPrise = TextEditingController(text: '1');
  String? _erreur;

  @override
  void dispose() {
    _comprimes.dispose();
    _parPrise.dispose();
    super.dispose();
  }

  void _valider() {
    final n = int.tryParse(_comprimes.text.trim());
    final p = int.tryParse(_parPrise.text.trim());
    if (n == null || n <= 0 || n > 10000 || p == null || p <= 0 || p > 50) {
      setState(() => _erreur = 'Entrez des nombres entiers.');
      return;
    }
    Navigator.of(context).pop((n, p));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.label),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _comprimes,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Comprimés dans la boîte'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _parPrise,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Comprimés à chaque prise'),
          ),
          if (_erreur != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_erreur!, style: const TextStyle(color: Couleurs.alerte)),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Annuler')),
        FilledButton(onPressed: _valider, child: const Text('Enregistrer')),
      ],
    );
  }
}
