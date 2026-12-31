-- Requests from the admin dashboard. The staff rank is checked on every request: the client is never trusted.
local actions = {}

---@param permissions string[] having one of them is enough, see Staff.can
---@param run fun(src: integer, data: table): any, string? result, or nil and a message for the admin
local function action(name, permissions, run)
    actions[name] = { permissions = permissions, run = run }
end

local function allowed(src, permissions)
    for _, permission in ipairs(permissions) do
        if Staff.can(src, permission) then return true end
    end
    return false
end

local MAX_PER_SECOND = 15 -- the page sends a few at once when it opens
local recent = {} -- [source] = { since, count }

local function tooMany(src)
    local now, window = GetGameTimer(), recent[src]
    if not window or now - window.since >= 1000 then
        window = { since = now, count = 0 }
        recent[src] = window
    end
    window.count = window.count + 1
    return window.count > MAX_PER_SECOND
end

AddEventHandler('playerDropped', function() recent[source] = nil end)

local function integer(value)
    return type(value) == 'number' and math.tointeger(value) or nil
end

MRVX.onNet('mrvx:openDashboard', { cooldown = 500, args = {} }, function(src)
    if not GetCharacter(src) then return end
    local permissions = Staff.permissions(src)
    if #permissions == 0 then
        return Notify(src, { type = 'error', title = 'Dashboard', message = "Tu n'y as pas accès." })
    end
    TriggerClientEvent('mrvx:openDashboard', src, permissions)
end)

MRVX.onNet('mrvx:dashboard', {
    cooldown = 0, -- the page loads several lists at once: see tooMany
    args = { 'integer', 'string', function(v) return type(v) == 'table' end },
}, function(src, requestId, name, data)
    local ok, result, message = false, nil, 'Accès refusé.'
    if tooMany(src) then
        message = 'Trop de requêtes, réessaie dans un instant.'
    elseif actions[name] and GetCharacter(src) and allowed(src, actions[name].permissions) then
        ok, result, message = pcall(actions[name].run, src, data)
        if not ok then
            print(('^1[mrvx] dashboard %s: %s^7'):format(name, result))
            result, message = nil, "Erreur du serveur : rien n'a été enregistré."
        end
    end
    local success = result ~= nil and result ~= false
    TriggerClientEvent('mrvx:dashboardResult', src, requestId, success, success and result or message)
end)

-- Players ---------------------------------------------------------------------

action('players.list', { 'players' }, function(_, data)
    local search = type(data.search) == 'string' and data.search:sub(1, 64) or ''
    local pattern = '%' .. search:gsub('[\\%%_]', '\\%0') .. '%'
    local online = Characters.onlineLicenses()
    local onlineOnly = data.filter == 'online'
    local list = MySQL.query.await(([[
        SELECT license, name, UNIX_TIMESTAMP(last_seen) AS lastSeen FROM mrvx_users u
        WHERE (name LIKE ? OR license LIKE ? OR EXISTS (
            SELECT 1 FROM mrvx_characters c
            WHERE c.license = u.license AND CONCAT(c.first_name, ' ', c.last_name) LIKE ?
        )) %s
        ORDER BY license IN (?) DESC, last_seen DESC LIMIT 100
    ]]):format(onlineOnly and 'AND license IN (?)' or data.filter == 'staff' and "AND staff <> ''" or ''),
        onlineOnly and { pattern, pattern, pattern, online, online } or { pattern, pattern, pattern, online })
    for _, player in ipairs(list) do
        player.staff = Staff.rankOf(player.license)
        player.id = Characters.findPlayer(player.license)
        local character = player.id and GetCharacter(player.id)
        player.character = character and character.firstName .. ' ' .. character.lastName
    end
    return list
end)

action('players.characters', { 'players', 'characters' }, function(_, data)
    if type(data.license) ~= 'string' then return nil, 'Joueur invalide.' end
    return Characters.ofAccount(data.license)
end)

-- The page sends a license, not a server id: an id may belong to someone else since it was displayed.
local function onlineAction(name, permission, run)
    action(name, { permission }, function(src, data)
        local target = Characters.findPlayer(data.license)
        if not target then return nil, "Ce joueur n'est plus connecté." end
        return run(src, target, data)
    end)
end

onlineAction('players.kick', 'kick', function(src, target, data)
    return Kick(src, target, type(data.reason) == 'string' and data.reason:sub(1, 200) or nil)
end)

onlineAction('players.goto', 'players', function(src, target)
    if not Teleport(src, src, target) then return nil, "Ce joueur n'a pas encore de personnage en jeu." end
    return true
end)

onlineAction('players.bring', 'players', function(src, target)
    if not Teleport(src, target, src) then return nil, "Ce joueur n'a pas encore de personnage en jeu." end
    return true
end)

onlineAction('players.skin', 'characters', function(src, target)
    if not EditSkin(src, target) then return nil, "Ce joueur n'a pas encore de personnage en jeu." end
    return true
end)

action('staff.set', { 'staff' }, function(src, data) return Staff.set(src, data.license, data.rank) end)

-- Characters ------------------------------------------------------------------

local function characterAction(name, describe, run)
    action('characters.' .. name, { 'characters' }, function(src, data)
        local id = integer(data.id)
        if not id then return nil, 'Personnage invalide.' end
        local result, message = run(id, data, src)
        if result then Audit(src, ('%s, character %d'):format(describe(data), id)) end
        return result, message
    end)
end

characterAction('money', function(data) return ('changed %s by %d'):format(data.account, data.amount) end,
    function(id, data, src)
        local amount = integer(data.amount)
        if not amount then return nil, 'Montant invalide.' end
        return Characters.changeMoney(id, data.account, amount, 'admin:' .. src)
    end)

for name, organization in pairs { job = Jobs, faction = Factions } do
    characterAction(name, function(data) return ('set %s "%s" (grade %s)'):format(name, data.name, data.grade) end,
        function(id, data)
            if type(data.name) ~= 'string' then return nil, organization.unknown end
            return Characters.setMembership(id, organization, data.name, integer(data.grade))
        end)
end

characterAction('identity', function(data) return ('renamed to %s %s'):format(data.firstName, data.lastName) end,
    function(id, data) return Characters.setIdentity(id, data.firstName, data.lastName, data.birthdate) end)

characterAction('delete', function() return 'deleted' end, function(id) return Characters.delete(id) end)

-- Jobs and factions -------------------------------------------------------------

for permission, organization in pairs { jobs = Jobs, factions = Factions } do
    action(permission .. '.list', { permission, 'characters' }, function() return organization.list() end)

    action(permission .. '.save', { permission }, function(src, data)
        local item, message = organization.save(data)
        if item then Audit(src, ('saved %s %s: %s'):format(permission, item.name, json.encode(item))) end
        return item, message
    end)

    action(permission .. '.delete', { permission }, function(src, data)
        local done, message = organization.delete(data.name)
        if done then Audit(src, ('deleted %s %s'):format(permission, data.name)) end
        return done, message
    end)
end

-- Settings ----------------------------------------------------------------------

action('settings.list', { 'settings' }, function(src) return SettingsStore.list(Staff.isGod(src)) end)

action('settings.save', { 'settings' }, function(src, data)
    if type(data.values) ~= 'table' then return nil, 'Paramètres invalides.' end
    local done, message = SettingsStore.save(data.values, Staff.isGod(src))
    if done then Audit(src, 'saved settings: ' .. json.encode(data.values)) end
    return done, message
end)

action('settings.position', { 'settings' }, function(src)
    local ped = GetPlayerPed(src)
    local coords = GetEntityCoords(ped)
    return { x = coords.x, y = coords.y, z = coords.z, heading = GetEntityHeading(ped) }
end)
