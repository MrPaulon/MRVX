-- Staff ranks, stored in mrvx_users and kept in memory: checking a permission never queries the database.
-- The lowest rank for each permission is a setting (access.<permission>). Only god can manage ranks and
-- those settings, so nobody can raise their own rights.
Staff = {}

local LEVELS = { sup = 1, mod = 2, admin = 3, god = 4 }
local LABELS = { sup = 'Support', mod = 'Modérateur', admin = 'Administrateur', god = 'God' }
local PERMISSIONS = { 'players', 'kick', 'characters', 'jobs', 'factions', 'settings' }

local ranks = {} -- [license] = rank, staff members only

function Staff.load()
    for _, row in ipairs(MySQL.query.await("SELECT license, staff FROM mrvx_users WHERE staff <> ''")) do
        ranks[row.license] = row.staff
    end
end

function Staff.isRank(value)
    return LEVELS[value] ~= nil
end

function Staff.rankOf(license)
    return ranks[license]
end

local function level(src)
    if src == 0 then return LEVELS.god end -- server console
    return LEVELS[ranks[GetPlayerIdentifierByType(src, 'license')]] or 0
end

function Staff.isGod(src)
    return level(src) == LEVELS.god
end

---@param permission 'players'|'kick'|'characters'|'jobs'|'factions'|'settings'|'staff'
function Staff.can(src, permission)
    if permission == 'staff' then return Staff.isGod(src) end
    return level(src) >= LEVELS[Settings['access.' .. permission]]
end

---@return string[] everything this player may do, empty for a regular player
function Staff.permissions(src)
    local list = {}
    for _, permission in ipairs(PERMISSIONS) do
        if Staff.can(src, permission) then list[#list + 1] = permission end
    end
    if Staff.isGod(src) then list[#list + 1] = 'staff' end
    return list
end

---A staff member cannot act against someone of the same rank or above, except god.
function Staff.outranks(src, license)
    return Staff.isGod(src) or level(src) > (LEVELS[ranks[license]] or 0)
end

---@param rank string '' to remove the player from the staff
function Staff.set(src, license, rank)
    if not Staff.isGod(src) then return nil, 'Accès refusé.' end
    if type(license) ~= 'string' or (rank ~= '' and not Staff.isRank(rank)) then return nil, 'Grade invalide.' end
    -- A god cannot lock themselves out by mistake; the console can still do it.
    if src ~= 0 and GetPlayerIdentifierByType(src, 'license') == license then
        return nil, 'Tu ne peux pas modifier ton propre grade.'
    end
    if MySQL.update.await('UPDATE mrvx_users SET staff = ? WHERE license = ?', { rank, license }) == 0 then
        return nil, "Ce joueur ne s'est jamais connecté."
    end
    ranks[license] = rank ~= '' and rank or nil
    Audit(src, ('set staff rank of %s to "%s"'):format(license, rank))

    local target = Characters.findPlayer(license)
    if target then
        Notify(target, { type = 'info', title = 'Staff',
            message = rank ~= '' and 'Ton nouveau grade : ' .. LABELS[rank] or "Tu ne fais plus partie du staff." })
    end
    return true
end

---@return 'god'|'admin'|'mod'|'sup'|nil
exports('GetStaffRank', function(src)
    return ranks[GetPlayerIdentifierByType(src, 'license')]
end)
