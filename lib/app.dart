import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'models.dart';
import 'screens/attente.dart';
import 'screens/caregiver_home.dart';
import 'screens/link_caregiver.dart';
import 'screens/login.dart';
import 'screens/patient_today.dart';
import 'services/db.dart';
import 'theme.dart';

class TeleSuiviApp extends StatelessWidget {
  const TeleSuiviApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'HFolow',
      debugShowCheckedModeBanner: false,
      theme: themeTeleSuivi(),
      home: const AuthGate(),
    );
  }
}

/// Un seul aiguillage : pas connecté → connexion ; patient → sa journée ; soignant → ses patients.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, auth) {
        if (auth.connectionState == ConnectionState.waiting) return const _Chargement();
        final user = auth.data;
        if (user == null) return const LoginScreen();
        return StreamBuilder(
          stream: Db.userStream(user.uid),
          builder: (context, snap) {
            if (!snap.hasData) return const _Chargement();
            final data = snap.data!.data();
            if (data == null) return const LoginScreen(completerProfil: true);
            if (data['role'] == 'soignant') {
              return CaregiverHome(uid: user.uid, profil: data);
            }
            return switch (statutLien(data)) {
              'aucun' => LinkCaregiverScreen(uid: user.uid),
              'refuse' => LinkCaregiverScreen(uid: user.uid, refusPar: data['caregiverName'] as String?),
              'en_attente' => AttenteScreen(uid: user.uid, profil: data),
              _ => PatientToday(uid: user.uid, profil: data),
            };
          },
        );
      },
    );
  }
}

class _Chargement extends StatelessWidget {
  const _Chargement();
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
