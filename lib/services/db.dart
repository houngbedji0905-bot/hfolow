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

  // ---------- Invitations (version 1.1) ----------
  // Le soignant crée un code par patient, valable 7 jours et utilisable une seule fois.
  // Le patient saisit ce code : sa demande reste « en attente » jusqu'à ce que le soignant l'accepte.

  static CollectionReference<Map<String, dynamic>> get invitations => _fs.collection('invitations');

  /// Crée un nouveau code d'invitation pour le soignant. Renvoie le code.
  static Future<String> creerInvitation(String caregiverId, String caregiverName) async {
    for (var essai = 0; essai < 5; essai++) {
      final code = _nouveauCode();
      final ref = invitations.doc(code);
      final existe = await ref.get();
      if (existe.exists) continue;
      await ref.set({
        'caregiverId': caregiverId,
        'caregiverName': caregiverName,
        'createdAt': FieldValue.serverTimestamp(),
        'expiresAt': Timestamp.fromDate(DateTime.now().add(dureeInvitation)),
        'usedBy': null,
      });
      return code;
    }
    throw StateError('Impossible de créer un code. Réessayez.');
  }

  /// Le patient utilise un code d'invitation.
  /// Renvoie null si tout va bien, sinon un message à afficher.
  static Future<String?> utiliserInvitation(String patientUid, String saisie) async {
    final code = saisie.trim().toUpperCase();
    if (code.length != 6) return 'Le code compte 6 caractères.';
    final ref = invitations.doc(code);
    final snap = await ref.get();
    final inv = snap.data();
    if (inv == null) return 'Code inconnu. Vérifiez-le auprès de votre soignant.';
    final expire = (inv['expiresAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
    if (!invitationUtilisable(expireLe: expire, utiliseePar: inv['usedBy'])) {
      return 'Ce code a expiré ou a déjà servi. Demandez un nouveau code à votre soignant.';
    }
    final lot = _fs.batch();
    lot.update(ref, {'usedBy': patientUid, 'usedAt': FieldValue.serverTimestamp()});
    lot.update(users.doc(patientUid), {
      'caregiverId': inv['caregiverId'],
      'caregiverName': inv['caregiverName'],
      'inviteCode': code,
      'linkStatus': 'en_attente',
      'consentAt': FieldValue.serverTimestamp(),
    });
    await lot.commit();
    return null;
  }

  /// Le soignant accepte ou refuse la demande d'un patient.
  static Future<void> deciderDemande(String patientUid, bool accepter) =>
      users.doc(patientUid).update({
        'linkStatus': accepter ? 'accepte' : 'refuse',
        'linkDecidedAt': FieldValue.serverTimestamp(),
      });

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
    // Chaque prise confirmée est comptée pour le rappel de renouvellement.
    if (status == 'pris' && !item.isMesure) {
      batch.set(stockRef(patientUid, item.label), {'prisesDepuis': FieldValue.increment(1)},
          SetOptions(merge: true));
    }
    await batch.commit();
  }

  // ---------- Boîtes de médicaments (version 1.1) ----------

  static DocumentReference<Map<String, dynamic>> stockRef(String patientUid, String label) =>
      _fs.collection('stocks').doc(patientUid).collection('meds').doc(cleMedicament(label));

  static Stream<Map<String, Map<String, dynamic>>> stocks(String patientUid) => _fs
      .collection('stocks')
      .doc(patientUid)
      .collection('meds')
      .snapshots()
      .map((s) => {for (final d in s.docs) d.id: d.data()});

  /// Le patient indique le nombre de comprimés de sa nouvelle boîte.
  static Future<void> indiquerBoite(String patientUid, String label, int comprimes, int parPrise) =>
      stockRef(patientUid, label).set({
        'label': label,
        'initial': comprimes,
        'parPrise': parPrise,
        'prisesDepuis': 0,
        'majLe': FieldValue.serverTimestamp(),
        'alerteLe': null,
      });

  /// Note le jour où le rappel de renouvellement a été montré (au plus une fois par jour).
  static Future<void> noterAlerteStock(String patientUid, String label) =>
      stockRef(patientUid, label).set({'alerteLe': jourDe(DateTime.now())}, SetOptions(merge: true));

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
      final boites = await _fs.collection('stocks').doc(uid).collection('meds').get();
      for (final b in boites.docs) {
        await b.reference.delete();
      }
    }
    await users.doc(uid).delete();
  }

  // ---------- Côté soignant ----------

  /// Tous les profils liés au soignant (acceptés, en attente ou refusés) ; l'écran les trie.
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
