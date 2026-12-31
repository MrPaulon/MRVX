-- Character selection: shows the highlighted character alive in a scene of the map.
-- Places come from the settings (scene.<name>), the rest from here. `camera`: metres in front of the character,
-- to its left (negative) or right, and above its chest.
local SCENES = {
    { name = 'bus', pose = 'seat', hour = 8, camera = { 3.2, 1.0, 0.25 } },
    { name = 'pier', pose = 'lean', hour = 19, camera = { 0.2, 2.4, 0.2 } },
    { name = 'home', pose = 'seat', phone = true, hour = 21, camera = { 2.2, 0.9, 0.3 } },
    { name = 'beach', pose = 'WORLD_HUMAN_PICNIC', hour = 17, camera = { 2.8, -1.2, 0.3 } },
}
local STANDING = 'WORLD_HUMAN_STAND_MOBILE' -- when there is no seat after all
local CHEST = 24818
local RIGHT_HAND = 28422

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

---@return vector3? what stands between two points
local function obstacle(from, to, ignored)
    local ray = StartShapeTestCapsule(from.x, from.y, from.z, to.x, to.y, to.z, 0.12, 1 + 16, ignored, 7) -- map and objects
    local _, hit, coords = GetShapeTestResult(ray)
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
        TaskStartScenarioInPlace(actor, STANDING, 0, true)
    elseif scene.phone and loadAnimation('cellphone@') then
        local model = loadModel('prop_npc_phone_02')
        phone = CreateObject(model, at.x, at.y, at.z, false, false, false)
        AttachEntityToEntity(phone, actor, GetPedBoneIndex(actor, RIGHT_HAND), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
            true, true, false, true, 1, true)
        SetModelAsNoLongerNeeded(model)
        TaskPlayAnim(actor, 'cellphone@', 'cellphone_text_read_base', 8.0, -8.0, -1, 49, 0.0, false, false, false) -- arms only
    end
end

-- Steps forward to the railing, up to 3 metres away.
function poses.lean(at)
    local facing = math.rad(at.heading)
    local x, y = -math.sin(facing), math.cos(facing)
    local waist = { x = at.x, y = at.y, z = at.z - 0.1 }
    local railing = obstacle(waist, { x = at.x + x * 3, y = at.y + y * 3, z = waist.z }, actor)
    if railing then
        SetEntityCoordsNoOffset(actor, railing.x - x * 0.45, railing.y - y * 0.45, at.z, false, false, false)
    end
    FreezeEntityPosition(actor, true)
    if loadAnimation('amb@prop_human_bum_shopping_cart@male@idle_a') then
        TaskPlayAnim(actor, 'amb@prop_human_bum_shopping_cart@male@idle_a', 'idle_c', 8.0, -8.0, -1, 1, 0.0, false, false, false)
    end
end

-- From where the character really ended up, so a scene moved in the settings needs no camera setting.
local function aimCamera(scene)
    local chest, facing = GetPedBoneCoords(actor, CHEST, 0.0, 0.0, 0.0), math.rad(GetEntityHeading(actor))
    local x, y = -math.sin(facing), math.cos(facing)
    local ahead, right, up = table.unpack(scene.camera)
    local from = { x = chest.x + x * ahead + y * right, y = chest.y + y * ahead - x * right, z = chest.z + up }
    local wall = obstacle(chest, from, actor)
    if wall then
        from = { x = wall.x + (chest.x - wall.x) * 0.1, y = wall.y + (chest.y - wall.y) * 0.1, z = wall.z }
    end

    local distance = math.sqrt((chest.x - from.x) ^ 2 + (chest.y - from.y) ^ 2)
    SetCamCoord(cam, from.x, from.y, from.z)
    PointCamAtCoord(cam, chest.x, chest.y, chest.z - 0.3) -- low: the page covers the bottom of the screen
    SetCamFov(cam, 38.0)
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
        TaskStartScenarioInPlace(actor, scene.pose, 0, true)
    end
    waitFor(function() return false end, 700) -- until settled, the camera follows the chest
    local from = aimCamera(scene)
    DoScreenFadeIn(400)
    return from
end

local function run()
    running = true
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
