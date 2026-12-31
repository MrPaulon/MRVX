-- Runs the real mrvx_test against the real client/ui.lua and client/prompts.lua: lua tests/test_commands.lua (from the repo root)
local api, handlers, callbacks, commands, sent, toServer, called = {}, {}, {}, {}, {}, {}, {}
local clock, threads = 0, {}

-- Natives without a stub return 1 and are counted.
setmetatable(_G, { __index = function(_, name)
    if not name:find('^%u%l') then return nil end
    return function() called[name] = (called[name] or 0) + 1 return 1 end
end })

local vector = {}
vector.__index = vector
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, vector) end

exports = setmetatable({}, { __call = function(_, name, fn) api[name] = fn end })
exports.mrvx_core = setmetatable({}, { __index = function(_, name)
    return function(_, ...) return assert(api[name], name .. ' is not exported')(...) end
end })
AddEventHandler = function(name, fn) handlers[name] = handlers[name] or {} table.insert(handlers[name], fn) end
RegisterNetEvent = function(name, fn) handlers[name] = { fn } end
RegisterNUICallback = function(name, fn) callbacks[name] = fn end
RegisterCommand = function(name, fn) commands[name] = fn end
SendNUIMessage = function(message) sent[#sent + 1] = message end
TriggerServerEvent = function(_, name) toServer[name] = true end
TriggerEvent, print = function() end, function() end
joaat = function(name) return name end
json = { encode = function() return '{}' end }
GlobalState = {}
GetInvokingResource = function() return 'mrvx_test' end
GetCurrentResourceName = GetInvokingResource
GetGameTimer = function() return clock end
GetOffsetFromEntityInWorldCoords = function(_, x, y, z) return vector3(x, y, z) end
GetControlInstructionalButton = function() return 't_E' end
IsEntityDead, IsPedInAnyVehicle, IsDisabledControlJustPressed = function() return false end, function() return false end, function() return false end
HasPedGotWeapon = function() return false end
Wait = coroutine.yield
CreateThread = function(fn) threads[#threads + 1] = coroutine.create(fn) end
promise = { new = function() return { resolve = function(self, value) self.done, self.value = true, value end } end }
Citizen = { Await = function(p) while not p.done do Wait(0) end return p.value end }
GetCharacter = function() return { id = 1, sex = 'm', job = { name = 'police', label = 'Police' } } end
api.GetCharacter = GetCharacter
api.Notify = function(data) assert(type(data.message) == 'string') sent[#sent + 1] = { type = 'notify', data = data } end

dofile('mrvx_core/client/ui.lua')
dofile('mrvx_core/client/prompts.lua')
local addPrompt, live = api.AddPrompt, 0
api.AddPrompt = function(data) live = live + 1 return addPrompt(data) end
local removePrompt = api.RemovePrompt
api.RemovePrompt = function(id) live = live - 1 return removePrompt(id) end
threads = {} -- the prompt loop has its own tests
dofile('mrvx_test/client.lua')

local function last(type)
    for i = #sent, 1, -1 do if sent[i].type == type then return sent[i] end end
end
---Runs a test to its end, closing whatever it opens.
local function run(name, answer)
    sent = {}
    local thread = coroutine.create(handlers['mrvx_test:run'][1])
    assert(coroutine.resume(thread, name))
    for _ = 1, 100 do
        if coroutine.status(thread) == 'dead' then return end
        local dialog = last('dialog')
        if dialog and dialog.dialog then callbacks.dialogResult({ id = dialog.dialog.id, result = answer }, function() end) end
        clock = clock + 1000
        assert(coroutine.resume(thread))
    end
    error(name .. ' never ends')
end

-- The list holds every test, and choosing one runs it
run(nil)
local names = {}
for _, message in ipairs(sent) do
    for _, item in ipairs(message.dialog and message.dialog.options or {}) do
        if item.type == 'button' then names[#names + 1] = item.right end
    end
end
assert(#names > 10)
run(nil, { item = 2 })
assert(#sent > 3 and last('notify').data.title == 'Menu')

-- Every test runs to its end, and gives back what the player answered
for _, name in ipairs(names) do run(name) end
run('confirm', true) assert(last('notify').data.message == 'Réponse : true')
run('progress') assert(last('notify').data.message == 'Réponse : true')
assert(toServer.money and toServer.skin and toServer.servernotify)
run('typo') assert(last('notify').data.type == 'error')

-- Nothing is left behind
run('prompt') run('promptped') assert(live == 1)
run('prompt') assert(live == 3)
run('hud') run('vehicle') run('clear')
assert(live == 0 and called.RemoveWeaponFromPed and called.RemoveBlip and called.CreateVehicle == 2 and called.CreatePed == 2)
assert(called.DeleteEntity == called.CreateVehicle + called.CreatePed)

-- Server: admins only, whether by the command or by a forged event
local rank, money, started
api.GetStaffRank = function() return rank end
api.AddMoney = function(_, _, amount) money = (money or 0) + amount return true end
api.RemoveMoney = function(_, _, amount) money = money - amount return true end
api.Notify = function() end
MRVX = { onNet = function(name, _, fn) handlers[name] = { fn } end }
TriggerClientEvent = function(name, src) started = src end
dofile('mrvx_test/server.lua')
local function ask(name)
    local thread = coroutine.create(handlers['mrvx_test:server'][1])
    assert(coroutine.resume(thread, 1, name))
    if coroutine.status(thread) ~= 'dead' then assert(money == 250 and coroutine.resume(thread)) end
end
for _, refused in ipairs { false, 'sup', 'mod' } do
    rank = refused or nil
    commands.test(1, {}) ask('money')
    assert(not started and not money)
end
rank = 'admin'
commands.test(1, {}) assert(started == 1)
ask('money') assert(money == 0, 'the money is taken back')
ask('typo')

io.write('ok\n')
