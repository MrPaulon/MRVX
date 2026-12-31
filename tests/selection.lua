-- Runs the real client/selection.lua against stubbed FiveM natives: lua tests/selection.lua (from the repo root)
local calls, callbacks, handlers, served = {}, {}, {}, {}
local clock, seat, railing, created, deleted, running = 0, true, false, 0, 0, nil
local positions, applied = {}, nil

-- Every native not defined below records its last arguments.
setmetatable(_G, { __index = function(_, name)
    if not name:find('^%u') then return nil end
    return function(...) calls[name] = { ... } end
end })
RegisterNUICallback = function(name, fn) callbacks[name] = fn end
RegisterNetEvent = function(name, fn) handlers[name] = fn end
AddEventHandler = RegisterNetEvent
SendNUIMessage = function() end
TriggerServerEvent = function(name, data) served[#served + 1] = { name, data } end
Wait = function(ms) clock = clock + math.max(ms, 16) coroutine.yield() end
GetGameTimer = function() return clock end
joaat = function(name) return name end
PlayerPedId, PlayerId = function() return 1 end, function() return 0 end
IsScreenFadedOut = function() return true end
HasModelLoaded, HasAnimDictLoaded, HasCollisionLoadedAroundEntity = IsScreenFadedOut, IsScreenFadedOut, IsScreenFadedOut
GetInteriorAtCoords = function() return 0 end
GetGroundZFor_3dCoord = function(_, _, z) return true, z - 1.5 end
CreatePed = function(_, model) created = created + 1 calls.model = model return 100 + created end
CreateObject = function() created = created + 1 return 100 + created end
CreateCam = function() return 5 end
DeleteEntity = function() deleted = deleted + 1 end
DoesScenarioExistInArea = function() return seat end
IsPedUsingAnyScenario = function() return seat end
SetEntityCoordsNoOffset = function(entity, x, y, z) positions[entity] = { x = x, y = y, z = z } end
GetPedBoneCoords = function(ped) return positions[ped] end
GetEntityHeading = function() return 0.0 end
GetPedBoneIndex = function(_, bone) return bone end
StartShapeTestCapsule = function(...) calls.ray = { ... } return 1 end
GetShapeTestResult = function() return 2, railing and 1 or 0, railing or { x = 0.0, y = 0.0, z = 0.0 } end
ApplyAppearance = function(values, ped) applied = { values, ped } end
GlobalState = {}
for i, name in ipairs { 'bus', 'pier', 'home', 'beach' } do
    GlobalState['mrvx:scene.' .. name] = { x = i * 100.0, y = 0.0, z = 10.0, heading = 0.0 }
end

dofile('mrvx_core/lib/appearance.lua')
dofile('mrvx_core/client/selection.lua')

local function frames(count)
    for _ = 1, count do if coroutine.status(running) ~= 'dead' then assert(coroutine.resume(running)) end end
end
local function preview(index, sex) callbacks.preview({ index = index, sex = sex or 'm' }, function() end) frames(400) end

local people = {
    { id = 7, sex = 'f', appearance = { hair = 3 } }, { id = 8, sex = 'm' }, { id = 9, sex = 'm' }, { id = 10, sex = 'm' },
}
running = coroutine.create(function() handlers['mrvx:characters'](people, 6) end)
frames(1)
assert(created == 0, 'nothing before the page asks')

-- The seat of the map, on the ground, with the character's own look; the hidden player comes along
preview(1)
assert(calls.model == 'mp_f_freemode_01' and applied[1].hair == 3 and applied[2] == 101)
assert(calls.TaskUseNearestScenarioToCoordWarp[2] == 100.0 and not calls.TaskStartScenarioInPlace)
assert(positions[1].x == 100.0 and calls.SetEntityVisible[2] == false and positions[101].z == 10.5)
preview(1) assert(created == 1, 'same character: nothing to rebuild')

-- The camera faces the character, a little to the side
local cam, target = calls.SetCamCoord, calls.PointCamAtCoord
assert(cam[2] > 100.0 and cam[3] == 3.2 and target[2] == 100.0 and target[4] < 10.5)

-- Leaning against the railing found ahead, or on the spot
railing = { x = 200.0, y = 2.0, z = 10.0 }
preview(2)
assert(math.abs(positions[102].y - 1.55) < 1e-9 and calls.TaskPlayAnim[3] == 'idle_c' and deleted == 1)
railing = false

-- With a phone on the sofa; standing when there is no seat
preview(3) assert(calls.AttachEntityToEntity and calls.TaskPlayAnim[3] == 'cellphone_text_read_base')
seat = false
preview(5) assert(calls.TaskStartScenarioInPlace[2] == 'WORLD_HUMAN_STAND_MOBILE' and positions[1].x == 100.0)
assert(deleted == 4, 'the phone goes with its owner')

-- A new character follows the chosen sex, on the ground at the beach for the fourth
preview(5, 'f') assert(calls.model == 'mp_f_freemode_01' and applied[1].mother == 21)
preview(4) assert(calls.TaskStartScenarioInPlace[2] == 'WORLD_HUMAN_PICNIC')

callbacks.delete({ id = 8 }, function() end)
assert(served[#served][1] == 'mrvx:deleteCharacter' and served[#served][2] == 8)

-- Closing gives the player back, even while a scene is being built
callbacks.preview({ index = 1, sex = 'm' }, function() end) frames(2)
local closing = coroutine.create(CloseSelection)
for _ = 1, 50 do
    if coroutine.status(closing) ~= 'dead' then assert(coroutine.resume(closing)) end
    frames(1)
end
assert(coroutine.status(closing) == 'dead' and coroutine.status(running) == 'dead' and created == deleted)
assert(calls.SetEntityVisible[2] == true and calls.FreezeEntityPosition[2] == false and calls.DestroyCam)
assert(calls.SetPlayerInvincible[2] == false)

print('ok')
