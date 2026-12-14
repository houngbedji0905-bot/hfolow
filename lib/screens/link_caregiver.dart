import 'package:flutter/material.dart';

import '../services/db.dart';
import '../theme.dart';
import 'compte.dart';

/// Le patient saisit le code que son soignant lui a donné.
class LinkCaregiverScreen extends StatefulWidget {
  final String uid;
  const LinkCaregiverScreen({super.key, required this.uid});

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
    final nom = await Db.linkCaregiver(widget.uid, _code.text);
    if (!mounted) return;
    setState(() {
      _occupe = false;
      if (nom == null) _erreur = 'Code inconnu. Vérifiez-le auprès de votre soignant.';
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
          const Text(
            'Entrez le code à 6 caractères que votre soignant vous a donné. '
            'Vos envois lui seront transmis, à lui seulement.',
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
