import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/db.dart';
import '../services/reminders.dart';
import '../theme.dart';

/// Menu de compte commun au patient et au soignant :
/// politique de confidentialité, suppression du compte, déconnexion.
/// (La suppression du compte dans l'application est exigée par Google Play.)
class MenuCompte extends StatelessWidget {
  final String uid;
  final String role;
  const MenuCompte({super.key, required this.uid, required this.role});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Mon compte',
      onSelected: (choix) async {
        switch (choix) {
          case 'confidentialite':
            await launchUrl(Uri.parse(Config.politiqueConfidentialite),
                mode: LaunchMode.externalApplication);
          case 'supprimer':
            await supprimerCompte(context, uid, role);
          case 'deconnexion':
            await Reminders.toutAnnuler();
            await FirebaseAuth.instance.signOut();
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'confidentialite', child: Text('Politique de confidentialité')),
        PopupMenuItem(value: 'supprimer', child: Text('Supprimer mon compte')),
        PopupMenuItem(value: 'deconnexion', child: Text('Déconnexion')),
      ],
    );
  }
}

/// Supprime définitivement le compte et les données, après confirmation par mot de passe.
Future<void> supprimerCompte(BuildContext context, String uid, String role) async {
  final mdp = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Supprimer mon compte'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            role == 'patient'
                ? 'Votre compte, votre plan de suivi et tous vos envois seront supprimés '
                    'définitivement. Votre soignant ne les verra plus. Cette action est irréversible.'
                : 'Votre compte soignant sera supprimé définitivement. Vos patients ne pourront '
                    'plus vous envoyer leurs réponses. Cette action est irréversible.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: mdp,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Votre mot de passe'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: Couleurs.alerte, minimumSize: const Size(0, 44)),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Supprimer'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;

  final messager = ScaffoldMessenger.of(context);
  final user = FirebaseAuth.instance.currentUser;
  if (user == null || user.email == null) return;
  try {
    // Firebase exige une connexion récente avant de supprimer un compte.
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: user.email!, password: mdp.text),
    );
    await Reminders.toutAnnuler();
    await Db.deleteMyData(uid, role);
    await user.delete();
    messager.showSnackBar(
        const SnackBar(content: Text('Votre compte et vos données ont été supprimés.')));
  } on FirebaseAuthException catch (e) {
    final texte = (e.code == 'wrong-password' || e.code == 'invalid-credential')
        ? 'Mot de passe incorrect. Rien n\'a été supprimé.'
        : 'La suppression a échoué (${e.code}). Réessayez.';
    messager.showSnackBar(SnackBar(content: Text(texte)));
  } catch (e) {
    messager.showSnackBar(SnackBar(content: Text('La suppression a échoué : $e')));
  }
}
