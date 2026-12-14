import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../safety.dart';

import '../services/db.dart';
import '../theme.dart';

/// Connexion ou création de compte (courriel + mot de passe).
/// [completerProfil] : compte déjà créé mais profil manquant.
class LoginScreen extends StatefulWidget {
  final bool completerProfil;
  const LoginScreen({super.key, this.completerProfil = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _courriel = TextEditingController();
  final _mdp = TextEditingController();
  final _nom = TextEditingController();
  final _urgence = TextEditingController(text: '911');
  bool _creation = false;
  String _role = 'patient';
  bool _consentement = false;
  bool _occupe = false;
  String? _erreur;

  bool get _profil => _creation || widget.completerProfil;

  Future<void> _valider() async {
    setState(() {
      _occupe = true;
      _erreur = null;
    });
    try {
      final auth = FirebaseAuth.instance;
      if (_profil) {
        if (_nom.text.trim().isEmpty) throw 'Indiquez votre nom.';
        if (_urgence.text.trim().isEmpty) throw 'Indiquez le numéro d\'urgence de votre pays.';
        if (_role == 'patient' && !_consentement) {
          throw 'Le consentement est nécessaire pour transmettre vos réponses à votre soignant.';
        }
        var user = auth.currentUser;
        if (user == null) {
          final cred = await auth.createUserWithEmailAndPassword(
              email: _courriel.text.trim(), password: _mdp.text);
          user = cred.user;
        }
        await Db.createProfile(
          uid: user!.uid,
          name: _nom.text.trim(),
          role: _role,
          emergencyNumber: _urgence.text.trim(),
        );
      } else {
        await auth.signInWithEmailAndPassword(email: _courriel.text.trim(), password: _mdp.text);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _erreur = _message(e.code));
    } catch (e) {
      if (mounted) setState(() => _erreur = e.toString());
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  String _message(String code) => switch (code) {
        'invalid-email' => 'Adresse courriel invalide.',
        'weak-password' => 'Mot de passe trop court (6 caractères minimum).',
        'email-already-in-use' => 'Ce courriel a déjà un compte : connectez-vous.',
        'invalid-credential' || 'wrong-password' || 'user-not-found' =>
          'Courriel ou mot de passe incorrect.',
        _ => 'Erreur : $code',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 24),
            const Text('HFolow',
                style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: Couleurs.vert)),
            const SizedBox(height: 4),
            const Text('Suivi de vos traitements, transmis à votre soignant.',
                style: TextStyle(fontSize: 15, color: Couleurs.texteDoux)),
            const SizedBox(height: 32),
            if (!widget.completerProfil) ...[
              TextField(
                controller: _courriel,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Courriel'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _mdp,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Mot de passe'),
              ),
              const SizedBox(height: 12),
            ],
            if (_profil) ...[
              TextField(controller: _nom, decoration: const InputDecoration(labelText: 'Nom complet')),
              const SizedBox(height: 12),
              TextField(
                controller: _urgence,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Numéro d\'urgence de votre pays'),
              ),
              const SizedBox(height: 16),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'patient', label: Text('Je suis patient')),
                  ButtonSegment(value: 'soignant', label: Text('Je suis soignant')),
                ],
                selected: {_role},
                onSelectionChanged: (s) => setState(() => _role = s.first),
              ),
              if (_role == 'patient')
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _consentement,
                  onChanged: (v) => setState(() => _consentement = v ?? false),
                  title: const Text(
                    'J\'accepte que mes prises, mesures et réponses soient transmises au soignant '
                    'que je choisirai. Je peux retirer ce consentement à tout moment.',
                    style: TextStyle(fontSize: 14),
                  ),
                ),
              const SizedBox(height: 8),
            ],
            if (_erreur != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_erreur!, style: const TextStyle(color: Couleurs.alerte)),
              ),
            FilledButton(
              onPressed: _occupe ? null : _valider,
              child: Text(_profil ? 'Créer mon compte' : 'Se connecter'),
            ),
            if (!widget.completerProfil)
              TextButton(
                onPressed: () => setState(() => _creation = !_creation),
                child: Text(_creation ? 'J\'ai déjà un compte' : 'Créer un compte'),
              ),
            const SizedBox(height: 16),
            const Text(PhrasesFigees.aucunAvis,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Couleurs.texteDoux)),
            TextButton(
              onPressed: () => launchUrl(Uri.parse(Config.politiqueConfidentialite),
                  mode: LaunchMode.externalApplication),
              child: const Text('Politique de confidentialité'),
            ),
          ],
        ),
      ),
    );
  }
}
