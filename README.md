<img src="docs/icon.png" width="96" align="right" alt="">

# Suivi Linky

Application Flutter (Android) **100 % locale** pour noter à la main les index du
compteur Linky (heures creuses / heures pleines) et suivre sa consommation.
Aucune connexion Internet, aucun compte : les données restent dans une base
SQLite sur le téléphone.

## Fonctionnalités

- **Saisie d'un relevé** : date + heure (pré-remplies à maintenant), index HC,
  index HP, note facultative. Contrôle de cohérence (index qui baisse,
  consommation anormalement élevée → demande de confirmation).
- **Accueil** : dernier relevé, dernière journée complète, moyenne par jour sur
  7 et 30 jours, total depuis le début, projection du mois en cours, répartition
  HC/HP et coût estimé si les tarifs sont renseignés.
- **Graphiques** : barres empilées HC/HP par jour (31 derniers), par semaine ou
  par mois (moyenne par jour, total, nombre de jours couverts/estimés).
- **Historique** : liste des relevés avec la conso depuis le précédent ;
  toucher pour modifier, glisser vers la gauche pour supprimer.
- **Comparaison** : semaine en cours vs semaine dernière, mois vs mois
  précédent (et même mois l'an dernier), 30 derniers jours vs 30 jours d'avant ;
  variation affichée aussi sur chaque semaine / mois des graphiques.
- **Objectif** (kWh / jour, facultatif) : ligne pointillée sur les graphiques
  semaine et mois.
- **Notes** : la note d'un relevé apparaît sur les graphiques (icône) et dans le
  détail du jour / de la semaine / du mois.
- **Accueil en barres** : aujourd'hui / hier, graphique de la semaine (navigable,
  avec la semaine d'avant en comparaison et l'écart « à ce stade de la
  semaine »), chiffres clés, graphique du mois.
- **Graphiques** : Semaine et Mois navigables (barres jour par jour, mode
  comparatif), Année (moyenne par jour, mois par mois).
- **Widget Android** en barres : semaine par semaine (◀ ▶), bouton actualiser,
  bouton « + » qui ouvre la saisie. Réglages → « Ajouter le widget ».
- **Rappel quotidien** à heure réglable (20:00 par défaut), sauté si le relevé
  du jour est déjà fait.
- **Sauvegarde** : export / import CSV via le presse-papiers.

## Comment sont gérés les jours oubliés

Les index du Linky sont cumulés : la différence entre deux relevés donne la
consommation exacte sur la période. Entre deux relevés, l'app suppose une
consommation régulière (interpolation linéaire). Un jour sans relevé reçoit
donc la moyenne de la période qui l'entoure ; il apparaît en couleur pâle
(« estimé »). Les totaux et les moyennes restent justes, seule la répartition
jour par jour est lissée. Rien n'est obligatoire : un relevé tous les 3 jours
fonctionne aussi.

Une journée = minuit à minuit. Avec un relevé chaque soir, la conso d'un jour
est reconstituée à partir des relevés de la veille et du jour.

## Installer sur le téléphone

Prérequis : Flutter (stable) et le SDK Android (Android Studio).

```bash
flutter pub get
flutter test
flutter build apk --release
# puis installer build/app/outputs/flutter-apk/app-release.apk
# ou, téléphone branché en USB (débogage USB activé) :
flutter install
```

L'APK est signé avec la clé de debug, suffisant pour un usage perso.

### Sans rien installer : l'APK construit par GitHub

À chaque push sur `main`, le workflow `.github/workflows/build-apk.yml`
lance les tests, construit l'APK et le publie dans les **Releases** du dépôt
(onglet « Releases » → dernière version → `suivi-linky-N.apk`).
On peut aussi le relancer à la main depuis l'onglet « Actions ».

### Signature

Si les secrets `KEYSTORE_BASE64` (keystore JKS encodé en base64, alias
`suivi-linky`) et `KEYSTORE_PASSWORD` sont définis dans le dépôt, l'APK est
signé avec cette clé stable : les mises à jour s'installent par-dessus
l'ancienne version. Sans eux, la CI signe avec une clé de debug jetable et
chaque mise à jour demande de désinstaller l'app (exporter les relevés avant).

## Structure

- `lib/stats/consumption_stats.dart` : calculs (interpolation, jours, semaines, mois, moyennes)
- `lib/data/` : modèle, base SQLite, CSV
- `lib/services/` : réglages, notifications
- `lib/screens/` : écrans
- `test/` : tests des calculs et rendu des écrans
