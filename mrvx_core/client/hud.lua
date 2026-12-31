-- Player HUD. Each element shows only while it matters; a key each player can change recalls everything.
local SHOWN_FOR = 5000 -- ms, after a recall or a payment
local HIDDEN = { 1, 2, 3, 4, 6, 7, 8, 9, 13 } -- the game's own stars, weapon, cash, vehicle, area and street names
local GUNS = 4
local LAST_SPRITE = 950
local NOT_ON_MINIMAP = { [0] = true, [3] = true, [4] = true } -- blip displays: hidden, or on the pause map only
local ROUTE_LENGTH = 600 -- metres

local recalled, paid = 0, 0 -- shown until
local known                 -- { id, cash, bank } at the last look
local change                -- { account, amount }, the last payment
local mapShown = false

local function percent(value)
    return math.floor(math.max(0, math.min(100, value)) + 0.5)
end

---Avoids sending again for a movement nobody would see.
local function tenth(value)
    return math.floor(value * 10 + 0.5) / 10
end

local function readMoney(character, now)
    if not known or known.id ~= character.id then known = { id = character.id, cash = character.cash, bank = character.bank } end
    for _, account in ipairs { 'cash', 'bank' } do
        if character[account] ~= known[account] then
            change, paid = { account = account, amount = character[account] - known[account] }, now + SHOWN_FOR
            known[account] = character[account]
        end
    end
    if now < math.max(recalled, paid) then
        return { cash = character.cash, bank = character.bank, change = now < paid and change or nil }
    end
end

---@return table? nil when nothing must show
local function read()
    local character = GetCharacter()
    if not character or IsInterfaceOpen() or IsPauseMenuActive() or IsScreenFadedOut() then return nil end
    local ped, player, now = PlayerPedId(), PlayerId(), GetGameTimer()
    local all = now < recalled
    local state = { money = readMoney(character, now) }

    -- 100 is dead for a player
    local health = percent((GetEntityHealth(ped) - 100) * 100 / math.max(1, GetEntityMaxHealth(ped) - 100))
    local armour = percent(GetPedArmour(ped))
    local stamina = percent(100 - GetPlayerSprintStaminaRemaining(player)) -- despite its name, what was used
    if all or health < 100 or armour > 0 then state.health = health end
    if armour > 0 then state.armour = armour end
    if stamina < 100 then state.stamina = stamina end
    if IsPedSwimmingUnderWater(ped) then state.oxygen = percent(GetPlayerUnderwaterTimeRemaining(player) * 10) end

    if IsPedArmed(ped, GUNS) then
        local weapon = GetSelectedPedWeapon(ped)
        local _, clip = GetAmmoInClip(ped, weapon)
        state.ammo = { clip = clip, reserve = math.max(0, GetAmmoInPedWeapon(ped, weapon) - clip) }
    end

    local vehicle = GetVehiclePedIsIn(ped, false)
    if vehicle ~= 0 then
        local metric = ShouldUseMetricMeasurements()
        state.speed = math.floor(GetEntitySpeed(vehicle) * (metric and 3.6 or 2.236936) + 0.5)
        state.unit = metric and 'km/h' or 'mph'
    end
    mapShown = all or vehicle ~= 0
    return state
end

local function readMap()
    local ped, vehicle = PlayerPedId(), GetVehiclePedIsIn(PlayerPedId(), false)
    local coords = GetEntityCoords(ped)
    return {
        x = tenth(coords.x), y = tenth(coords.y),
        view = tenth(GetGameplayCamRot(2).z), facing = tenth(GetEntityHeading(ped)),
        -- Wider with speed, up to about 150 km/h
        range = vehicle == 0 and 120 or math.floor(math.min(290, 150 + GetEntitySpeed(vehicle) * 3.4)),
    }
end

---The GPS route ahead of the player, as x, y, x, y...
local function readRoute()
    local route = {}
    for slot = 0, 1 do -- the player's waypoint, then a blip with a route
        local last
        for distance = 0, ROUTE_LENGTH, 15 do
            local found, at = GetPosAlongGpsTypeRoute(true, distance + 0.0, slot)
            if not found or (last and at.x == last.x and at.y == last.y) then break end
            route[#route + 1], route[#route + 2] = tenth(at.x), tenth(at.y)
            last = at
        end
        if #route > 2 then break end
    end
    return route
end

local function readBlips()
    local blips, me, own = {}, GetEntityCoords(PlayerPedId()), GetMainPlayerBlipId()
    for sprite = 1, LAST_SPRITE do
        local blip = GetFirstBlipInfoId(sprite)
        while DoesBlipExist(blip) do
            local at, far, display = GetBlipCoords(blip), not IsBlipShortRange(blip), GetBlipInfoIdDisplay(blip)
            local near = (at.x - me.x) ^ 2 + (at.y - me.y) ^ 2 < 600 ^ 2
            if blip ~= own and (far or near) and GetBlipAlpha(blip) > 0 and not NOT_ON_MINIMAP[display] then
                local r, g, b = GetHudColour(GetBlipHudColour(blip))
                blips[#blips + 1] = { x = tenth(at.x), y = tenth(at.y), far = far, color = ('rgb(%d, %d, %d)'):format(r, g, b) }
            end
            blip = GetNextBlipInfoId(sprite)
        end
    end
    return blips
end

-- Changed in the game's settings: Key Bindings > FiveM. Not a letter: their place depends on the keyboard's layout.
RegisterCommand('hud', function() recalled = GetGameTimer() + SHOWN_FOR end, false)
RegisterKeyMapping('hud', 'Afficher le HUD MRVX', 'keyboard', 'F9')
RegisterKeyMapping('~!hud', 'Afficher le HUD MRVX (manette)', 'PAD_DIGITALBUTTON', 'LDOWN_INDEX')

---Sends a message only when it says something new.
local function sender(type, field)
    local last
    return function(value)
        local encoded = json.encode(value or false, { sort_keys = true })
        if encoded == last then return end
        last = encoded
        SendNUIMessage({ type = type, [field] = value })
    end
end

CreateThread(function()
    local sendPlayer, sendMap = sender('player', 'player'), sender('map', 'map')
    while true do
        local state = read()
        mapShown = state ~= nil and mapShown
        DisplayRadar(false) -- the page draws its own
        sendPlayer(state)
        sendMap(mapShown and readMap() or nil)
        Wait(100)
    end
end)

CreateThread(function()
    local sendPoints = sender('mapPoints', 'points')
    while true do
        if mapShown then sendPoints({ blips = readBlips(), route = readRoute() }) end
        Wait(500)
    end
end)

CreateThread(function()
    while true do
        for _, component in ipairs(HIDDEN) do HideHudComponentThisFrame(component) end
        Wait(0)
    end
end)
