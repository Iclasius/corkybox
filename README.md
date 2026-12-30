# Corkybox — le disque physique dans votre RP FiveM

Bonjour et bienvenue ! Corkybox est une ressource FiveM **gratuite et en français** qui fait revivre le CD en jeu : vos utilisateurs composent leurs disques avec leur propre musique, les vendent chez le disquaire, et les écoutent sur un baladeur CD, casque sur les oreilles.

> **Version de test (bêta).** Vos essais et vos retours sont les bienvenus : ouvrez une *issue* sur ce dépôt. Merci !

![Le disquaire](docs/images/disquaire.jpg)

## Côté utilisateur

- **Créer un disque** : envoyez vos MP3, collez le lien, écoutez, publiez. Single, EP ou album.
- **Vendre** : choisissez vos disquaires et votre stock, suivez vos ventes et retirez vos recettes.
- **Acheter** : catalogue, recherche, classements, favoris, extraits avant achat.
- **Posséder** : chaque CD est un objet d'inventaire, avec sa pochette et son numéro de série.
- **Écouter** : baladeur avec lecture, pause, répétition, aléatoire, mini écran et casque visible sur le personnage.
- **Donner son avis** : notes et commentaires réservés aux acheteurs.

![La fiche d'un disque](docs/images/fiche.jpg)
![Le baladeur CD](docs/images/baladeur.jpg)
![La création d'un disque](docs/images/creation.jpg)

## Côté staff

- Disquaires placés en jeu : PNJ vendeur, icône et couleur sur la carte avec aperçu.
- Prix, commission, frais et limites de publication réglables sans toucher aux fichiers.
- Modération : signalements, suspension, correction, suppression d'un disque ou de son image, avis.
- Sanctions, mots interdits, remboursements, gel des recettes, objets.
- Journal des actions, visible du staff uniquement, et journal Discord facultatif.

![L'administration](docs/images/admin.jpg)

*Captures prises avec des données d'exemple.*

## Compatibilité

| Framework | Inventaire | État |
|---|---|---|
| ESX | ox_inventory | testé sur un serveur de développement |
| Qbox / QBCore | ox_inventory ou qb-inventory | **non validé** : retours recherchés |

Il faut **OneSync**, **oxmysql** et une base MySQL ou MariaDB.

## Installation

Voir le [guide d'installation](corkybox/docs/installation.md).

## Musique et responsabilités

Les fichiers audio sont hébergés chez un service tiers (`pomf2.lain.la` par défaut), sans garantie de durée : vous pouvez indiquer votre propre hébergeur. N'envoyez que de la musique que vous avez le droit d'utiliser. YouTube et Spotify ne sont pas des sources.

## Licence

MIT — voir [LICENSE](LICENSE). Libre d'utilisation et de modification.
