import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'package:flutter/services.dart';

import '../models.dart';
import '../services/db.dart';
import '../theme.dart';
import 'caregiver_patient.dart';
import 'compte.dart';

/// Écran 1 du soignant : ses patients, triés par priorité.
/// Alerte = une de SES règles a été déclenchée. Sans nouvelles = aucun envoi depuis 24 h.
class CaregiverHome extends StatelessWidget {
  final String uid;
  final Map<String, dynamic> profil;
  const CaregiverHome({super.key, required this.uid, required this.profil});

  static int _rang(Map<String, dynamic> p) {
    if (p['hasOpenAlert'] == true) return 0;
    final dernier = (p['lastEntryAt'] as Timestamp?)?.toDate();
    if (dernier == null || DateTime.now().difference(dernier).inHours >= 24) return 1;
    return 2;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes patients', style: TextStyle(fontWeight: FontWeight.w600)),
        actions: [
          MenuCompte(uid: uid, role: 'soignant'),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
            stream: Db.myPatients(uid),
            builder: (context, snap) {
              final tous = [...?snap.data];
              final demandes =
                  tous.where((d) => statutLien(d.data()) == 'en_attente').toList();
              final patients = tous.where((d) => statutLien(d.data()) == 'accepte').toList()
                ..sort((a, b) => _rang(a.data()).compareTo(_rang(b.data())));
              return ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        color: Couleurs.vertPale, borderRadius: BorderRadius.circular(14)),
                    child: Row(
                      children: [
                        const Icon(Icons.vpn_key_outlined, color: Couleurs.vert),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text('Un code par patient, valable 7 jours, '
                              'utilisable une seule fois.'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => _inviter(context),
                          child: const Text('Inviter un patient'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (demandes.isNotEmpty) ...[
                    const Text('Demandes en attente',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    for (final d in demandes) _LigneDemande(doc: d),
                    const SizedBox(height: 16),
                    const Text('Mes patients',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                  ],
                  if (snap.hasData && patients.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Aucun patient pour l\'instant. Touchez « Inviter un patient ».',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Couleurs.texteDoux)),
                    ),
                  for (final p in patients) _LignePatient(caregiverId: uid, doc: p),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _inviter(BuildContext context) async {
    String code;
    try {
      code = await Db.creerInvitation(uid, (profil['name'] as String?) ?? 'Votre soignant');
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Le code n\'a pas pu être créé. Vérifiez votre connexion.')));
      return;
    }
    if (!context.mounted) return;
    final fin = DateTime.now().add(dureeInvitation);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Code pour votre patient'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SelectableText(code,
                style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: 6)),
            const SizedBox(height: 12),
            Text(
              'Valable jusqu\'au ${fin.day}/${fin.month}/${fin.year}, pour un seul patient. '
              'Vous devrez accepter sa demande avant de voir ses données.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: code)),
            child: const Text('Copier'),
          ),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Fermer')),
        ],
      ),
    );
  }
}

/// Un patient a utilisé un code : le soignant accepte ou refuse.
class _LigneDemande extends StatelessWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  const _LigneDemande({required this.doc});

  @override
  Widget build(BuildContext context) {
    final d = doc.data();
    return Card(
      elevation: 0,
      color: Couleurs.orangePale,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${d['name'] ?? 'Patient'}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  Text('Code utilisé : ${d['inviteCode'] ?? '—'}',
                      style: const TextStyle(color: Couleurs.texteDoux)),
                ],
              ),
            ),
            TextButton(
              onPressed: () => Db.deciderDemande(doc.id, false),
              child: const Text('Refuser'),
            ),
            const SizedBox(width: 4),
            FilledButton(
              onPressed: () => Db.deciderDemande(doc.id, true),
              child: const Text('Accepter'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LignePatient extends StatelessWidget {
  final String caregiverId;
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  const _LignePatient({required this.caregiverId, required this.doc});

  @override
  Widget build(BuildContext context) {
    final d = doc.data();
    final (texte, fond, encre) = switch (CaregiverHome._rang(d)) {
      0 => ('Alerte', Couleurs.alerte, Colors.white),
      1 => ('Sans nouvelles', Couleurs.orangePale, Couleurs.orange),
      _ => ('Stable', const Color(0xFFD1FAE5), Couleurs.vertFonce),
    };
    final dernier = (d['lastEntryAt'] as Timestamp?)?.toDate();
    return Card(
      elevation: 0,
      color: d['hasOpenAlert'] == true ? Couleurs.alertePale : Colors.white,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        minVerticalPadding: 14,
        title: Text('${d['name'] ?? 'Patient'}',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        subtitle: Text(dernier == null
            ? 'Aucun envoi'
            : 'Dernier envoi : ${dernier.day}/${dernier.month} à ${dernier.hour} h ${dernier.minute.toString().padLeft(2, '0')}'),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: fond, borderRadius: BorderRadius.circular(12)),
          child: Text(texte,
              style: TextStyle(color: encre, fontSize: 12, fontWeight: FontWeight.w600)),
        ),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => CaregiverPatient(
            caregiverId: caregiverId,
            patientId: doc.id,
            patientName: '${d['name'] ?? 'Patient'}',
          ),
        )),
      ),
    );
  }
}
