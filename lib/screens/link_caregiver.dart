import 'package:flutter/material.dart';

import '../services/db.dart';
import '../theme.dart';
import 'compte.dart';

/// Le patient saisit le code que son soignant lui a donné.
class LinkCaregiverScreen extends StatefulWidget {
  final String uid;

  /// Nom du soignant qui a refusé la dernière demande, s'il y en a une.
  final String? refusPar;
  const LinkCaregiverScreen({super.key, required this.uid, this.refusPar});

  @override
  State<LinkCaregiverScreen> createState() => _LinkCaregiverScreenState();
}

class _LinkCaregiverScreenState extends State<LinkCaregiverScreen> {
  final _code = TextEditingController();
  String? _erreur;
  bool _occupe = false;

  Future<void> _lier() async {
    setState(() {
      _occupe = true;
      _erreur = null;
    });
    String? erreur;
    try {
      erreur = await Db.utiliserInvitation(widget.uid, _code.text);
    } catch (_) {
      erreur = 'Le code n\'a pas pu être vérifié. Vérifiez votre connexion et réessayez.';
    }
    if (!mounted) return;
    if (erreur == null && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _occupe = false;
      _erreur = erreur;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(actions: [MenuCompte(uid: widget.uid, role: 'patient')]),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Text('Votre soignant',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          if (widget.refusPar != null)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: Couleurs.orangePale, borderRadius: BorderRadius.circular(12)),
              child: Text(
                '${widget.refusPar} n\'a pas accepté votre demande. '
                'Vérifiez auprès de votre soignant, ou entrez un autre code.',
                style: const TextStyle(color: Couleurs.orange),
              ),
            ),
          const Text(
            'Entrez le code à 6 caractères que votre soignant vous a donné. '
            'Le code est valable 7 jours. Votre soignant devra accepter votre demande ; '
            'vos envois seront transmis à lui seulement.',
            style: TextStyle(fontSize: 15, color: Couleurs.texteDoux),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(fontSize: 22, letterSpacing: 4),
            decoration: const InputDecoration(labelText: 'Code du soignant'),
          ),
          if (_erreur != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_erreur!, style: const TextStyle(color: Couleurs.alerte)),
            ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _occupe ? null : _lier, child: const Text('Valider')),
        ],
      ),
    );
  }
}
