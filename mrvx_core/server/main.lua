local MAX_BALANCE = (1 << 53) - 1 -- oxmysql runs on JavaScript: larger integers lose precision

local sessions = {}   -- [source] = { license, busy }
local characters = {} -- [source] = loaded character
local pending = {}    -- [character id] = character with unsaved changes
local flushing = false
local locks = {}      -- [character id] = true while being loaded or edited offline
local dbReady = false

Characters = {} -- used by organizations.lua and dashboard.lua

local function log(message)
    print('^1[mrvx] ' .. message .. '^7')
end

-- Persistence ---------------------------------------------------------------

-- One statement for every pending character: a single database call however many players there are,
-- and a crash cannot save only one side of a payment.
local function saveQuery(rows)
    local selects, values = {}, {}
    for id, c in pairs(rows) do
        local p = c.position
        selects[#selects + 1] = #selects == 0
            and 'SELECT ? AS id, ? AS cash, ? AS bank, ? AS x, ? AS y, ? AS z, ? AS heading, ? AS job, ? AS grade,'
                .. ' ? AS faction, ? AS faction_grade'
            or 'SELECT ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?'
        for _, value in ipairs {
            id, c.cash, c.bank, p.x, p.y, p.z, p.heading, c.job, c.grade, c.faction, c.factionGrade,
        } do
            values[#values + 1] = value
        end
    end
    return ([[
        UPDATE mrvx_characters c JOIN (%s) saved ON saved.id = c.id
        SET c.cash = saved.cash, c.bank = saved.bank, c.x = saved.x, c.y = saved.y, c.z = saved.z,
            c.heading = saved.heading, c.job = saved.job, c.grade = saved.grade,
            c.faction = saved.faction, c.faction_grade = saved.faction_grade, c.last_played = CURRENT_TIMESTAMP
    ]]):format(table.concat(selects, ' UNION ALL ')), values
end

local function flush()
    while flushing do Wait(0) end
    if not next(pending) then return end

    flushing = true
    local rows = pending
    pending = {}
    local ok, err = pcall(MySQL.update.await, saveQuery(rows))
    if not ok then
        log('save failed: ' .. tostring(err))
        -- If the database still answers, one character is to blame: save the others without it.
        local answers = pcall(MySQL.scalar.await, 'SELECT 1')
        for id, c in pairs(rows) do
            local saved = answers and pcall(MySQL.update.await, saveQuery({ [id] = c }))
            if not saved then
                pending[id] = c
                if answers then log(('character %d cannot be saved, will retry'):format(id)) end
            end
        end
    end
    flushing = false
end

local function isFinite(value)
    return value - value == 0 -- false for NaN and infinity, which the database refuses
end

local function trackPosition(src, c)
    if not c.spawned then return end
    local ped = GetPlayerPed(src)
    if ped == 0 then return end
    local coords, last = GetEntityCoords(ped), c.position
    if math.abs(coords.x - last.x) + math.abs(coords.y - last.y) + math.abs(coords.z - last.z) < 1.0 then return end
    local heading = GetEntityHeading(ped)
    if not (isFinite(coords.x) and isFinite(coords.y) and isFinite(coords.z) and isFinite(heading)) then return end
    c.position = { x = coords.x, y = coords.y, z = coords.z, heading = heading }
    pending[c.id] = c
end

local function saveAll()
    for src, c in pairs(characters) do trackPosition(src, c) end
    flush()
end

CreateThread(function()
    Database.prepare()
    SettingsStore.load()
    Staff.load()
    Jobs.load()
    Factions.load()
    dbReady = true

    while true do
        Wait(Settings.saveInterval * 1000)
        saveAll()
    end
end)

AddEventHandler('txAdmin:events:serverShuttingDown', saveAll)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for src, c in pairs(characters) do trackPosition(src, c) end
    -- No await: this resource is about to stop, oxmysql finishes the write.
    if next(pending) then MySQL.update(saveQuery(pending)) end
end)

-- Characters ----------------------------------------------------------------

-- What other resources and the owning client may see.
local function publicData(c)
    return {
        id = c.id, firstName = c.firstName, lastName = c.lastName,
        birthdate = c.birthdate, sex = c.sex, cash = c.cash, bank = c.bank,
        job = Jobs.describe(c.job, c.grade), -- nil without a job
        faction = Factions.describe(c.faction, c.factionGrade),
    }
end

local function sendCharacters(src, message)
    local list = {}
    for i, row in ipairs(Characters.ofAccount(sessions[src].license)) do
        list[i] = publicData(row)
        list[i].playedAgo = row.playedAgo -- minutes, nil when never saved
        list[i].appearance = row.appearance and Appearance.clean(json.decode(row.appearance))
    end
    if not sessions[src] then return end -- left meanwhile
    TriggerClientEvent('mrvx:characters', src, list, Settings.maxCharacters, message)
end

-- Runs one database action at a time per player, and only before a character is loaded.
local function exclusive(src, action)
    local session = sessions[src]
    if not session or session.busy or characters[src] then return end
    session.busy = true
    local ok, err = pcall(action, session)
    session.busy = false
    if not ok then
        log(('player %d: %s'):format(src, err))
        TriggerClientEvent('mrvx:selectionError', src, 'Erreur du serveur, réessaie.')
    end
end

-- One load or offline edit at a time per character, so neither works on outdated values.
local function withLock(id, action)
    while locks[id] do Wait(0) end
    locks[id] = true
    local ok, result, message = pcall(action)
    locks[id] = nil
    if not ok then error(result, 0) end
    return result, message
end

-- What the database holds for a character that left must include its last unsaved changes.
local function requireSaved(id)
    flush()
    if pending[id] then error('character ' .. id .. ' has unsaved changes') end
end

local function findActive(id)
    for src, c in pairs(characters) do
        if c.id == id then return src, c end
    end
end

local function loadCharacter(src, session, id)
    withLock(id, function()
        requireSaved(id)
        local c = MySQL.single.await([[
            SELECT id, first_name AS firstName, last_name AS lastName,
                   DATE_FORMAT(birthdate, '%Y-%m-%d') AS birthdate, sex, cash, bank, x, y, z, heading, job, grade,
                   faction, faction_grade AS factionGrade, appearance
            FROM mrvx_characters WHERE id = ? AND license = ?
        ]], { id, session.license })
        if sessions[src] ~= session then return end -- left while loading
        if not c then return sendCharacters(src, 'Personnage introuvable.') end
        if findActive(id) then return sendCharacters(src, 'Ce personnage est déjà en jeu.') end

        -- Large database numbers may arrive as floats.
        c.cash, c.bank = math.tointeger(c.cash), math.tointeger(c.bank)
        c.job, c.grade = Jobs.resolve(c.job, c.grade)
        c.faction, c.factionGrade = Factions.resolve(c.faction, c.factionGrade)
        c.position = { x = c.x, y = c.y, z = c.z, heading = c.heading }
        c.x, c.y, c.z, c.heading = nil, nil, nil, nil
        c.appearance = c.appearance and Appearance.clean(json.decode(c.appearance))
        characters[src] = c

        -- A new character stays alone until its appearance is saved
        SetPlayerRoutingBucket(src, c.appearance and 0 or src)
        TriggerClientEvent('mrvx:characterLoaded', src, publicData(c), c.position, c.appearance)
        TriggerEvent('mrvx:characterLoaded', src, publicData(c))
    end)
end

MRVX.onNet('mrvx:ready', { cooldown = 2000, args = {} }, function(src)
    if sessions[src] then return end
    local license = GetPlayerIdentifierByType(src, 'license')
    if not license then return DropPlayer(src, 'Licence Rockstar introuvable.') end

    sessions[src] = { license = license }
    SetPlayerRoutingBucket(src, src) -- alone in their own world until a character is loaded
    exclusive(src, function()
        while not dbReady do Wait(100) end
        if not sessions[src] then return end
        local ok = pcall(function()
            MySQL.query.await([[
                INSERT INTO mrvx_users (license, name) VALUES (?, ?)
                ON DUPLICATE KEY UPDATE name = VALUES(name), last_seen = CURRENT_TIMESTAMP
            ]], { license, GetPlayerName(src) })
            if sessions[src] then sendCharacters(src) end
        end)
        if not ok then
            DropPlayer(src, 'Base de données indisponible, réessaie plus tard.')
        end
    end)
end)

MRVX.onNet('mrvx:selectCharacter', { cooldown = 500, args = { 'integer' } }, function(src, id)
    exclusive(src, function(session) loadCharacter(src, session, id) end)
end)

MRVX.onNet('mrvx:createCharacter', {
    cooldown = 500,
    args = { 'string', 'string', 'string', 'string' },
}, function(src, firstName, lastName, birthdate, sex)
    exclusive(src, function(session)
        firstName, lastName = Validate.name(firstName), Validate.name(lastName)
        if not firstName or not lastName then
            return TriggerClientEvent('mrvx:selectionError', src, 'Nom ou prénom invalide (2 à 32 lettres).')
        elseif not Validate.birthdate(birthdate, os.date('%Y-%m-%d')) then
            return TriggerClientEvent('mrvx:selectionError', src,
                ('Date de naissance invalide (%d ans minimum).'):format(Settings.minAge))
        elseif sex ~= 'm' and sex ~= 'f' then
            return
        end

        local count = MySQL.scalar.await('SELECT COUNT(*) FROM mrvx_characters WHERE license = ?', { session.license })
        if count >= Settings.maxCharacters then
            return TriggerClientEvent('mrvx:selectionError', src, 'Nombre maximum de personnages atteint.')
        end

        local spawn = Settings.spawn
        local id = MySQL.insert.await([[
            INSERT INTO mrvx_characters
                (license, first_name, last_name, birthdate, sex, cash, bank, x, y, z, heading)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ]], { session.license, firstName, lastName, birthdate, sex, Settings.startCash, Settings.startBank,
            spawn.x, spawn.y, spawn.z, spawn.heading })
        loadCharacter(src, session, id)
    end)
end)

MRVX.onNet('mrvx:deleteCharacter', { cooldown = 500, args = { 'integer' } }, function(src, id)
    exclusive(src, function(session)
        local done, message = Characters.deleteOwn(session.license, id)
        if not done then return TriggerClientEvent('mrvx:selectionError', src, message) end
        print(('[mrvx] %s (%d) deleted their character %d'):format(GetPlayerName(src), src, id))
        if sessions[src] == session then sendCharacters(src) end
    end)
end)

-- Until the client has teleported, its ped position is meaningless and must not be saved.
MRVX.onNet('mrvx:spawned', { cooldown = 1000, args = {} }, function(src)
    local c = characters[src]
    if not c then return end
    c.spawned = true
    if not c.appearance then OpenSkin(src) end
end)

AddEventHandler('playerDropped', function()
    local src = source
    local c, session = characters[src], sessions[src]
    if c then trackPosition(src, c) end
    sessions[src], characters[src] = nil, nil
    if session then
        MySQL.update('UPDATE mrvx_users SET last_seen = CURRENT_TIMESTAMP WHERE license = ?', { session.license })
    end
    if c then
        TriggerEvent('mrvx:characterUnloaded', src, publicData(c))
        flush()
    end
end)

-- Public API (server exports) -------------------------------------------------

---@param src integer
---@return table? character a copy: changing it has no effect
function GetCharacter(src)
    local c = characters[tonumber(src)]
    return c and publicData(c)
end

local function changeMoney(src, account, amount, sign, reason)
    src = tonumber(src)
    local c = characters[src]
    amount = type(amount) == 'number' and math.tointeger(amount)
    if not c or (account ~= 'cash' and account ~= 'bank') then return false end
    if not amount or amount <= 0 or amount > MAX_BALANCE then return false end

    local balance = c[account] + sign * amount
    if balance < 0 or balance > MAX_BALANCE then return false end

    c[account] = balance
    pending[c.id] = c
    TriggerClientEvent('mrvx:moneyChanged', src, account, balance)
    TriggerEvent('mrvx:moneyChanged', src, account, sign * amount, balance, reason or 'unknown')
    return true
end

---@param account 'cash'|'bank'
---@param amount integer strictly positive
---@param reason string? passed to mrvx:moneyChanged, for logs
---@return boolean success nothing changes when false
function AddMoney(src, account, amount, reason)
    return changeMoney(src, account, amount, 1, reason)
end

---Same as AddMoney; false when the balance is too low.
function RemoveMoney(src, account, amount, reason)
    return changeMoney(src, account, amount, -1, reason)
end

local function characterUpdated(src, c)
    TriggerClientEvent('mrvx:characterUpdated', src, publicData(c))
end

---@param organization table Jobs or Factions
local function changeMembership(src, c, organization, name, gradeId)
    name, gradeId = organization.resolve(name, gradeId)
    c[organization.field], c[organization.gradeField] = name, gradeId
    pending[c.id] = c
    characterUpdated(src, c)
    TriggerEvent(organization.event, src, organization.describe(name, gradeId))
end

local function setMembership(src, organization, name, rank)
    src = tonumber(src)
    local c = characters[src]
    local gradeId = name and organization.gradeAt(name, rank or 1)
    if not c or (name and not gradeId) then return false end
    changeMembership(src, c, organization, name or '', gradeId or 0)
    return true
end

---@param name string? nil to remove the job
---@param rank integer? 1 (lowest, default) and up
---@return boolean success
function SetJob(src, name, rank)
    return setMembership(src, Jobs, name, rank)
end

---Same as SetJob, for the faction.
function SetFaction(src, name, rank)
    return setMembership(src, Factions, name, rank)
end

---@param src integer -1 for everyone
---@param data table see Notify in client/main.lua
function Notify(src, data)
    TriggerClientEvent('mrvx:notify', src, data)
end

exports('Notify', Notify)
exports('GetCharacter', GetCharacter)
exports('SetJob', SetJob)
exports('SetFaction', SetFaction)
exports('AddMoney', AddMoney)
exports('RemoveMoney', RemoveMoney)

-- Salaries --------------------------------------------------------------------

function Characters.paySalaries()
    for src, c in pairs(characters) do
        local job = Jobs.describe(c.job, c.grade)
        if job and job.salary > 0 and AddMoney(src, 'bank', job.salary, 'salary') then
            Notify(src, { type = 'success', title = 'Salaire reçu', message = ('%d $ versés en banque'):format(job.salary) })
        end
    end
end

CreateThread(function()
    local minutes = 0
    while true do
        Wait(60000)
        minutes = minutes + 1
        -- Checked every minute, so a new interval applies without a restart.
        if Settings.payInterval > 0 and minutes >= Settings.payInterval then
            minutes = 0
            Characters.paySalaries()
        end
    end
end)

-- Administration: these work whether or not the character is in game -----------

---@return table? the character itself, not a copy
function Characters.live(src)
    return characters[src]
end

function Characters.findPlayer(license)
    for src, session in pairs(sessions) do
        if session.license == license then return src end
    end
end

function Characters.onlineLicenses()
    local licenses = {}
    for _, session in pairs(sessions) do licenses[#licenses + 1] = session.license end
    return licenses
end

---@return table[] characters of an account, with live values for the one in game
function Characters.ofAccount(license)
    local list = MySQL.query.await([[
        SELECT id, first_name AS firstName, last_name AS lastName,
               DATE_FORMAT(birthdate, '%Y-%m-%d') AS birthdate, sex, cash, bank, job, grade,
               faction, faction_grade AS factionGrade, appearance,
               TIMESTAMPDIFF(MINUTE, last_played, CURRENT_TIMESTAMP) AS playedAgo
        FROM mrvx_characters WHERE license = ? ORDER BY id
    ]], { license })
    for _, row in ipairs(list) do
        local _, live = findActive(row.id)
        live = live or pending[row.id]
        row.active = findActive(row.id) ~= nil
        for _, key in ipairs { 'cash', 'bank', 'job', 'grade', 'faction', 'factionGrade' } do row[key] = (live or row)[key] end
        row.cash, row.bank = math.tointeger(row.cash), math.tointeger(row.bank)
        row.job, row.grade = Jobs.resolve(row.job, row.grade)
        row.faction, row.factionGrade = Factions.resolve(row.faction, row.factionGrade)
    end
    return list
end

---Runs `online(src, c)` when the character is in game, otherwise `offline()` with the database up to date.
local function edit(id, online, offline)
    return withLock(id, function()
        local src, c = findActive(id)
        if src then return online(src, c) end
        requireSaved(id)
        return offline()
    end)
end

---@param amount integer negative to take money
function Characters.changeMoney(id, account, amount, reason)
    if account ~= 'cash' and account ~= 'bank' then return nil, 'Compte invalide.' end
    if amount == 0 or math.abs(amount) > MAX_BALANCE then return nil, 'Montant invalide.' end
    local done = edit(id, function(src)
        return (amount > 0 and AddMoney or RemoveMoney)(src, account, math.abs(amount), reason)
    end, function()
        return MySQL.update.await(
            ('UPDATE mrvx_characters SET %s = %s + ? WHERE id = ? AND %s + ? BETWEEN 0 AND ?'):format(account, account, account),
            { amount, id, amount, MAX_BALANCE }) > 0
    end)
    if not done then return nil, 'Montant refusé : solde insuffisant ou personnage introuvable.' end
    return true
end

---@param organization table Jobs or Factions
---@param name string '' for none
function Characters.setMembership(id, organization, name, gradeId)
    if name == '' then
        gradeId = 0
    else
        local found, grade = organization.resolve(name, gradeId)
        if found ~= name or grade ~= gradeId then return nil, organization.unknown end
    end
    return edit(id, function(src, c)
        changeMembership(src, c, organization, name, gradeId)
        return true
    end, function()
        MySQL.update.await(('UPDATE mrvx_characters SET %s = ?, %s = ? WHERE id = ?')
            :format(organization.column, organization.gradeColumn), { name, gradeId, id })
        return true
    end)
end

function Characters.setIdentity(id, firstName, lastName, birthdate)
    firstName, lastName = Validate.name(firstName), Validate.name(lastName)
    if not firstName or not lastName then return nil, 'Nom ou prénom invalide (2 à 32 lettres).' end
    if not Validate.birthdate(birthdate, os.date('%Y-%m-%d')) then return nil, 'Date de naissance invalide.' end

    local function write()
        MySQL.update.await('UPDATE mrvx_characters SET first_name = ?, last_name = ?, birthdate = ? WHERE id = ?',
            { firstName, lastName, birthdate, id })
        return true
    end
    return edit(id, function(src, c)
        write()
        c.firstName, c.lastName, c.birthdate = firstName, lastName, birthdate
        if characters[src] == c then characterUpdated(src, c) end
        return true
    end, write)
end

function Characters.delete(id)
    return edit(id, function()
        return nil, 'Ce personnage est en jeu : expulse le joueur avant de le supprimer.'
    end, function()
        MySQL.update.await('DELETE FROM mrvx_characters WHERE id = ?', { id })
        return true
    end)
end

---For the player themself: only their own characters, and not right after creating them.
function Characters.deleteOwn(license, id)
    return edit(id, function()
        return nil, 'Ce personnage est en jeu.'
    end, function()
        local deleted = MySQL.update.await([[
            DELETE FROM mrvx_characters
            WHERE id = ? AND license = ? AND created_at <= CURRENT_TIMESTAMP - INTERVAL ? HOUR
        ]], { id, license, Settings.deleteAfter })
        if deleted > 0 then return true end
        return nil, ('Un personnage ne peut être supprimé que %d h après sa création.'):format(Settings.deleteAfter)
    end)
end

---Called when a job or faction was edited or deleted: online members follow the change at once.
function Characters.refreshMembers(organization, name)
    for src, c in pairs(characters) do
        if c[organization.field] == name then changeMembership(src, c, organization, name, c[organization.gradeField]) end
    end
end
