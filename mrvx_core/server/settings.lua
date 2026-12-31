-- Server settings, edited from the dashboard and stored in mrvx_settings.
-- Settings.<key> always holds the live value: read it when needed, never copy it at startup.
Settings = {}
SettingsStore = {}

local groups = {
    {
        label = 'Staff',
        godOnly = true, -- otherwise anyone with access to the settings could raise their own rights
        settings = {
            { key = 'access.players', label = 'Gérer les joueurs', type = 'rank', default = 'sup',
                description = 'Voir les joueurs et leurs personnages, aller vers eux, les amener. Commandes /goto et /bring.' },
            { key = 'access.kick', label = 'Expulser', type = 'rank', default = 'mod',
                description = 'Expulser un joueur de grade inférieur. Commande /kick.' },
            { key = 'access.characters', label = 'Modifier les personnages', type = 'rank', default = 'admin',
                description = 'Identité, argent, métier, faction, apparence et suppression. Commandes /givemoney, /takemoney et /skin.' },
            { key = 'access.jobs', label = 'Gérer les métiers', type = 'rank', default = 'admin',
                description = 'Créer, modifier et supprimer les métiers, grades et salaires.' },
            { key = 'access.factions', label = 'Gérer les factions', type = 'rank', default = 'admin',
                description = 'Créer, modifier et supprimer les factions et leurs grades.' },
            { key = 'access.settings', label = 'Modifier les paramètres', type = 'rank', default = 'god',
                description = 'Tous les paramètres, sauf ceux de cette page, réservés aux god.' },
        },
    },
    {
        label = 'Personnages',
        settings = {
            { key = 'maxCharacters', label = 'Personnages par joueur', type = 'integer', default = 3, min = 1, max = 20,
                description = 'Les personnages déjà créés sont conservés si tu baisses cette limite.' },
            { key = 'minAge', label = 'Âge minimum', type = 'integer', default = 18, min = 0, max = 100, unit = 'ans',
                description = "Âge minimum d'un nouveau personnage." },
            { key = 'startCash', label = 'Liquide de départ', type = 'integer', default = 500, min = 0, max = 1000000000, unit = '$',
                description = "Argent liquide d'un nouveau personnage." },
            { key = 'startBank', label = 'Banque de départ', type = 'integer', default = 5000, min = 0, max = 1000000000, unit = '$',
                description = "Solde bancaire d'un nouveau personnage." },
            { key = 'deleteAfter', label = 'Délai avant suppression', type = 'integer', default = 24, min = 0, max = 87600, unit = 'heures',
                description = "Un joueur peut supprimer son personnage passé ce délai, qui l'empêche d'en recréer pour cumuler l'argent de départ." },
        },
    },
    {
        label = 'Décors',
        settings = {
            { key = 'scene.bus', label = 'Arrêt de bus', type = 'position', public = true,
                default = { x = -1170.84, y = -1474.19, z = 4.38, heading = 125.0 },
                description = 'Assis : place-toi à moins de 3 mètres d\'un banc ou d\'un abribus.' },
            { key = 'scene.pier', label = 'Jetée', type = 'position', public = true,
                default = { x = -1858.5, y = -1190.4, z = 13.04, heading = 50.0 },
                description = 'Accoudé : place-toi face à une barrière, à moins de 3 mètres.' },
            { key = 'scene.home', label = 'Maison', type = 'position', public = true,
                default = { x = -802.5, y = 172.6, z = 72.84, heading = 301.0 },
                description = 'Assis sur son téléphone : place-toi à moins de 3 mètres d\'un canapé ou d\'une chaise.' },
            { key = 'scene.beach', label = 'Plage', type = 'position', public = true,
                default = { x = -1385.0, y = -1438.0, z = 5.0, heading = 110.0 },
                description = 'Assis par terre : le personnage regarde dans ta direction.' },
        },
    },
    {
        label = 'Apparition',
        settings = {
            { key = 'spawn', label = "Point d'apparition", type = 'position', public = true,
                default = { x = -1037.7, y = -2737.8, z = 20.17, heading = 327.0 },
                description = 'Première apparition des nouveaux personnages et réapparition après la mort.' },
            { key = 'respawnDelay', label = 'Réapparition après la mort', type = 'integer', public = true,
                default = 10, min = 0, max = 3600, unit = 'secondes',
                description = '0 pour laisser une autre ressource gérer la mort.' },
        },
    },
    {
        label = 'Interactions',
        settings = {
            { key = 'promptDistance', label = "Distance d'affichage", type = 'integer', public = true,
                default = 8, min = 1, max = 50, unit = 'mètres',
                description = "Distance à laquelle un point signale qu'une interaction est possible." },
        },
    },
    {
        label = 'Salaires',
        settings = {
            { key = 'payInterval', label = 'Fréquence des salaires', type = 'integer', default = 30, min = 0, max = 1440, unit = 'minutes',
                description = 'Versés en banque aux joueurs connectés. 0 pour ne plus en verser.' },
        },
    },
    {
        label = 'Serveur',
        settings = {
            { key = 'saveInterval', label = 'Fréquence des sauvegardes', type = 'integer', default = 60, min = 10, max = 600, unit = 'secondes',
                description = 'Progression maximale perdue si le serveur plante.' },
        },
    },
}

local definitions = {}

local function apply(key, value)
    Settings[key] = value
    -- Clients can read GlobalState but only the server can write it.
    if definitions[key].public then GlobalState['mrvx:' .. key] = value end
end

for _, group in ipairs(groups) do
    for _, definition in ipairs(group.settings) do
        definition.godOnly = group.godOnly
        definitions[definition.key] = definition
        apply(definition.key, definition.default)
    end
end

---@return any value nil when invalid
---@return string? message
local function check(definition, value)
    if definition.type == 'rank' then
        if Staff.isRank(value) then return value end
        return nil, definition.label .. ' : grade invalide.'
    end
    if definition.type == 'integer' then
        value = type(value) == 'number' and math.tointeger(value)
        if value and value >= definition.min and value <= definition.max then return value end
        return nil, ('%s : nombre entier entre %d et %d.'):format(definition.label, definition.min, definition.max)
    end

    local position = {}
    for _, axis in ipairs { 'x', 'y', 'z', 'heading' } do
        local v = type(value) == 'table' and value[axis]
        if type(v) ~= 'number' or not (v > -20000 and v < 20000) then
            return nil, definition.label .. ' : position invalide.'
        end
        position[axis] = v + 0.0
    end
    return position
end

function SettingsStore.load()
    for _, row in ipairs(MySQL.query.await('SELECT name, value FROM mrvx_settings')) do
        local definition = definitions[row.name]
        local value = definition and check(definition, json.decode(row.value))
        if value ~= nil then
            apply(row.name, value)
        else
            print(('^3[mrvx] ignored stored setting "%s"^7'):format(row.name))
        end
    end
end

---@param isGod boolean
function SettingsStore.list(isGod)
    local result = {}
    for _, group in ipairs(groups) do
        local settings = {}
        for j, definition in ipairs(group.settings) do
            local setting = { value = Settings[definition.key] }
            for k, v in pairs(definition) do setting[k] = v end
            settings[j] = setting
        end
        if isGod or not group.godOnly then result[#result + 1] = { label = group.label, settings = settings } end
    end
    return result
end

---All or nothing: one invalid value and nothing is saved.
---@param values table<string, any>
---@param isGod boolean
function SettingsStore.save(values, isGod)
    local checked, queries = {}, {}
    for key, raw in pairs(values) do
        if not definitions[key] then return nil, 'Paramètre inconnu.' end
        if definitions[key].godOnly and not isGod then return nil, 'Accès refusé.' end
        local value, message = check(definitions[key], raw)
        if value == nil then return nil, message end
        checked[key] = value
        queries[#queries + 1] = {
            query = 'REPLACE INTO mrvx_settings (name, value) VALUES (?, ?)',
            values = { key, json.encode(value) },
        }
    end
    if #queries == 0 then return true end
    if not MySQL.transaction.await(queries) then error('settings not saved') end
    for key, value in pairs(checked) do apply(key, value) end
    return true
end
