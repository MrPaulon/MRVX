<p align="center">
  <img src=".github/logo.webp" alt="MRVX, framework FiveM" width="320">
</p>

# MRVX

Framework roleplay pour FiveM, en Lua 5.4. Le serveur décide de tout, le client ne fait que demander.

La version 0.1 contient : multi-personnage, argent (liquide et banque), métiers avec grades et salaires, factions, sauvegarde MySQL, apparition en jeu, notifications et un dashboard d'administration.

## Installation

Il faut un serveur FiveM avec OneSync, MySQL ou MariaDB, et [oxmysql](https://github.com/overextended/oxmysql).

1. Clone le dépôt dans les ressources du serveur :

   ```bash
   git clone https://github.com/MrPaulon/MRVX.git "resources/[mrvx]"
   ```

2. Crée une base de données vide. MRVX y crée ses tables au démarrage.

3. Complète `server.cfg` :

   ```cfg
   set onesync on
   set mysql_connection_string "mysql://utilisateur:motdepasse@localhost/mrvx?charset=utf8mb4"

   ensure chat
   ensure oxmysql
   ensure mrvx_core
   ```

4. Retire `basic-gamemode` et toute autre ressource qui fait apparaître les joueurs : MRVX s'en charge.

5. Démarre le serveur, connecte-toi, puis nomme-toi god depuis la **console du serveur** (`1` est ton id en jeu) :

   ```
   setstaff 1 god
   ```

Il n'y a pas de fichier de configuration : tout se règle en jeu, depuis le dashboard.

## Dashboard

Ouvre-le avec `F10` ou `/dashboard`, une fois ton personnage en jeu. Les changements s'appliquent immédiatement, sont enregistrés en base et sont écrits dans la console du serveur avec le nom de l'administrateur.

## Écran de chargement

`mrvx_core` fournit l'écran de chargement : logo, étape en cours et vraie progression du jeu, sur la carte de Los Santos. Il se ferme quand les interfaces sont prêtes. Un serveur n'affiche qu'un seul écran de chargement : retire les autres ressources qui en déclarent un.

Pour y mettre ton serveur, remplace `mrvx_core/web/public/loading/logo.webp` puis relance `pnpm build`. Pour enlever l'indicateur du jeu en bas à droite, ajoute ceci dans `server.cfg` :

```cfg
setr sv_showBusySpinnerOnLoadingScreen false
```

## Choix du personnage

Les décors sont tirés au sort à chaque ouverture de la sélection, sans répétition tant que tous n'ont pas servi : assis à un arrêt de bus, accoudé à la barrière de la jetée, dans un canapé sur son téléphone, ou assis sur la plage. Le personnage y porte sa vraie apparence. Flèches pour changer, `Entrée` pour jouer, `Suppr` pour supprimer.

Dans **Paramètres > Décors**, un admin se place à l'endroit voulu et clique sur « Utiliser ma position » : la caméra s'adapte. Pour ajouter un décor, complète `SCENES` dans `mrvx_core/client/selection.lua` et ajoute sa position dans `mrvx_core/server/settings.lua`.

Un joueur ne peut supprimer un personnage que 24 h après l'avoir créé, pour qu'il n'en recrée pas afin de cumuler l'argent de départ. Ce délai se règle dans **Paramètres > Personnages**.

## HUD

Chaque élément n'apparaît que lorsqu'il sert :

| Élément | Visible |
|---|---|
| Santé, gilet, endurance, oxygène (en haut à gauche) | Quand on est blessé, équipé d'un gilet, essoufflé ou sous l'eau |
| Munitions (en haut à droite) | Arme à feu en main |
| Argent (en haut à droite) | 5 secondes après chaque paiement, avec le montant |
| Minicarte (en bas à gauche) et vitesse (en bas à droite) | En véhicule |

`F9` (bas de la croix sur manette) ou `/hud` rappelle la santé, l'argent et la minicarte pendant 5 secondes. Chaque joueur change la touche dans **Paramètres > Configuration des touches > FiveM**. Le HUD remplace celui du jeu et se masque pendant le choix du personnage, l'éditeur d'apparence, le dashboard et la pause.

### Minicarte

La minicarte, un rectangle aux coins arrondis, est affichée en NUI ; celle de GTA V est désactivée. Elle tourne avec la caméra, s'élargit avec la vitesse et montre l'itinéraire GPS ainsi que les blips du jeu, en points de couleur. Un blip créé avec `SetBlipAsShortRange(blip, true)` disparaît hors de portée, les autres restent au bord.

Le fond de carte (`web/public/map`, 256 tuiles, environ 2 Mo) vient de la carte « Atlas » de GTA V, recolorée et débarrassée de ses noms. Les couleurs se changent dans `PALETTE`, au début de `tools/minimap.py`. Pour régénérer les tuiles depuis les images de 8192 px :

```bash
python3 tools/minimap.py atlas.png grid.png mrvx_core/web/public/map
```

Relance ensuite `pnpm build`.

## Grades du staff

Un god attribue les grades dans la fiche d'un joueur, même déconnecté. Droits par défaut :

| | `sup` | `mod` | `admin` | `god` |
|---|---|---|---|---|
| Voir les joueurs, aller vers eux, les amener | ✓ | ✓ | ✓ | ✓ |
| Expulser un joueur de grade inférieur | | ✓ | ✓ | ✓ |
| Modifier les personnages, l'argent, les métiers et les factions | | | ✓ | ✓ |
| Modifier les paramètres du serveur | | | | ✓ |
| Attribuer les grades et régler leurs droits | | | | ✓ |

Le grade minimum de chaque droit se change dans **Paramètres > Staff**, sauf le dernier, toujours réservé aux god. MRVX n'utilise pas les permissions ACE de FiveM.

## Commandes

| Commande | Effet |
|---|---|
| `/givemoney <id> <cash\|bank> <montant>` | Donne de l'argent |
| `/takemoney <id> <cash\|bank> <montant>` | Retire de l'argent |
| `/kick <id> [raison]` | Expulse un joueur |
| `/goto <id>` | Te téléporte vers un joueur |
| `/bring <id>` | Téléporte un joueur vers toi |
| `/skin [id]` | Ouvre l'éditeur d'apparence, pour toi ou pour un joueur |
| `/setstaff <id ou license:...> <god\|admin\|mod\|sup\|none>` | Change un grade (god ou console du serveur) |

Les commandes suivent les mêmes droits que le dashboard et fonctionnent aussi dans la console du serveur, sauf `goto`, `bring` et `skin` sans id.

## API serveur

```lua
local core = exports.mrvx_core

local character = core:GetCharacter(source) -- nil si aucun personnage n'est chargé
-- { id, firstName, lastName, birthdate, sex, cash, bank, job, faction }
-- job : nil sans emploi, sinon { name, label, grade, gradeLabel, salary }, grade 1 étant le plus bas
-- faction : pareil, sans salary ; un personnage peut avoir un métier et une faction

if core:RemoveMoney(source, 'cash', 50, 'shop:water') then
    -- payé
end
core:AddMoney(source, 'bank', 1200, 'salary')

core:SetJob(source, 'police', 2) -- false si le métier ou le grade n'existe pas
core:SetJob(source, nil)         -- sans emploi
core:SetFaction(source, 'ballas', 1) -- même fonctionnement que SetJob
```

`AddMoney` et `RemoveMoney` renvoient `false` sans rien changer si le montant n'est pas un entier positif, si le solde est insuffisant ou si le joueur n'a pas de personnage chargé. Teste toujours le retour de `RemoveMoney` avant de donner quoi que ce soit.

| Événement serveur | Arguments |
|---|---|
| `mrvx:characterLoaded` | `source, character` |
| `mrvx:characterUnloaded` | `source, character` |
| `mrvx:moneyChanged` | `source, account, delta, balance, reason` |
| `mrvx:jobChanged` | `source, job` |
| `mrvx:factionChanged` | `source, faction` |
| `mrvx:appearanceChanged` | `source, appearance` |

Écoute-les avec `AddEventHandler`, jamais avec `RegisterNetEvent` : un client pourrait sinon les déclencher lui-même.

### Notifications

```lua
core:Notify(source, { type = 'success', title = 'Garage', message = 'Véhicule rangé', duration = 5000 })
```

Types : `success`, `error`, `warning`, `info` (par défaut). `title` et `duration` (en ms, 5000 par défaut) sont facultatifs. Utilise `-1` comme joueur pour prévenir tout le monde.

### Apparence

Un nouveau personnage passe par l'éditeur d'apparence à sa première apparition, seul dans son instance, et ne peut pas le fermer sans enregistrer. Un personnage créé avant cette fonction y passe à sa prochaine connexion.

```lua
core:OpenSkin(source)      -- rouvre l'éditeur complet, false si le joueur n'est pas en jeu
core:GetAppearance(source) -- nil tant que rien n'est enregistré
```

Seul le serveur ouvre l'éditeur, et une ouverture ne permet qu'un seul enregistrement. Le personnage est immobile et invincible pendant l'édition : vérifie dans ton script que le joueur a le droit de l'ouvrir. Le serveur contrôle les limites générales, mais ne connaît pas le nombre exact de vêtements installés.

Si ton script change le modèle ou la tenue du joueur, `exports.mrvx_core:ApplyAppearance()` côté client remet l'apparence enregistrée.

### Événements réseau sécurisés

Ajoute `server_script '@mrvx_core/lib/net.lua'` à ta ressource, puis :

```lua
MRVX.onNet('shop:buy', { cooldown = 500, args = { 'string', 'integer' } }, function(source, item, count)
    -- Appelé seulement si les types sont corrects et si le délai (en ms) est respecté.
    -- Les valeurs restent à vérifier : count peut être négatif.
end)
```

Types : `string` (1024 octets maximum), `integer`, `number`, `boolean`, ou une fonction `function(value) return true end`.

`core:GetStaffRank(source)` renvoie `'god'`, `'admin'`, `'mod'`, `'sup'` ou `nil`.

## API client

`exports.mrvx_core:GetCharacter()` renvoie une copie pour l'affichage. Les événements `mrvx:characterLoaded` (`character, position, appearance`), `mrvx:characterUpdated` (`character`) et `mrvx:moneyChanged` (`account, balance`) sont aussi reçus côté client.

`exports.mrvx_core:Notify({ type = 'info', message = 'Bonjour' })` affiche une notification au joueur local.

### Bibliothèque UI

Ces fonctions attendent la réponse du joueur : appelle-les dans une commande, un événement ou un `CreateThread`.

```lua
local core = exports.mrvx_core

-- Menu : renvoie `value`, ou la position de l'option si elle n'en a pas. nil si le joueur ferme.
local item = core:OpenMenu({
    title = 'Épicerie',
    description = 'Ouvert 24h/24', -- facultatif, comme icon
    icon = 'store',
    options = {
        { label = "Bouteille d'eau", description = 'Rend 30 % de soif', right = '5 $', icon = 'glass-water', value = 'water' },
        { label = 'Téléphone', description = 'Rupture de stock', icon = 'smartphone', disabled = true },
    },
})

-- Formulaire : renvoie { amount = 250, reason = 'gift', company = 'lsc', receipt = true }, ou nil s'il est annulé.
local transfer = core:OpenForm({
    title = 'Virement',
    submit = 'Envoyer',
    fields = {
        { name = 'amount', label = 'Montant', type = 'number', required = true, min = 1, max = 100000 },
        { name = 'reason', label = 'Motif', type = 'choice', options = {
            { value = 'gift', label = 'Cadeau' }, { value = 'bill', label = 'Facture' },
        } },
        { name = 'company', label = 'Entreprise', type = 'select', required = true, placeholder = 'Choisir une entreprise', options = {
            { value = 'lsc', label = 'Los Santos Customs' }, { value = 'burgershot', label = 'Burger Shot' },
        } },
        { name = 'receipt', label = 'Recevoir un reçu', type = 'checkbox', default = true },
    },
})

-- Confirmation : true ou false.
local sure = core:Confirm({ title = 'Vendre la maison ?', message = 'Action définitive.', confirm = 'Vendre', danger = true })

-- Barre de progression : false si le joueur annule ou meurt, ou si une autre est en cours.
if core:Progress({ label = 'Réparation du moteur', duration = 5000, canCancel = true, canMove = false }) then
    TriggerServerEvent('garage:repair')
end

-- Touche à afficher, jusqu'à HideHint. Ton script gère lui-même l'appui.
core:ShowHint({ key = 'E', label = 'Ranger le véhicule' })
core:HideHint()
```

- Champs de formulaire : `type` vaut `text` (par défaut), `number`, `select` (liste déroulante), `choice` (toutes les options visibles, pour les listes courtes) ou `checkbox`. Sans `default`, `select` reste vide et `choice` prend la première option. `default`, `required`, `placeholder`, `min` et `max` sont facultatifs ; pour un texte, `min` et `max` sont des longueurs.
- Un seul menu, formulaire ou confirmation à la fois : le nouveau ferme l'ancien. Ils ne s'ouvrent pas pendant le choix du personnage ou dans le dashboard, et renvoient alors `nil` (`false` pour `Confirm`).
- Tout disparaît si la ressource qui l'a ouvert s'arrête.
- **Ces réponses viennent du joueur, qui peut les falsifier, durée de la progression comprise.** Revérifie tout côté serveur : prix, montant, distance, droits.

#### Contenu d'un menu

```lua
local choix, valeurs = core:OpenMenu({
    title = 'Personnalisation',
    icon = 'car',
    options = {
        { type = 'carousel', label = 'Couleur', name = 'color', default = 'red',
          choices = { { value = 'black', label = 'Noir' }, { value = 'red', label = 'Rouge' } },
          onChange = function(value) print('aperçu', value) end },
        { type = 'checkbox', label = 'Néons', name = 'neon', default = true },
        { type = 'slider', label = 'Teinte', name = 'tint', min = 0, max = 100, step = 5, unit = '%' },
        { type = 'separator', label = 'Mécanique' },
        { label = 'Moteur', icon = 'cog', options = { -- sous-menu, autant de niveaux que tu veux
            { type = 'checkbox', label = 'Turbo', name = 'turbo' },
            { label = 'Essayer', onSelect = function() print('vroum') end }, -- le menu reste ouvert
        } },
        { label = 'Valider', right = '2 400 $', value = 'buy' }, -- ferme le menu
    },
})
-- choix : 'buy', ou nil si le joueur ferme
-- valeurs : { color = 'red', neon = true, tint = 0, turbo = false }
```

| `type` | Élément | Champs propres |
|---|---|---|
| `button` (par défaut) | Bouton | `value`, ou `onSelect` pour garder le menu ouvert |
| `carousel` | Choix avec flèches | `choices` : textes, ou `{ value, label }` |
| `checkbox` | Case à cocher | |
| `slider` | Curseur | `min`, `max`, `step`, `unit` |
| `separator` | Titre de section | |
| aucun, avec `options` | Sous-menu | `options` |

- `label` est obligatoire. `description`, `icon`, `right` et `disabled` sont facultatifs partout, sauf sur un séparateur, qui n'affiche que `label`.
- `carousel`, `checkbox` et `slider` acceptent `default`, `onChange` (appelé à chaque changement) et `name`, la clé dans `valeurs`.
- `valeurs` est aussi renvoyé quand le joueur ferme le menu, mais pas si un autre menu ou un script le ferme.
- `core:CloseMenu()` ferme le menu depuis un script, par exemple dans un `onSelect`.

### Prompts 3D

Un prompt s'accroche à un endroit ou à une entité. De loin, un point le signale ; de près, celui qui est le plus au centre de l'écran s'ouvre. `E` l'utilise, la molette change d'option (croix directionnelle à la manette).

```lua
local id = exports.mrvx_core:AddPrompt({
    coords = vector3(441.8, -982.0, 30.7), -- ou entity = ped, avec offset = vector3(0.0, 0.0, 0.3)
    distance = 2.0,                        -- pour l'utiliser, 2.0 par défaut
    options = {
        { label = 'Parler', icon = 'message-circle', onSelect = function() TriggerServerEvent('police:talk') end },
        {
            label = 'Ouvrir le vestiaire',
            description = 'Réservé à la police',
            icon = 'shirt',
            hold = 1500, -- maintenir la touche, en ms
            job = 'police', -- ou faction = 'ballas'
            onSelect = function() TriggerServerEvent('police:locker') end,
        },
    },
})

exports.mrvx_core:RemovePrompt(id)
```

- `icon` est un nom de [lucide.dev](https://lucide.dev/icons), `hand` par défaut.
- `job` et `faction` réservent une option aux membres. Avec les deux, il faut appartenir aux deux.
- Pour toute autre condition, ajoute `canInteract = function() return true end`. Il est appelé 4 fois par seconde quand le joueur est proche : il doit répondre tout de suite, sans `Wait`.
- Les prompts d'une ressource disparaissent quand elle s'arrête, et ceux d'une entité quand elle est supprimée.
- Ils sont masqués derrière un mur, dans un véhicule, à la mort et quand une interface est ouverte.
- **`job`, `faction`, `canInteract` et `onSelect` sont vérifiés chez le joueur, qui peut les contourner.** Revérifie toujours la distance et les droits dans ton événement serveur.

## Sauvegarde

Les personnages modifiés sont écrits ensemble, en une seule requête SQL quel que soit le nombre de joueurs, toutes les 60 secondes, ainsi qu'à chaque déconnexion et à l'arrêt de la ressource. Si la base refuse un personnage, les autres sont enregistrés sans lui et la console indique lequel. Un crash du serveur peut donc faire perdre jusqu'à une minute de progression, réglable dans le dashboard.

## Interface

L'interface est en React et TypeScript, dans `mrvx_core/web`. Le dossier compilé `dist` fait partie du dépôt : aucun build n'est nécessaire pour installer MRVX.

Pour la modifier (Node.js et pnpm requis) :

```bash
cd mrvx_core/web
pnpm install
pnpm dev    # aperçu dans le navigateur, avec un panneau de debug
pnpm build  # à lancer avant chaque commit qui touche l'interface
```

Le panneau de debug déclenche chaque interface et affiche ce qu'elle envoie au jeu. Pour y ajouter un cas, complète `scenarios` dans `mrvx_core/web/src/Debug.tsx`. Il est absent de la version compilée.

## Tests en jeu

La ressource `mrvx_test` sert à essayer chaque interface en jeu. Ajoute `ensure mrvx_test` après `mrvx_core` sur ton serveur de développement, et ne la lance pas sur un serveur ouvert aux joueurs. Il faut le grade `admin` ou `god`.

`/test` ouvre la liste, `/test <nom>` lance un test directement :

| Nom | Ce qui s'affiche |
|---|---|
| `menu`, `longmenu`, `form`, `confirm`, `danger` | Menus, formulaire et confirmations |
| `notify`, `progress`, `progressmove`, `hint` | Notifications, barres de progression et touche à afficher |
| `prompt`, `promptped` | Prompts 3D devant toi, puis sur un personnage qui marche |
| `hud`, `vehicle`, `money` | Santé, gilet, munitions, vitesse, minicarte et argent |
| `skin`, `dashboard` | Éditeur d'apparence et dashboard |
| `clear` | Retire ce que les tests ont créé et rend la santé et le gilet d'avant |

La réponse de chaque menu, formulaire, confirmation ou progression s'affiche en notification et dans la console F8. Pour ajouter un test, complète `tests` dans `mrvx_test/client.lua`.

## Tests automatiques

```bash
lua tests/run.lua
lua tests/prompts.lua
lua tests/ui.lua
lua tests/skin.lua
lua tests/selection.lua
lua tests/hud.lua
lua tests/test_commands.lua
```
