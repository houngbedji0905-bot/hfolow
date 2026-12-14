import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models.dart';

/// Tout l'accès aux données. Trois collections seulement :
///  users/{uid}      profil (rôle, nom, soignant lié, code soignant)
///  plans/{patient}  plan de suivi écrit par le soignant
///  entries/{id}     chaque envoi du patient (prise + réponses + mesure)
class Db {
  static final _fs = FirebaseFirestore.instance;
  static CollectionReference<Map<String, dynamic>> get users => _fs.collection('users');
  static CollectionReference<Map<String, dynamic>> get plans => _fs.collection('plans');
  static CollectionReference<Map<String, dynamic>> get entries => _fs.collection('entries');

  // ---------- Profils ----------

  static Stream<DocumentSnapshot<Map<String, dynamic>>> userStream(String uid) =>
      users.doc(uid).snapshots();

  static Future<void> createProfile({
    required String uid,
    required String name,
    required String role,
    required String emergencyNumber,
  }) async {
    final data = <String, dynamic>{
      'name': name,
      'role': role,
      'emergencyNumber': emergencyNumber,
      'createdAt': FieldValue.serverTimestamp(),
    };
    if (role == 'soignant') data['code'] = _nouveauCode();
    await users.doc(uid).set(data);
  }

  static String _nouveauCode() {
    const lettres = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(6, (_) => lettres[r.nextInt(lettres.length)]).join();
  }

  /// Relie un patient à son soignant grâce au code du soignant.
  /// Renvoie le nom du soignant, ou null si le code est inconnu.
  static Future<String?> linkCaregiver(String patientUid, String code) async {
    final q = await users
        .where('role', isEqualTo: 'soignant')
        .where('code', isEqualTo: code.trim().toUpperCase())
        .limit(1)
        .get();
    if (q.docs.isEmpty) return null;
    final soignant = q.docs.first;
    await users.doc(patientUid).update({
      'caregiverId': soignant.id,
      'caregiverName': soignant.data()['name'],
      'consentAt': FieldValue.serverTimestamp(),
    });
    return soignant.data()['name'] as String?;
  }

  // ---------- Plan ----------

  static Stream<CarePlan> planStream(String patientUid) =>
      plans.doc(patientUid).snapshots().map((d) => CarePlan.fromMap(d.data()));

  static Future<void> savePlan(String patientUid, String caregiverId, CarePlan plan) =>
      plans.doc(patientUid).set({
        ...plan.toMap(),
        'patientId': patientUid,
        'caregiverId': caregiverId,
        'updatedAt': FieldValue.serverTimestamp(),
      });

  // ---------- Envois du patient ----------

  static Stream<List<Map<String, dynamic>>> todayEntries(String patientUid) => entries
      .where('patientId', isEqualTo: patientUid)
      .where('day', isEqualTo: jourDe(DateTime.now()))
      .snapshots()
      .map((s) => s.docs.map((d) => d.data()).toList());

  static Future<void> sendEntry({
    required String patientUid,
    required String caregiverId,
    required PlanItem item,
    required String status, // 'pris', 'pas_pris', 'fait', 'manque'
    double? value,
    Map<String, String> answers = const {},
    List<String> alertReasons = const [],
  }) async {
    final batch = _fs.batch();
    batch.set(entries.doc(), {
      'patientId': patientUid,
      'caregiverId': caregiverId,
      'day': jourDe(DateTime.now()),
      'itemId': item.id,
      'label': item.label,
      'scheduledTime': item.time,
      'status': status,
      'value': value,
      'unit': item.unit,
      'answers': answers,
      'alert': alertReasons.isNotEmpty,
      'alertReasons': alertReasons,
      'handled': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
    final maj = <String, dynamic>{'lastEntryAt': FieldValue.serverTimestamp()};
    if (alertReasons.isNotEmpty) maj['hasOpenAlert'] = true;
    batch.update(users.doc(patientUid), maj);
    await batch.commit();
  }

  /// Suppression définitive des données de l'utilisateur (exigence Google Play).
  static Future<void> deleteMyData(String uid, String role) async {
    if (role == 'patient') {
      final mesEnvois = await entries.where('patientId', isEqualTo: uid).get();
      final docs = mesEnvois.docs;
      for (var i = 0; i < docs.length; i += 400) {
        final lot = _fs.batch();
        for (final d in docs.skip(i).take(400)) {
          lot.delete(d.reference);
        }
        await lot.commit();
      }
      await plans.doc(uid).delete();
    }
    await users.doc(uid).delete();
  }

  // ---------- Côté soignant ----------

  static Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> myPatients(String caregiverId) =>
      users.where('caregiverId', isEqualTo: caregiverId).snapshots().map((s) => s.docs);

  static Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> patientEntries(
          String caregiverId, String patientUid) =>
      entries
          .where('caregiverId', isEqualTo: caregiverId)
          .where('patientId', isEqualTo: patientUid)
          .snapshots()
          .map((s) {
        final docs = s.docs.toList();
        docs.sort((a, b) {
          final ta = a.data()['createdAt'] as Timestamp?;
          final tb = b.data()['createdAt'] as Timestamp?;
          if (ta == null || tb == null) return 0;
          return tb.compareTo(ta);
        });
        return docs.take(60).toList();
      });

  /// Le soignant marque une alerte comme traitée. Si plus aucune alerte n'est ouverte,
  /// le patient repasse en « stable » dans sa liste.
  static Future<void> markHandled(String caregiverId, String patientUid, String entryId) async {
    await entries.doc(entryId).update({
      'handled': true,
      'handledAt': FieldValue.serverTimestamp(),
    });
    final ouvertes = await entries
        .where('caregiverId', isEqualTo: caregiverId)
        .where('patientId', isEqualTo: patientUid)
        .where('alert', isEqualTo: true)
        .where('handled', isEqualTo: false)
        .limit(1)
        .get();
    if (ouvertes.docs.isEmpty) {
      await users.doc(patientUid).update({'hasOpenAlert': false});
    }
  }
}
