import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/db.dart';
import '../theme.dart';
import 'plan_editor.dart';

/// Écran 2 du soignant : les envois d'un patient, alertes ouvertes en premier.
class CaregiverPatient extends StatelessWidget {
  final String caregiverId;
  final String patientId;
  final String patientName;
  const CaregiverPatient({
    super.key,
    required this.caregiverId,
    required this.patientId,
    required this.patientName,
  });

  static const _libelles = {
    'pris': 'Pris',
    'pas_pris': 'Pas pris',
    'fait': 'Mesure notée',
    'manque': 'Manqué',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(patientName, style: const TextStyle(fontWeight: FontWeight.w600)),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.edit_note),
            label: const Text('Plan de suivi'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => PlanEditor(caregiverId: caregiverId, patientId: patientId),
            )),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
            stream: Db.patientEntries(caregiverId, patientId),
            builder: (context, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final docs = snap.data!;
              final ouvertes =
                  docs.where((d) => d.data()['alert'] == true && d.data()['handled'] != true);
              final autres = docs.where((d) => !ouvertes.contains(d));
              if (docs.isEmpty) {
                return const Center(
                    child: Text('Aucun envoi pour l\'instant.',
                        style: TextStyle(color: Couleurs.texteDoux)));
              }
              return ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  for (final d in ouvertes) _carteAlerte(d),
                  if (ouvertes.isNotEmpty) const SizedBox(height: 12),
                  const Text('Derniers envois',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  for (final d in autres) _ligneEnvoi(d.data()),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _carteAlerte(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final raisons = List<String>.from(d['alertReasons'] as List? ?? []);
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Couleurs.alerte, width: 2),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('ALERTE · règle fixée par vous',
                style: TextStyle(
                    color: Couleurs.alerte, fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            for (final r in raisons) Text(r, style: const TextStyle(fontSize: 15)),
            const SizedBox(height: 8),
            _details(d),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () => Db.markHandled(caregiverId, patientId, doc.id),
                child: const Text('Marquer traitée'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _ligneEnvoi(Map<String, dynamic> d) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(padding: const EdgeInsets.all(14), child: _details(d)),
    );
  }

  Widget _details(Map<String, dynamic> d) {
    final quand = (d['createdAt'] as Timestamp?)?.toDate();
    final valeur = d['value'] as num?;
    final reponses = Map<String, dynamic>.from(d['answers'] as Map? ?? {});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${d['label']} (${d['scheduledTime']}) — ${_libelles[d['status']] ?? d['status']}'
          '${valeur != null ? ' : $valeur ${d['unit'] ?? ''}' : ''}',
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
        if (quand != null)
          Text('Envoyé le ${quand.day}/${quand.month} à ${quand.hour} h ${quand.minute.toString().padLeft(2, '0')}',
              style: const TextStyle(fontSize: 12, color: Couleurs.texteDoux)),
        for (final e in reponses.entries)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('${e.key} → ${e.value}', style: const TextStyle(fontSize: 14)),
          ),
      ],
    );
  }
}
