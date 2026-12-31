-- Runs the real server files against stubbed FiveM natives: lua tests/run.lua (from the repo root)
local handlers, commands, sent, threads = {}, {}, {}, {}
local rows, clock, dbDown, sqlLog = {}, 0, false, {}
local coords = {}

local function run(fn, ...)
    local co = coroutine.create(fn)
    local ok, err = coroutine.resume(co, ...)
    assert(ok, err)
    if coroutine.status(co) ~= 'dead' then threads[#threads + 1] = co end
end
local function tick()
    local current = threads
    threads = {}
    for _, co in ipairs(current) do
        assert(coroutine.resume(co))
        if coroutine.status(co) ~= 'dead' then threads[#threads + 1] = co end
    end
end

CreateThread = run
Wait = coroutine.yield
AddEventHandler = function(name, fn)
    handlers[name] = handlers[name] or {}
    table.insert(handlers[name], fn)
end
RegisterNetEvent = AddEventHandler
TriggerEvent = function() end
TriggerClientEvent = function(name, src, ...) sent[#sent + 1] = { name = name, src = src, ... } end
GetGameTimer = function() return clock end
GetCurrentResourceName = function() return 'mrvx_core' end
GetPlayerIdentifierByType = function(src) return 'license:' .. (src == 9 and 1 or src) end
GetPlayerName = function(src) return 'player' .. src end
GetPlayerPed = function(src) return src end
GetEntityCoords = function(ped) return coords[ped] or { x = 0, y = 0, z = 0 } end
GetEntityHeading = function() return 90.0 end
SetEntityCoords = function(ped, x, y, z) coords[ped] = { x = x, y = y, z = z } end
local buckets = {}
SetPlayerRoutingBucket = function(src, bucket) buckets[src] = bucket end
RegisterCommand = function(name, fn, restricted) commands[name] = { fn = fn, restricted = restricted } end
exports = function() end
local realPrint = print
print = function() end

local function copy(v)
    if type(v) ~= 'table' then return v end
    local result = {}
    for k, x in pairs(v) do result[k] = copy(x) end
    return result
end
local documents = {}
json = {
    encode = function(v) documents[#documents + 1] = copy(v) return 'json' .. #documents end,
    decode = function(s) return copy(documents[tonumber(s:sub(5))]) end,
}
GlobalState = {}

-- In-memory stand-in for the queries the core runs, matched on their text.
local jobRows, settingRows, userRows, dropped = {}, {}, {}, nil
DropPlayer = function(src) dropped = src end
local saves, refused = 0, nil -- refused: id of a character the database rejects
local columns = { cash = 1, bank = 2, x = 3, y = 4, z = 5, heading = 6, job = 7, grade = 8, faction = 9, factionGrade = 10 }
local function each(filter)
    local list = {}
    for _, r in pairs(rows) do if filter(r) then list[#list + 1] = copy(r) end end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end
local statements = {
    { 'INTERVAL ? HOUR', function(p) -- characters are created at 0 h in these tests
        local r = rows[p[1]]
        if not r or r.license ~= p[2] or p[3] > 0 then return 0 end
        rows[p[1]] = nil
        return 1
    end },
    { 'CREATE TABLE', function() return {} end },
    { 'SHOW COLUMNS', function() return {} end },
    { 'ALTER TABLE', function() return {} end },
    { 'FROM mrvx_settings', function() return copy(settingRows) end },
    { 'SELECT name, label, grades', function() return copy(jobRows) end },
    { 'INSERT INTO mrvx_users', function(p) userRows[p[1]] = p[2] end },
    { 'SELECT license, staff', function() return { { license = 'license:50', staff = 'mod' } } end },
    { 'SET staff = ?', function(p) return userRows[p[2]] and 1 or 0 end },
    { 'UPDATE mrvx_users', function() end },
    { 'FROM mrvx_users', function()
        local list = {}
        for license, name in pairs(userRows) do list[#list + 1] = { license = license, name = name, lastSeen = 1 } end
        return list
    end },
    { 'SELECT COUNT', function(p) return #each(function(r) return r.license == p[1] end) end },
    { 'INSERT INTO mrvx_characters', function(p)
        local id = #rows + 1
        rows[id] = { id = id, license = p[1], firstName = p[2], lastName = p[3], birthdate = p[4], sex = p[5],
            cash = p[6], bank = p[7], x = p[8], y = p[9], z = p[10], heading = p[11], job = '', grade = 0, faction = '', factionGrade = 0 }
        return id
    end },
    { 'WHERE id = ? AND license', function(p)
        local r = rows[p[1]]
        if not r or r.license ~= p[2] then return end
        r = copy(r)
        r.cash = r.cash + 0.0 -- oxmysql may return floats
        return r
    end },
    { 'FROM mrvx_characters WHERE license', function(p) return each(function(r) return r.license == p[1] end) end },
    { 'SET appearance', function(p) rows[p[2]].appearance = p[1] return 1 end },
    { 'SELECT 1', function() return 1 end },
    { 'SET c.cash = saved.cash', function(p)
        for first = 1, #p, 11 do assert(p[first] ~= refused, 'invalid row') end
        saves = saves + 1
        for first = 1, #p, 11 do
            for name, i in pairs(columns) do rows[p[first]][name] = p[first + i] end
        end
    end },
    { 'SET cash = cash', function(p)
        local r = rows[p[2]]
        if not r or r.cash + p[1] < 0 or r.cash + p[1] > p[4] then return 0 end
        r.cash = r.cash + p[1]
        return 1
    end },
    { 'SET first_name', function(p) local r = rows[p[4]] r.firstName, r.lastName, r.birthdate = p[1], p[2], p[3] return 1 end },
    { 'SET faction = ?', function(p) rows[p[3]].faction, rows[p[3]].factionGrade = p[1], p[2] return 1 end },
    { "SET faction = ''", function(p) for _, r in pairs(rows) do if r.faction == p[1] then r.faction, r.factionGrade = '', 0 end end end },
    { 'SET faction_grade', function(p, sql)
        for _, r in pairs(rows) do
            if r.faction == p[2] and not (sql:match('%((.-)%)') .. ','):find(r.factionGrade .. ',', 1, true) then r.factionGrade = p[1] end
        end
    end },
    { 'SET job = ?, grade', function(p) rows[p[3]].job, rows[p[3]].grade = p[1], p[2] return 1 end },
    { "SET job = ''", function(p) for _, r in pairs(rows) do if r.job == p[1] then r.job, r.grade = '', 0 end end end },
    { 'SET grade = ?', function(p, sql)
        for _, r in pairs(rows) do
            if r.job == p[2] and not (sql:match('%((.-)%)') .. ','):find(r.grade .. ',', 1, true) then r.grade = p[1] end
        end
    end },
    { 'REPLACE INTO mrvx_jobs', function() end },
    { 'REPLACE INTO mrvx_settings', function(p) settingRows[#settingRows + 1] = { name = p[1], value = p[2] } end },
    { 'REPLACE INTO mrvx_factions', function() end },
    { 'DELETE FROM mrvx_factions', function() end },
    { 'DELETE FROM mrvx_jobs', function() end },
    { 'DELETE FROM mrvx_characters', function(p) rows[p[1]] = nil return 1 end },
}
local function execute(sql, params)
    sqlLog[#sqlLog + 1] = { sql, params }
    for _, statement in ipairs(statements) do
        if sql:find(statement[1], 1, true) then return statement[2](params, sql) end
    end
    error('unexpected query: ' .. sql)
end
local function await(sql, params)
    Wait()
    if dbDown then error('database down') end
    return execute(sql, params)
end
MySQL = { update = setmetatable({ await = await }, { __call = function(_, sql, params) execute(sql, params) end }) }
for _, method in ipairs { 'query', 'scalar', 'insert', 'single' } do MySQL[method] = { await = await } end
MySQL.transaction = { await = function(queries)
    Wait()
    if dbDown then return false end -- like oxmysql
    for _, q in ipairs(queries) do execute(q.query, q.values) end
    return true
end }

for _, file in ipairs {
    'lib/net', 'lib/appearance', 'server/validate', 'server/database', 'server/settings', 'server/staff', 'server/organizations',
    'server/main', 'server/skin', 'server/admin', 'server/dashboard',
} do
    dofile('mrvx_core/' .. file .. '.lua')
end

local function fire(name, src, ...)
    clock = clock + 5000
    source = src
    for _, fn in ipairs(handlers[name]) do run(fn, ...) end
end
local function settle() for _ = 1, 20 do tick() end end
local function last(name)
    for i = #sent, 1, -1 do if sent[i].name == name then return sent[i] end end
end
local function join(src) fire('mrvx:ready', src) settle() end
local function create(src, first) fire('mrvx:createCharacter', src, first, 'Dupont', '1990-02-28', 'm') settle() end
settle()

-- Validation
assert(Validate.name(' Élodie ') == 'Élodie')
assert(Validate.name("O'Neil") and Validate.name('Jean-Luc'))
for _, bad in ipairs { 'A', '<b>x</b>', '^1Bob', 'Bob3', ('a'):rep(33), '\xff\xfe\xfd' } do assert(not Validate.name(bad), bad) end
local today = '2026-12-31'
assert(Validate.birthdate('1960-02-29', today) and Validate.birthdate('2008-12-31', today))
for _, bad in ipairs { '2009-01-01', '1990-02-29', '1990-13-01', '1990-00-10', '1899-01-01', '1990-1-1', 'x' } do
    assert(not Validate.birthdate(bad, today), bad)
end

-- Net layer
local calls = 0
MRVX.onNet('t', { cooldown = 100, args = { 'integer', 'number' } }, function() calls = calls + 1 end)
fire('t', 1, 1, 1.5)
assert(calls == 1)
source = 1
run(handlers.t[1], 1, 1.5)
assert(calls == 1, 'cooldown')
fire('t', 1, 1.5, 1) fire('t', 1, 1) fire('t', 1, 1, 0 / 0) fire('t', 1, 1, math.huge) fire('t', 1, 1, 1, 1) fire('t', 1, {}, 1)
fire('t', '', 1, 1)
assert(calls == 1, 'invalid arguments')
assert(not pcall(MRVX.onNet, 'u', { cooldown = 0, args = { 'typo' } }, print))

-- Creation, ownership, limits
join(1)
assert(#last('mrvx:characters')[1] == 0)
fire('mrvx:createCharacter', 1, '<x>', 'Dupont', '1990-02-28', 'm') settle()
assert(#rows == 0 and last('mrvx:selectionError'))
create(1, 'Jean')
assert(#rows == 1 and GetCharacter(1).cash == Settings.startCash)
assert(math.type(GetCharacter(1).cash) == 'integer')
create(1, 'Second')
assert(#rows == 1, 'cannot create while in game')

join(2)
fire('mrvx:selectCharacter', 2, 1) settle()
assert(not GetCharacter(2), "cannot load another player's character")
create(2, 'Marie')
assert(GetCharacter(2).id == 2)

join(9) -- same license as player 1
fire('mrvx:selectCharacter', 9, 1) settle()
assert(not GetCharacter(9), 'a character cannot be loaded twice')
for i = 1, Settings.maxCharacters - 1 do
    create(9, 'Alt')
    fire('playerDropped', 9) settle()
    join(9)
end
local count = #rows
create(9, 'Alt')
assert(#rows == count, 'character limit')

-- Money
GetCharacter(1).cash = 1e9
assert(GetCharacter(1).cash == 500, 'GetCharacter returns a copy')
assert(AddMoney(1, 'cash', 100, 'test') and GetCharacter(1).cash == 600)
assert(RemoveMoney('1', 'bank', 5000) and GetCharacter(1).bank == 0)
for _, bad in ipairs { 0, -5, 1.5, 0 / 0, math.huge, 2 ^ 60, '10' } do
    assert(not AddMoney(1, 'cash', bad) and not RemoveMoney(1, 'cash', bad))
end
assert(not RemoveMoney(1, 'cash', 601) and not AddMoney(1, 'gold', 1) and not AddMoney(1, 'id', 1) and not AddMoney(77, 'cash', 1))
assert(not AddMoney(1, 'cash', (1 << 53) - 1), 'overflow')
assert(GetCharacter(1).cash == 600)

-- Appearance: refused unless the server opened the editor, checked, kept across sessions
local function saveSkin(src, values) fire('mrvx:saveAppearance', src, values) settle() end
saveSkin(1, {})
assert(not rows[1].appearance and buckets[1] == 1, 'a new character is alone, and not editing yet')
assert(not OpenSkin(1) and not OpenSkin(77), 'not spawned')

-- Position is ignored until the client has spawned
coords[1] = { x = 10, y = 20, z = 30 }
settle()
assert(rows[1].cash == 600 and rows[1].x == Settings.spawn.x)
fire('mrvx:spawned', 1) settle()
assert(rows[1].x == 10)
assert(last('mrvx:openSkin').src == 1 and last('mrvx:openSkin')[1] == true)
fire('mrvx:cancelSkin', 1)
for _, bad in ipairs { { hair = -1 }, { hair = 1.5 }, { hair = '3' }, { eyes = 32 }, { feature0 = 101 }, { prop0 = 0 / 0 } } do
    saveSkin(1, bad)
    assert(not rows[1].appearance, next(bad))
end
dbDown = true saveSkin(1, { hair = 4 }) dbDown = false
assert(not rows[1].appearance and buckets[1] == 1)
saveSkin(1, { hair = 4, feature0 = -20, hacked = 1 })
local skin = last('mrvx:appearanceSaved')[1]
assert(skin.hair == 4 and skin.feature0 == -20 and skin.prop0 == -1 and skin.hacked == nil and buckets[1] == 0)
saveSkin(1, { hair = 5 })
assert(last('mrvx:appearanceSaved')[1].hair == 4, 'one save per opening')
assert(OpenSkin(1) and last('mrvx:openSkin')[1] == false)
fire('mrvx:cancelSkin', 1) saveSkin(1, { hair = 6 })
assert(last('mrvx:appearanceSaved')[1].hair == 4, 'nothing after cancelling')

-- A failed save is retried, and blocks loading a stale balance
dbDown = true
AddMoney(1, 'cash', 50)
fire('playerDropped', 1) settle()
assert(rows[1].cash == 600 and not GetCharacter(1))
join(1)
dbDown = false
fire('playerDropped', 1) join(1)
fire('mrvx:selectCharacter', 1, 1) settle()
assert(GetCharacter(1).cash == 650, 'no money lost through the outage')
assert(last('mrvx:characterLoaded')[3].hair == 4 and buckets[1] == 0, 'appearance comes back')

-- One character the database refuses blocks nobody else, and is saved once accepted again
fire('mrvx:spawned', 2) settle()
refused = 2
assert(AddMoney(1, 'cash', 7) and AddMoney(2, 'cash', 9))
local cash = GetCharacter(2).cash
settle()
assert(rows[1].cash == GetCharacter(1).cash and rows[2].cash == cash - 9)
refused = nil settle()
assert(rows[2].cash == cash)
RemoveMoney(1, 'cash', 7) RemoveMoney(2, 'cash', 9)

-- A position the database would refuse is ignored
local x = rows[2].x
coords[2] = { x = 0 / 0, y = 1.0, z = 1.0 } settle()
assert(rows[2].x == x)
coords[2] = { x = math.huge, y = 1.0, z = 1.0 } settle()
assert(rows[2].x == x)
coords[2] = nil settle()

-- Floods: one console warning per minute, and a limit on dashboard requests that still answers
local warnings = 0
print = function(text) if text:find('invalid arguments', 1, true) then warnings = warnings + 1 end end
clock = clock + 60000
source = 1
for _ = 1, 50 do run(handlers['mrvx:dashboard'][1], 'bad') end
assert(warnings == 1)
print = function() end
sent = {}
clock = clock + 5000
for i = 1, 20 do source = 1 run(handlers['mrvx:dashboard'][1], i, 'nope', {}) end
assert(#sent == 20 and sent[15][3] == 'Accès refusé.' and sent[16][3]:find('Trop de requêtes'))

-- Commands
for _, name in ipairs { 'givemoney', 'takemoney', 'kick', 'goto', 'bring', 'setstaff' } do
    sent = {}
    commands[name].fn(1, { '2', 'cash', '5' })
    assert(#sent == 1 and sent[1][1].message:find('pas accès'), name)
end
local function console(...) local args = { ... } run(commands.setstaff.fn, 0, args) settle() end
console('1', 'nope') console('license:404', 'god') console('77')
assert(not Staff.isGod(1) and Staff.rankOf('license:50') == 'mod' and not Staff.rankOf('license:404'))
console('1', 'admin')
commands.givemoney.fn(0, { '1', 'cash', '50' })
assert(GetCharacter(1).cash == 700)
commands.givemoney.fn(0, {}) commands.givemoney.fn(0, { '1', 'cash', '-50' })
commands["goto"].fn(0, { '1' }) commands.bring.fn(1, {})
assert(GetCharacter(1).cash == 700)
assert(last('mrvx:notify')[1].type == 'error' and last('mrvx:notify').src == 1)
assert(not Staff.isGod(1))
commands.givemoney.fn(1, { '2', 'cash', '5' })
assert(last('mrvx:notify')[1].type == 'success')
commands.bring.fn(1, { '2' })
assert(coords[2].x == 10)

-- However many characters changed, one save is one query; nothing changed, no query
fire('mrvx:spawned', 1) fire('mrvx:spawned', 2) settle()
coords[1], coords[2] = { x = 500, y = 1, z = 1 }, { x = 600, y = 1, z = 1 }
AddMoney(1, 'cash', 1) AddMoney(2, 'cash', 1)
saves = 0
settle()
assert(saves == 1 and rows[1].x == 500 and rows[2].x == 600)
assert(rows[1].cash == GetCharacter(1).cash and rows[2].cash == GetCharacter(2).cash)
local queries = #sqlLog
settle()
assert(#sqlLog == queries, 'idle server')

-- Dashboard: permissions
local request = 0
local function dashboard(src, name, data)
    request = request + 1
    fire('mrvx:dashboard', src, request, name, data or {})
    settle()
    local answer = last('mrvx:dashboardResult')
    assert(answer.src == src and answer[1] == request)
    return answer[2] and answer[3], answer[3]
end
console('1', 'none')
for _, name in ipairs { 'players.list', 'characters.money', 'jobs.save', 'settings.save', 'staff.set', 'nope' } do
    local result, message = dashboard(1, name)
    assert(not result and message == 'Accès refusé.', name)
end
fire('mrvx:openDashboard', 1)
assert(not last('mrvx:openDashboard'))
local function open(rank)
    console('1', rank)
    fire('mrvx:openDashboard', 1)
    return table.concat(last('mrvx:openDashboard')[1], ' ')
end
assert(open('sup') == 'players')
assert(dashboard(1, 'players.list') and not dashboard(1, 'characters.money', { id = 2, account = 'cash', amount = 5 }))
assert(not dashboard(1, 'players.kick', { license = 'license:2' }))
assert(open('mod') == 'players kick')

-- Nobody can kick an equal or higher rank
dropped = nil
console('2', 'mod')
assert(not dashboard(1, 'players.kick', { license = 'license:2' }) and not dropped)
console('2', 'sup')
assert(dashboard(1, 'players.kick', { license = 'license:2' }) and dropped == 2)

-- Only god manages ranks and access, even when others may edit settings
assert(open('admin') == 'players kick characters jobs factions')
assert(not dashboard(1, 'staff.set', { license = 'license:2', rank = 'god' }))
console('1', 'god')
assert(dashboard(1, 'settings.save', { values = { ['access.settings'] = 'admin' } }))
assert(open('admin') == 'players kick characters jobs factions settings')
assert(not dashboard(1, 'settings.save', { values = { ['access.characters'] = 'sup' } }))
assert(#dashboard(1, 'settings.list') == 6)
assert(open('god') == 'players kick characters jobs factions settings staff' and #dashboard(1, 'settings.list') == 7)
assert(not dashboard(1, 'settings.save', { values = { ['access.jobs'] = 'boss' } }))
assert(not dashboard(1, 'staff.set', { license = 'license:1', rank = 'sup' }), 'not oneself')
assert(not dashboard(1, 'staff.set', { license = 'license:2', rank = 'boss' }))
assert(dashboard(1, 'staff.set', { license = 'license:2', rank = 'admin' }) and Staff.rankOf('license:2') == 'admin')
assert(dashboard(1, 'staff.set', { license = 'license:2', rank = '' }) and not Staff.rankOf('license:2'))

-- Dashboard: settings apply at once, all or nothing
assert(dashboard(1, 'settings.save', { values = { startCash = 750, spawn = { x = 1, y = 2, z = 3, heading = 4 } } }))
assert(Settings.startCash == 750 and GlobalState['mrvx:spawn'].x == 1 and GlobalState['mrvx:startCash'] == nil)
for _, bad in ipairs { { startCash = 1, minAge = -1 }, { startCash = 1.5 }, { startCash = '5' }, { nope = 1 }, { spawn = { x = 1 } } } do
    assert(not dashboard(1, 'settings.save', { values = bad }))
end
assert(Settings.startCash == 750)
Settings.startCash = 0
run(SettingsStore.load) settle()
assert(Settings.startCash == 750, 'reloaded after a restart')
assert(dashboard(1, 'settings.list')[2].settings[3].value == 750)

-- Dashboard: jobs
local function grades(...) return { ... } end
assert(not dashboard(1, 'jobs.save', { create = true, name = 'Police', label = 'x', grades = grades({ label = 'a', salary = 1 }) }))
assert(not dashboard(1, 'jobs.save', { create = true, name = 'police', label = 'Police', grades = {} }))
assert(not dashboard(1, 'jobs.save', { create = true, name = 'police', label = 'Police', grades = grades({ label = 'a', salary = -1 }) }))
local police = dashboard(1, 'jobs.save', { create = true, name = 'police', label = 'Police',
    grades = grades({ label = 'Cadet', salary = 100 }, { label = 'Officier', salary = 200 }, { label = 'Chef', salary = 0 }) })
assert(police.grades[1].id == 1 and police.grades[3].id == 3)
assert(not dashboard(1, 'jobs.save', { create = true, name = 'police', label = 'Double', grades = police.grades }))

assert(not SetJob(1, 'police', 9) and not SetJob(1, 'nope') and SetJob(1, 'police', 2))
assert(GetCharacter(1).job.gradeLabel == 'Officier' and GetCharacter(1).job.grade == 2)
local bank = GetCharacter(1).bank
Characters.paySalaries()
assert(GetCharacter(1).bank == bank + 200 and last('mrvx:moneyChanged').src == 1, 'only employees are paid')

-- Reordering keeps everyone's grade; removing a grade sends its members to the lowest one
fire('playerDropped', 2) settle()
assert(dashboard(1, 'characters.job', { id = 2, name = 'police', grade = 3 }) and rows[2].grade == 3)
local cadet, officer = police.grades[1], police.grades[2]
police = dashboard(1, 'jobs.save', { name = 'police', label = 'LSPD', grades = grades(officer, cadet, { label = 'Major', salary = 5 }) })
assert(police.grades[3].id == 4, 'ids are never reused')
assert(GetCharacter(1).job.gradeLabel == 'Officier' and GetCharacter(1).job.grade == 1 and GetCharacter(1).job.label == 'LSPD')
assert(rows[2].grade == 2)
assert(not dashboard(1, 'characters.job', { id = 2, name = 'police', grade = 3 }))

-- Factions: same rules, independent from the job, never paid
local ballas = dashboard(1, 'factions.save', { create = true, name = 'ballas', label = 'Ballas',
    grades = grades({ label = 'Recrue', salary = 999 }, { label = 'Boss' }) })
assert(ballas.grades[1].salary == nil and #dashboard(1, 'factions.list') == 1 and #dashboard(1, 'jobs.list') == 1)
assert(not SetFaction(1, 'police') and not SetJob(1, 'ballas') and SetFaction(1, 'ballas', 2))
assert(GetCharacter(1).faction.gradeLabel == 'Boss' and GetCharacter(1).job.name == 'police')
settle()
assert(rows[1].faction == 'ballas' and rows[1].factionGrade == 2 and rows[1].job == 'police')
bank = GetCharacter(1).bank
Characters.paySalaries()
assert(GetCharacter(1).bank == bank + 200, 'the job alone pays')
assert(dashboard(1, 'characters.faction', { id = 2, name = 'ballas', grade = 2 }) and rows[2].factionGrade == 2)
assert(not dashboard(1, 'characters.faction', { id = 2, name = 'police', grade = 1 }))
assert(dashboard(1, 'factions.save', { name = 'ballas', label = 'Ballas', grades = grades(ballas.grades[1]) }))
assert(GetCharacter(1).faction.grade == 1 and rows[2].factionGrade == 1 and rows[2].grade == 2)
assert(dashboard(1, 'characters.faction', { id = 1, name = '' }) and not GetCharacter(1).faction and GetCharacter(1).job)
assert(dashboard(1, 'factions.delete', { name = 'ballas' }) and rows[2].faction == '' and rows[2].job == 'police')

-- Dashboard: characters, offline and online
local cash = rows[2].cash
assert(dashboard(1, 'characters.money', { id = 2, account = 'cash', amount = 25 }) and rows[2].cash == cash + 25)
assert(not dashboard(1, 'characters.money', { id = 2, account = 'cash', amount = -1000000 }))
assert(not dashboard(1, 'characters.money', { id = 2, account = 'id', amount = 1 }))
assert(not dashboard(1, 'characters.money', { id = 2, account = 'cash', amount = 1.5 }))
cash = GetCharacter(1).cash
assert(dashboard(1, 'characters.money', { id = 1, account = 'cash', amount = -10 }) and GetCharacter(1).cash == cash - 10)
assert(dashboard(1, 'characters.identity', { id = 1, firstName = 'Paul', lastName = 'Martin', birthdate = '1991-01-01' }))
assert(GetCharacter(1).firstName == 'Paul' and rows[1].firstName == 'Paul')
assert(not dashboard(1, 'characters.identity', { id = 2, firstName = '<b>', lastName = 'Martin', birthdate = '1991-01-01' }))

-- Loading a character while an admin edits it must not lose the edit
join(2)
cash = rows[2].cash
clock = clock + 5000
source = 1
run(handlers['mrvx:dashboard'][1], 999, 'characters.money', { id = 2, account = 'cash', amount = 40 })
source = 2
run(handlers['mrvx:selectCharacter'][1], 2)
settle()
assert(GetCharacter(2).cash == cash + 40 and rows[2].cash == cash + 40)

local list = dashboard(1, 'players.characters', { license = 'license:2' })
assert(list[1].active and list[1].job == 'police')
assert(not dashboard(1, 'characters.delete', { id = 2 }), 'not while in game')
fire('playerDropped', 2) settle()
assert(dashboard(1, 'characters.delete', { id = 2 }) and not rows[2])
assert(not dashboard(1, 'players.kick', { license = 'license:2' }), 'no longer online')

assert(dashboard(1, 'jobs.delete', { name = 'police' }) and not GetCharacter(1).job)
dbDown = true
local _, message = dashboard(1, 'settings.save', { values = { startCash = 1 } })
assert(message:find('Erreur du serveur') and Settings.startCash == 750)
dbDown = false

-- Selection: what the page shows, and players deleting their own characters
fire('playerDropped', 9) settle()
join(9)
local shown = last('mrvx:characters')[1]
assert(shown[1].id == 1 and shown[1].cash == GetCharacter(1).cash and shown[1].sex == 'm' and shown[1].appearance.hair == 4)
assert(not shown[2].appearance and not shown[2].license)
local mine = shown[2].id
local function delete(src, id) fire('mrvx:deleteCharacter', src, id) settle() end
delete(9, mine) assert(rows[mine], 'too recent')
assert(last('mrvx:selectionError')[1]:find('24 h'))
Settings.deleteAfter = 0
delete(9, 1) assert(rows[1], 'not while in game')
join(3) create(3, 'Autre')
local other = GetCharacter(3).id
fire('playerDropped', 3) settle()
delete(9, other) assert(rows[other], "not someone else's")
delete(9, mine) assert(not rows[mine] and #last('mrvx:characters')[1] == #shown - 1)
delete(1, mine) delete(77, other) assert(rows[other], 'only from the selection')

if arg[1] then -- lua tests/run.lua out.sql: dump the executed SQL, to replay on a real database
    local out = assert(io.open(arg[1], 'w'))
    for _, entry in ipairs(sqlLog) do
        if type(entry[1]) == 'string' then
            local i = 0
            out:write((entry[1]:gsub('%?', function()
                i = i + 1
                local v = entry[2][i]
                if type(v) == 'table' then return "'" .. table.concat(v, "', '") .. "'" end
                return type(v) == 'string' and "'" .. v:gsub("'", "''") .. "'" or tostring(v)
            end)), ';\n')
        end
    end
    out:close()
end
realPrint('ok')
