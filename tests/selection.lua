-- Runs the real client/selection.lua against stubbed FiveM natives: lua tests/selection.lua (from the repo root)
local calls, callbacks, handlers, served = {}, {}, {}, {}
local clock, seat, walls, created, deleted, running = 0, true, {}, 0, 0, nil
local positions, headings, applied, sitsAt = {}, {}, nil, 0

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
CreatePed = function(_, model, _, _, _, heading)
    created = created + 1
    calls.model, headings[100 + created] = model, heading
    return 100 + created
end
CreateObject = function() created = created + 1 return 100 + created end
CreateCam = function() return 5 end
DeleteEntity = function() deleted = deleted + 1 end
DoesScenarioExistInArea = function() return seat end
IsPedUsingAnyScenario = function() return seat end
SetEntityCoordsNoOffset = function(entity, x, y, z) positions[entity] = { x = x, y = y, z = z } end
-- Leaning 0.4 m forward: the head is ahead of the pelvis
GetPedBoneCoords = function(ped, bone)
    local at, angle = positions[ped], math.rad(headings[ped])
    local lean = bone == 31086 and 0.4 or 0.0
    local rise = math.max(0, sitsAt - clock) / 1000 -- still sitting down
    return { x = at.x - math.sin(angle) * lean, y = at.y + math.cos(angle) * lean, z = at.z + (lean > 0 and 0.6 or 0.0) + rise }
end
GetEntityHeading = function(ped) return headings[ped] end
SetEntityHeading = function(ped, heading) headings[ped] = heading end
-- Walls run along x: { y, left, right, top }. The first answer is always "not ready".
local ray, asked
StartShapeTestCapsule = function(...) ray, asked = { ... }, false return 1 end
GetShapeTestResult = function()
    if not asked then asked = true return 1, 0, nil end
    local x1, y1, z, x2, y2 = table.unpack(ray)
    local best
    for _, wall in ipairs(walls) do
        local part = (wall.y - y1) / (y2 - y1)
        local x = x1 + (x2 - x1) * part
        if part >= 0 and part <= 1 and x >= wall.left and x <= wall.right and z <= wall.top and (not best or part < best) then best = part end
    end
    return 2, best and 1 or 0, best and { x = x1 + (x2 - x1) * best, y = y1 + (y2 - y1) * best, z = z }
end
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
local pick = function(count) return count end -- keeps the order of SCENES
math.random = function(count) return pick(count) end
running = coroutine.create(function() handlers['mrvx:characters'](people, 6) end)
frames(1)
assert(created == 0, 'nothing before the page asks')

-- The seat of the map, on the ground, with the character's own look; the hidden player comes along
preview(1)
assert(calls.model == 'mp_f_freemode_01' and applied[1].hair == 3 and applied[2] == 101)
assert(calls.TaskUseNearestScenarioToCoordWarp[2] == 100.0 and not calls.TaskStartScenarioInPlace)
assert(positions[1].x == 100.0 and calls.SetEntityVisible[2] == false and positions[101].z == 10.5)
preview(1) assert(created == 1, 'same character: nothing to rebuild')

-- The camera faces the character, a little to the side, aimed between head and pelvis; the head is below the top edge
local cam, target = calls.SetCamCoord, calls.PointCamAtCoord
assert(cam[2] > 100.0 and math.abs(cam[3] - 3.2) < 1e-9 and target[2] == 100.0 and math.abs(target[3] - 0.2) < 1e-9)
local half = math.sqrt((cam[2] - target[2]) ^ 2 + (cam[3] - target[3]) ^ 2) * math.tan(math.rad(19))
assert(target[4] + half > 11.3 + 0.1, 'room above the head')

-- Leaning: turns towards the railing and walks up to it
GlobalState['mrvx:scene.pier'].heading = 30.0
local railing = { y = 2.0, left = 150.0, right = 250.0, top = 10.6 }
walls = { railing }
preview(2)
assert(math.abs(headings[102]) < 1e-9 and math.abs(positions[102].x - 200.0) < 1e-9 and math.abs(positions[102].y - 1.58) < 1e-9)
assert(calls.TaskPlayAnim[3] == 'idle_c' and deleted == 1 and calls.SetCamCoord[2] > 202.0)

-- Nothing to lean on: a wall, a bin, or nothing at all
local function pier()
    preview(1) calls.TaskPlayAnim, calls.TaskStartScenarioInPlace = nil, nil preview(2)
    return calls.TaskPlayAnim ~= nil
end
walls = { { y = 2.0, left = 150.0, right = 250.0, top = 13.0 } } assert(not pier())
walls = { { y = 1.0, left = 199.7, right = 200.3, top = 10.6 } } assert(not pier())
walls = {} assert(not pier() and calls.TaskStartScenarioInPlace[2] == 'WORLD_HUMAN_STAND_MOBILE')
walls = { railing } assert(pier())

-- Something in the way of the camera: it goes to the other side
walls = { { y = 2.0, left = 100.5, right = 101.5, top = 99.0 } }
preview(1)
assert(calls.SetCamCoord[2] < 100.0)
walls = {}

-- With a phone on the sofa; standing when there is no seat
preview(3) assert(calls.AttachEntityToEntity and calls.TaskPlayAnim[3] == 'cellphone_text_in')
seat = false
preview(5) assert(calls.TaskStartScenarioInPlace[2] == 'WORLD_HUMAN_STAND_MOBILE' and positions[1].x == 100.0)
assert(created == deleted + 1, 'the phone goes with its owner')

-- A new character follows the chosen sex, on the ground at the beach for the fourth
preview(5, 'f') assert(calls.model == 'mp_f_freemode_01' and applied[1].mother == 21)
local aimed = calls.PointCamAtCoord[4]
sitsAt = clock + 3000 -- the camera waits until the character is down
preview(4) assert(calls.TaskStartScenarioInPlace[2] == 'WORLD_HUMAN_PICNIC' and calls.TaskStartScenarioInPlace[4] == false)
assert(clock > sitsAt and math.abs(calls.PointCamAtCoord[4] - aimed) < 0.2)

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

-- The next time, the characters are in other scenes, each used once, and keep theirs until it closes
pick = function() return 1 end
running = coroutine.create(function() handlers['mrvx:characters'](people, 6) end)
frames(1)
local places, used = {}, {}
for i = 1, 4 do
    preview(i)
    places[i] = positions[1].x
    assert(not used[places[i]], 'each scene once before any comes back')
    used[places[i]] = true
end
assert(places[1] ~= 100.0)
preview(1) assert(positions[1].x == places[1])

print('ok')
