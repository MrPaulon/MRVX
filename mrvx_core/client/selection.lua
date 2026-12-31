-- Character selection: shows the highlighted character alive in a scene of the map.
-- Places come from the settings (scene.<name>), the rest from here. `camera`: metres in front of the character,
-- to its left (negative) or right, and above its head. The other side is used when something is in the way.
local SCENES = {
    { name = 'bus', pose = 'seat', hour = 8, camera = { 3.0, 1.0, -0.05 } },
    { name = 'pier', pose = 'lean', hour = 19, camera = { 0.0, 3.0, -0.1 } },
    { name = 'home', pose = 'seat', phone = true, hour = 21, camera = { 2.7, 0.9, 0.05 } },
    { name = 'beach', pose = 'WORLD_HUMAN_PICNIC', hour = 17, camera = { 2.7, -1.2, 0.1 } },
}
local STANDING = 'WORLD_HUMAN_STAND_MOBILE' -- when there is no seat after all
local HEAD, PELVIS, RIGHT_HAND = 31086, 11816, 28422
local FOV = 38.0
local HEAD_AT = 0.14 -- top of the head on the screen, 0 being the top edge: the page covers the bottom
local THROUGH_FENCES = 7 -- shape test: ignores glass and see-through surfaces, railings included
local HIT_FENCES = 4

local list = {}
local active, running = false, false
local wanted, shown -- { key, index, sex }
local actor, phone, cam

---@return boolean done false after the timeout
local function waitFor(ready, timeout)
    local limit = GetGameTimer() + timeout
    while active and not ready() do
        if GetGameTimer() > limit then return false end
        Wait(0)
    end
    return active
end

---@param radius number
---@param options integer THROUGH_FENCES or HIT_FENCES
---@return vector3? what stands between two points
local function obstacle(from, to, radius, options)
    local ray = StartShapeTestCapsule(from.x, from.y, from.z, to.x, to.y, to.z, radius, 1 + 16, actor, options) -- map and objects
    local status, hit, coords
    waitFor(function()
        status, hit, coords = GetShapeTestResult(ray)
        return status ~= 1 -- the game may need a few frames
    end, 200)
    return (hit == true or hit == 1) and coords or nil
end

local function removeActor()
    if phone then DeleteEntity(phone) end
    if actor then DeleteEntity(actor) end
    actor, phone = nil, nil
end

local function loadModel(name)
    local model = joaat(name)
    RequestModel(model)
    waitFor(function() return HasModelLoaded(model) end, 10000)
    return model
end

---@return boolean loaded
local function loadAnimation(dictionary)
    RequestAnimDict(dictionary)
    return waitFor(function() return HasAnimDictLoaded(dictionary) end, 3000)
end

local poses = {}

-- Benches, sofas and bus stops of the map carry their own seats: the game places the character itself.
function poses.seat(at, scene)
    waitFor(function() return DoesScenarioExistInArea(at.x, at.y, at.z, 3.0, true) end, 3000)
    TaskUseNearestScenarioToCoordWarp(actor, at.x, at.y, at.z, 3.0, -1)
    waitFor(function() return IsPedUsingAnyScenario(actor) end, 1500)
    if not IsPedUsingAnyScenario(actor) then
        SetEntityCoordsNoOffset(actor, at.x, at.y, at.z, false, false, false)
        TaskStartScenarioInPlace(actor, STANDING, 0, false)
    elseif scene.phone and loadAnimation('anim@cellphone@in_car@ps') then -- made for someone seated
        local model = loadModel('prop_npc_phone_02')
        phone = CreateObject(model, at.x, at.y, at.z, false, false, false)
        AttachEntityToEntity(phone, actor, GetPedBoneIndex(actor, RIGHT_HAND), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
            true, true, false, true, 1, true)
        SetModelAsNoLongerNeeded(model)
        TaskPlayAnim(actor, 'anim@cellphone@in_car@ps', 'cellphone_text_in', 8.0, -8.0, -1, 50, 0.0, false, false, false) -- arms only, held
    end
end

local function direction(heading)
    local angle = math.rad(heading)
    return -math.sin(angle), math.cos(angle)
end

---Distance to a railing in this direction: at the waist, nothing above, and wide enough to lean on.
local function railingAhead(at, heading)
    local x, y = direction(heading)
    ---@param side number metres to the right
    local function probe(side, height, reach)
        local from = { x = at.x + y * side, y = at.y - x * side, z = at.z + height }
        local hit = obstacle(from, { x = from.x + x * reach, y = from.y + y * reach, z = from.z }, 0.2, HIT_FENCES) -- thick: must not slip between two bars
        return hit and (hit.x - from.x) * x + (hit.y - from.y) * y
    end
    local distance = probe(0.0, 0.05, 4.0)
    if not distance or probe(0.0, 0.6, distance + 0.3) then return nil end
    for _, side in ipairs { -0.5, 0.5 } do -- a bin or a post is not a railing
        local beside = probe(side, 0.05, 4.0)
        if not beside or math.abs(beside - distance) > 0.25 then return nil end
    end
    return distance
end

-- Walks up to the closest railing, up to 4 metres away, and faces it: the shortest way is the straight one.
function poses.lean(at)
    local heading, distance
    for turn = -60, 60, 10 do
        local found = railingAhead(at, at.heading + turn)
        if found and (not distance or found < distance) then heading, distance = at.heading + turn, found end
    end
    if not distance or not loadAnimation('amb@prop_human_bum_shopping_cart@male@idle_a') then
        return TaskStartScenarioInPlace(actor, STANDING, 0, false) -- never leaning on nothing
    end
    local x, y = direction(heading)
    SetEntityHeading(actor, heading)
    SetEntityCoordsNoOffset(actor, at.x + x * (distance - 0.42), at.y + y * (distance - 0.42), at.z, false, false, false)
    FreezeEntityPosition(actor, true)
    TaskPlayAnim(actor, 'amb@prop_human_bum_shopping_cart@male@idle_a', 'idle_c', 8.0, -8.0, -1, 1, 0.0, false, false, false)
end

---Waits until the character has stopped moving: sitting down can take a few seconds.
local function waitUntilSettled()
    waitFor(function() return false end, 700) -- the pose needs a moment to start
    local last, since = GetPedBoneCoords(actor, HEAD, 0.0, 0.0, 0.0), GetGameTimer()
    waitFor(function()
        local head = GetPedBoneCoords(actor, HEAD, 0.0, 0.0, 0.0)
        if math.abs(head.x - last.x) + math.abs(head.y - last.y) + math.abs(head.z - last.z) > 0.06 then
            last, since = head, GetGameTimer()
        end
        return GetGameTimer() - since >= 500
    end, 5000)
end

-- From where the character really ended up, so a scene moved in the settings needs no camera setting.
local function aimCamera(scene)
    local head, pelvis = GetPedBoneCoords(actor, HEAD, 0.0, 0.0, 0.0), GetPedBoneCoords(actor, PELVIS, 0.0, 0.0, 0.0)
    local middle = { x = (head.x + pelvis.x) / 2, y = (head.y + pelvis.y) / 2, z = head.z - 0.1 }
    local x, y = direction(GetEntityHeading(actor))
    local ahead, right, up = table.unpack(scene.camera)

    local from, distance
    for _, side in ipairs { right, -right } do
        local place = { x = middle.x + x * ahead + y * side, y = middle.y + y * ahead - x * side, z = head.z + up }
        local wall = obstacle(middle, place, 0.12, THROUGH_FENCES)
        if wall then
            place = { x = wall.x + (middle.x - wall.x) * 0.1, y = wall.y + (middle.y - wall.y) * 0.1, z = wall.z }
        end
        local length = math.sqrt((middle.x - place.x) ^ 2 + (middle.y - place.y) ^ 2)
        if not from or length > distance + 0.1 then from, distance = place, length end
        if not wall then break end
    end

    local visible = 2 * distance * math.tan(math.rad(FOV / 2)) -- height of what the screen shows, in metres
    SetCamCoord(cam, from.x, from.y, from.z)
    PointCamAtCoord(cam, middle.x, middle.y, head.z + 0.2 - (0.5 - HEAD_AT) * visible)
    SetCamFov(cam, FOV)
    SetCamUseShallowDofMode(cam, true) -- blurs the background
    SetCamNearDof(cam, 0.3)
    SetCamFarDof(cam, distance + 3.0)
    SetCamDofStrength(cam, 0.8)
    return from
end

---@return table camera position
local function build(target)
    DoScreenFadeOut(200)
    waitFor(IsScreenFadedOut, 1000)
    removeActor()

    local scene = SCENES[(target.index - 1) % #SCENES + 1]
    local place = GlobalState['mrvx:scene.' .. scene.name]
    local at = { x = place.x, y = place.y, z = place.z, heading = place.heading }
    NetworkOverrideClockTime(scene.hour, 0, 0)

    -- The game only loads the map around the player: they come along, hidden.
    local player = PlayerPedId()
    SetEntityVisible(player, false, false)
    SetEntityCollision(player, false, false)
    FreezeEntityPosition(player, true)
    SetPlayerInvincible(PlayerId(), true)
    SetEntityCoordsNoOffset(player, at.x, at.y, at.z, false, false, false)
    RequestCollisionAtCoord(at.x, at.y, at.z)
    waitFor(function() return HasCollisionLoadedAroundEntity(player) end, 5000)
    local interior = GetInteriorAtCoords(at.x, at.y, at.z)
    if interior ~= 0 then waitFor(function() return IsInteriorReady(interior) end, 3000) end
    local found, ground = GetGroundZFor_3dCoord(at.x, at.y, at.z + 1.0, false)
    if found then at.z = ground + 1.0 end

    local character = list[target.index]
    local sex = character and character.sex or target.sex
    local model = loadModel(sex == 'f' and 'mp_f_freemode_01' or 'mp_m_freemode_01')
    actor = CreatePed(4, model, at.x, at.y, at.z - 1.0, at.heading, false, false)
    SetModelAsNoLongerNeeded(model)
    SetEntityCoordsNoOffset(actor, at.x, at.y, at.z, false, false, false)
    SetEntityInvincible(actor, true)
    SetBlockingOfNonTemporaryEvents(actor, true)
    SetPedDefaultComponentVariation(actor)
    ApplyAppearance(character and character.appearance or Appearance.clean({}), actor)

    if poses[scene.pose] then
        poses[scene.pose](at, scene)
    else
        TaskStartScenarioInPlace(actor, scene.pose, 0, false) -- already in place: no sitting down
    end
    waitUntilSettled()
    local from = aimCamera(scene)
    DoScreenFadeIn(400)
    return from
end

---A new order each time the selection opens. Until it closes, each slot keeps its scene.
local function shuffleScenes()
    math.randomseed(GetGameTimer())
    for i = #SCENES, 2, -1 do
        local j = math.random(i)
        SCENES[i], SCENES[j] = SCENES[j], SCENES[i]
    end
end

local function run()
    running = true
    shuffleScenes()
    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    ShakeCam(cam, 'HAND_SHAKE', 0.15)
    RenderScriptCams(true, false, 0, true, true)
    local from
    while active do
        if wanted and (not shown or wanted.key ~= shown.key) then
            shown = wanted
            from = build(shown)
        end
        HideHudAndRadarThisFrame()
        SetPedDensityMultiplierThisFrame(0.0)
        SetScenarioPedDensityMultiplierThisFrame(0.0, 0.0)
        SetVehicleDensityMultiplierThisFrame(0.0)
        SetUseHiDof()
        if from then DrawLightWithRange(from.x, from.y, from.z + 0.6, 255, 244, 230, 7.0, 1.2) end
        Wait(0)
    end

    DoScreenFadeOut(0)
    removeActor()
    RenderScriptCams(false, false, 0, true, true)
    DestroyCam(cam, false)
    NetworkClearClockTimeOverride()
    local player = PlayerPedId()
    SetEntityVisible(player, true, false)
    SetEntityCollision(player, true, true)
    FreezeEntityPosition(player, false)
    SetPlayerInvincible(PlayerId(), false)
    shown, wanted, running = nil, nil, false
end

---Waits until the scene is gone: it moves the player, who is about to spawn elsewhere.
function CloseSelection()
    active = false
    while running do Wait(0) end
end

RegisterNetEvent('mrvx:characters', function(characters, max, message)
    CloseDialog(nil)
    list = characters
    SetInterface('selection')
    SendNUIMessage({ type = 'characters', list = characters, max = max, message = message })
    if active then return end
    active = true
    run()
end)

RegisterNetEvent('mrvx:selectionError', function(message)
    SendNUIMessage({ type = 'error', message = message })
end)

-- The page says which slot is highlighted; past the last character, it is a new one.
RegisterNUICallback('preview', function(data, cb)
    cb({})
    local character = list[data.index]
    wanted = {
        key = ('%d:%s'):format(data.index, character and character.id or data.sex),
        index = data.index,
        sex = data.sex,
    }
end)

RegisterNUICallback('select', function(data, cb)
    TriggerServerEvent('mrvx:selectCharacter', data.id)
    cb({})
end)

RegisterNUICallback('create', function(data, cb)
    TriggerServerEvent('mrvx:createCharacter', data.firstName, data.lastName, data.birthdate, data.sex)
    cb({})
end)

RegisterNUICallback('delete', function(data, cb)
    TriggerServerEvent('mrvx:deleteCharacter', data.id)
    cb({})
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() or not running then return end
    removeActor()
    RenderScriptCams(false, false, 0, true, true)
    NetworkClearClockTimeOverride()
end)
