import 'models.dart';

/// Modèles de départ, par famille de maladies chroniques.
/// Ils proposent des éléments et des questions SANS AUCUN SEUIL :
/// c'est le soignant qui fixe les seuils et les heures pour son patient.
/// « Autre maladie chronique » permet de suivre toute maladie absente de la liste.
class Modele {
  final String nom;
  final List<PlanItem> items;
  final List<Question> questions;
  const Modele(this.nom, this.items, this.questions);
}

const modeles = <Modele>[
  Modele('Autre maladie chronique', [], [
    Question(id: 'q_habitude', text: 'Vous sentez-vous comme d\'habitude aujourd\'hui ?'),
  ]),
  Modele('Diabète', [
    PlanItem(id: 'm_glyc', type: 'mesure', label: 'Glycémie', time: '08:00', unit: 'mmol/L'),
  ], [
    Question(id: 'q_habitude', text: 'Vous sentez-vous comme d\'habitude aujourd\'hui ?'),
    Question(id: 'q_malaise', text: 'Avez-vous eu un malaise depuis hier ?'),
  ]),
  Modele('Hypertension', [
    PlanItem(id: 'm_tas', type: 'mesure', label: 'Tension systolique', time: '08:00', unit: 'mmHg'),
  ], [
    Question(id: 'q_etourdi', text: 'Avez-vous eu des étourdissements depuis hier ?'),
    Question(id: 'q_tete', text: 'Avez-vous eu mal à la tête ?'),
  ]),
  Modele('Insuffisance cardiaque', [
    PlanItem(id: 'm_poids', type: 'mesure', label: 'Poids', time: '07:30', unit: 'kg'),
  ], [
    Question(id: 'q_souffle', text: 'Êtes-vous plus essoufflé que d\'habitude ?'),
    Question(id: 'q_chevilles', text: 'Vos chevilles sont-elles enflées ?'),
  ]),
  Modele('Asthme / MPOC', [
    PlanItem(id: 'm_dep', type: 'mesure', label: 'Débit de pointe', time: '08:00', unit: 'L/min'),
  ], [
    Question(id: 'q_nuit', text: 'Vous êtes-vous réveillé la nuit à cause de votre respiration ?'),
    Question(id: 'q_secours', text: 'Avez-vous utilisé votre inhalateur de secours ?'),
  ]),
  Modele('Insuffisance rénale', [
    PlanItem(id: 'm_poids', type: 'mesure', label: 'Poids', time: '07:30', unit: 'kg'),
  ], [
    Question(id: 'q_oedeme', text: 'Avez-vous les jambes ou le visage enflés ?'),
  ]),
  Modele('Épilepsie', [], [
    Question(id: 'q_crise', text: 'Avez-vous eu une crise depuis hier ?'),
  ]),
  Modele('Drépanocytose', [
    PlanItem(id: 'm_temp', type: 'mesure', label: 'Température', time: '08:00', unit: '°C'),
  ], [
    Question(id: 'q_douleur', text: 'Avez-vous une crise douloureuse ?'),
  ]),
  Modele('VIH / hépatites', [], [
    Question(id: 'q_effets', text: 'Avez-vous ressenti un effet gênant depuis hier ?'),
  ]),
  Modele('Santé mentale', [], [
    Question(id: 'q_sommeil', text: 'Avez-vous bien dormi ?'),
    Question(id: 'q_habitude', text: 'Vous sentez-vous comme d\'habitude aujourd\'hui ?'),
  ]),
  Modele('Douleur chronique / rhumatismes', [
    PlanItem(id: 'm_douleur', type: 'mesure', label: 'Douleur (0 à 10)', time: '18:00', unit: '/10'),
  ], [
    Question(id: 'q_poussee', text: 'Avez-vous une poussée en ce moment ?'),
  ]),
];
