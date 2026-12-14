import 'package:flutter/material.dart';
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
              final items = [...plan.items]..sort((a, b) => a.time.compareTo(b.time));
              final faits = items.where((i) => statut.containsKey(i.id)).length;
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
                                  questionsDejaPosees: envois.any((e) =>
                                      (e['answers'] as Map?)?.isNotEmpty ?? false),
                                ),
                              )),
                    ),
                  const SizedBox(height: 16),
                  const Text(PhrasesFigees.aucunAvis,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Couleurs.texteDoux)),
                ],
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
