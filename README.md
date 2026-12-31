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
| `/setstaff <id ou license:...> <god\|admin\|mod\|sup\|none>` | Change un grade (god ou console du serveur) |

Les commandes suivent les mêmes droits que le dashboard et fonctionnent aussi dans la console du serveur, sauf `goto` et `bring`.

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

Écoute-les avec `AddEventHandler`, jamais avec `RegisterNetEvent` : un client pourrait sinon les déclencher lui-même.

### Notifications

```lua
core:Notify(source, { type = 'success', title = 'Garage', message = 'Véhicule rangé', duration = 5000 })
```

Types : `success`, `error`, `warning`, `info` (par défaut). `title` et `duration` (en ms, 5000 par défaut) sont facultatifs. Utilise `-1` comme joueur pour prévenir tout le monde.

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

`exports.mrvx_core:GetCharacter()` renvoie une copie pour l'affichage. Les événements `mrvx:characterLoaded` (`character, position`), `mrvx:characterUpdated` (`character`) et `mrvx:moneyChanged` (`account, balance`) sont aussi reçus côté client.

`exports.mrvx_core:Notify({ type = 'info', message = 'Bonjour' })` affiche une notification au joueur local.

## Sauvegarde

Les personnages modifiés sont écrits ensemble, en une seule requête SQL quel que soit le nombre de joueurs, toutes les 60 secondes, ainsi qu'à chaque déconnexion et à l'arrêt de la ressource. Un crash du serveur peut donc faire perdre jusqu'à une minute de progression, réglable dans le dashboard.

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

## Tests

```bash
lua tests/run.lua
```
