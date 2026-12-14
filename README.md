# HFolow — version 1 (prête pour Google Play)

Identifiant Google Play : **com.hfolow.app**. Le guide complet de publication est dans le document « Publier HFolow sur Google Play ».

- `.github/workflows/build.yml` : produit le fichier **.aab** (Google Play) et un **.apk** (essais).
- `.github/workflows/creer-cle.yml` : crée la clé de publication, une seule fois.
- `docs/` : politique de confidentialité et page de suppression de compte (GitHub Pages).
- `store/` : icône 512 × 512 et image de présentation 1024 × 500 pour la fiche Google Play.
- `lib/config.dart` : adresses des pages publiques et courriel de contact.

Application de suivi des maladies chroniques, **un seul parcours** :

- **Patient** : rappel → « Pris » / « Pas pris » (ou la valeur d'une mesure) → questions du soignant → « Envoyer à mon soignant ».
- **Soignant** : liste de ses patients triée par priorité → envois d'un patient → « Marquer traitée ». Il écrit aussi le plan de suivi : rappels, heures, seuils et questions.

L'application **ne donne aucun avis médical**. Les rappels sont de simples alarmes programmées sur le téléphone. Les alertes viennent uniquement des seuils et des réponses d'alerte choisis par le soignant. Le patient voit toujours la même phrase figée.

Technique : Flutter + Firebase (Authentification et Firestore), sans fonction serveur, compatible avec le plan gratuit Spark pour les essais.

## Mettre en route

1. **Créer le projet Firebase** sur console.firebase.google.com. Activer *Authentication › Courriel/Mot de passe* et *Firestore Database*.
2. **Brancher l'application** (DÉJÀ FAIT : projet Firebase « hfolow », `lib/firebase_options.dart` rempli ; étape conservée pour mémoire) (sur votre ordinateur, une seule fois) :
   ```
   dart pub global activate flutterfire_cli
   flutter create --project-name telesuivi --org com.telesuivi --platforms android,web .
   flutterfire configure
   ```
   `flutterfire configure` remplace `lib/firebase_options.dart`. Envoyez ce fichier sur GitHub avec le reste.
3. **Copier les règles de sécurité** : collez le contenu de `firestore.rules` dans *Firestore › Règles*, puis publiez.
4. **Construire** : poussez le dossier sur GitHub (dépôt public « hfolow »). L'action « Construire HFolow » produit `hfolow-google-play-aab` et `hfolow-apk` dans l'onglet *Actions*.

## Essai rapide (critères de la phase C)

1. Créez un compte **soignant** ; notez le code à 6 caractères affiché.
2. Sur un autre téléphone, créez un compte **patient**, acceptez le consentement, entrez le code.
3. Côté soignant : ouvrez le patient › *Plan de suivi* › modèle « Diabète » › ajoutez un médicament à l'heure qui vient, fixez un seuil haut sur la glycémie › *Enregistrer*.
4. Côté patient : le rappel sonne, application fermée. Touchez la ligne › *Pris* › répondez aux questions › *Envoyer*.
5. Entrez une glycémie au-dessus du seuil : le soignant voit le patient en **Alerte**, avec la raison exacte.

## Fichiers

| Fichier | Rôle |
| --- | --- |
| `lib/screens/patient_today.dart` | Journée du patient, bouton Urgence |
| `lib/screens/checkin.dart` | Le parcours en 3 étapes |
| `lib/screens/caregiver_home.dart` | Liste des patients du soignant |
| `lib/screens/caregiver_patient.dart` | Envois et alertes d'un patient |
| `lib/screens/plan_editor.dart` | Plan de suivi écrit par le soignant |
| `lib/templates.dart` | Modèles par maladie, sans aucun seuil |
| `lib/services/reminders.dart` | Rappels locaux (fonctionnent sans réseau) |
| `lib/services/db.dart` | Accès Firestore : `users`, `plans`, `entries` |
| `lib/safety.dart` | Phrases figées affichées au patient |
| `firestore.rules` | Qui peut lire et écrire quoi |

## Limites connues de la version 1

- Le numéro d'urgence est saisi par l'utilisateur à l'inscription (911 par défaut).
- Une prise est marquée « manquée » à l'ouverture de l'application, 60 minutes après l'heure prévue.
- N'importe qui peut s'inscrire comme soignant : la validation des soignants par l'administrateur viendra ensuite.
- Interface en français seulement.
- Avant tout usage avec de vrais patients : avis réglementaire, hébergement conforme des données de santé et passage au plan Blaze (voir le cahier des charges).
