import 'package:flutter/material.dart';

import '../theme.dart';
import 'compte.dart';
import 'link_caregiver.dart';

/// Le patient a saisi un code : il attend que son soignant accepte la demande.
/// Aucun rappel ni envoi tant que le soignant n'a pas accepté.
class AttenteScreen extends StatelessWidget {
  final String uid;
  final Map<String, dynamic> profil;
  const AttenteScreen({super.key, required this.uid, required this.profil});

  @override
  Widget build(BuildContext context) {
    final soignant = (profil['caregiverName'] as String?) ?? 'Votre soignant';
    return Scaffold(
      appBar: AppBar(actions: [MenuCompte(uid: uid, role: 'patient')]),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const CircleAvatar(
            radius: 40,
            backgroundColor: Couleurs.vertPale,
            child: Icon(Icons.hourglass_top, size: 40, color: Couleurs.vert),
          ),
          const SizedBox(height: 20),
          const Text('Demande envoyée',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          Text(
            '$soignant doit accepter votre demande. Vos rappels apparaîtront ici '
            'dès qu\'il l\'aura acceptée et qu\'il aura préparé votre plan.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, color: Couleurs.texteDoux),
          ),
          const SizedBox(height: 32),
          OutlinedButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => LinkCaregiverScreen(uid: uid),
            )),
            child: const Text('Utiliser un autre code'),
          ),
        ],
      ),
    );
  }
}
