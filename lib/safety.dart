/// Phrases figées : identiques pour tous, jamais générées.
/// L'application ne donne AUCUN avis médical.
class PhrasesFigees {
  static const aucunAvis =
      'L\'application ne donne pas d\'avis médical. Les décisions appartiennent à votre soignant.';

  static String transmise(String numeroUrgence) =>
      'Votre réponse a été transmise à votre soignant. '
      'En cas d\'urgence, appelez le $numeroUrgence.';

  static String envoye(String numeroUrgence) =>
      'Vos réponses ont été envoyées à votre soignant. '
      'En cas d\'urgence, appelez le $numeroUrgence.';
}
