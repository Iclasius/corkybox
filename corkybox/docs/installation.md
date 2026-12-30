# Installation

## Prérequis

- Serveur FiveM avec **OneSync** activé.
- **oxmysql** et une base MySQL ou MariaDB.
- Un framework (ESX, QBCore ou Qbox) et un inventaire (ox_inventory, ou qb-inventory). Seul ESX avec ox_inventory a été testé.
- Interaction avec le vendeur : ox_target, qb-target, sinon touche E.

## Étapes

1. Copiez le dossier `corkybox` dans `resources`.
2. Ajoutez les deux objets avec le fichier de `install/items/` correspondant à votre inventaire.
3. Copiez les images de `install/items/images/` dans le dossier d'images de l'inventaire (`ox_inventory/web/images/`).
4. Dans `server.cfg`, après oxmysql, le framework, l'inventaire et le ciblage :

   ```
   ensure corkybox
   add_ace group.admin corkybox.superadmin allow
   ```

5. Démarrez. Les tables `cb_*` sont créées automatiquement.
6. En jeu, tapez `/corkyboxadmin`, placez-vous à l'endroit voulu et créez le premier disquaire.

## Commandes et touches

| Commande | Effet |
|---|---|
| `/corkyboxadmin` | administration : disquaires, prix, modération |
| `/corkyboxbaladeur [id]` | donner un baladeur (staff) |
| `/corkyboxdiag` | diagnostic (console ou super-admin) |

Baladeur, réglable dans les options de touches du jeu : **F6** afficher ou masquer, **F7** lecture ou pause, **F9** piste suivante, **F10** commandes du mini écran.

## Droits

Trois niveaux : `corkybox.moderator`, `corkybox.admin`, `corkybox.superadmin` (ACE). Sur ESX, les groupes `mod`, `admin` et `superadmin` sont aussi reconnus. Le détail se règle dans `config/permissions.lua`.

## Réglages utiles

- `config/sources.lua` : hébergeurs autorisés pour la musique et les images.
- `config/catalogue.lua` : genres, nombre de pistes, durée des extraits.
- `config/economy.lua`, `config/creation.lua` : économie et limites (aussi modifiables en jeu).

## Journal Discord (facultatif)

```
set corkybox_webhook "https://discord.com/api/webhooks/..."
```

N'écrivez pas cette adresse dans un fichier de la ressource.

## Retour arrière

Retirez `ensure corkybox`. Les tables `cb_*` restent en base.
