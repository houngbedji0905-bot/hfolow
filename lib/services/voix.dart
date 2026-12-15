import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Lecture à voix haute, faite par le téléphone lui-même (sans Internet, sans IA).
/// Elle lit seulement des textes déjà écrits : le rappel, les questions du soignant,
/// les phrases figées. Elle n'ajoute jamais de mots.
class Voix {
  static final FlutterTts _tts = FlutterTts();
  static bool _pret = false;

  static Future<void> _preparer() async {
    if (_pret || kIsWeb) return;
    try {
      // Français de France, sinon du Canada, sinon la langue par défaut du téléphone.
      for (final langue in ['fr-FR', 'fr-CA']) {
        final dispo = await _tts.isLanguageAvailable(langue);
        if (dispo == true) {
          await _tts.setLanguage(langue);
          break;
        }
      }
      await _tts.setSpeechRate(0.45);
    } catch (_) {
      // Pas de moteur vocal : la lecture sera simplement ignorée.
    }
    _pret = true;
  }

  static Future<void> lire(String texte) async {
    if (kIsWeb) return;
    await _preparer();
    try {
      await _tts.stop();
      await _tts.speak(texte);
    } catch (_) {
      // ignoré
    }
  }

  static Future<void> arreter() async {
    if (kIsWeb) return;
    try {
      await _tts.stop();
    } catch (_) {
      // ignoré
    }
  }
}

/// Petit bouton « Écouter » à placer à côté d'un texte.
class BoutonEcouter extends StatelessWidget {
  final String texte;
  final String libelle;
  const BoutonEcouter({super.key, required this.texte, this.libelle = 'Écouter'});

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: () => Voix.lire(texte),
      icon: const Icon(Icons.volume_up_outlined),
      label: Text(libelle),
    );
  }
}
