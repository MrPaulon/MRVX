-- Runs the real client/hud.lua against stubbed FiveM natives: lua tests/hud.lua (from the repo root)
local clock, threads, sent, map, points = 0, {}, {}, nil, nil
local world = { health = 200, armour = 0, used = 0, vehicle = 0 }
local character

setmetatable(_G, { __index = function(_, name) if name:find('^%u') then return function() end end end })
CreateThread = function(fn) threads[#threads + 1] = coroutine.create(fn) end
Wait = coroutine.yield
json = { encode = function(v) -- stable order is all the script needs
    local function text(x)
        if type(x) ~= 'table' then return tostring(x) end
        local keys = {}
        for k in pairs(x) do keys[#keys + 1] = k end
        table.sort(keys)
        for i, k in ipairs(keys) do keys[i] = k .. '=' .. text(x[k]) end
        return '{' .. table.concat(keys, ',') .. '}'
    end
    return text(v)
end }
SendNUIMessage = function(message)
    if message.type == 'map' then map = message.map
    elseif message.type == 'mapPoints' then points = message.points
    else sent[#sent + 1] = message end
end
GetGameTimer = function() return clock end
GetCharacter = function() return character end
IsInterfaceOpen = function() return world.interface end
IsPauseMenuActive, IsScreenFadedOut = function() return false end, function() return false end
GetEntityHealth, GetEntityMaxHealth = function() return world.health end, function() return 200 end
GetPedArmour = function() return world.armour end
GetPlayerSprintStaminaRemaining = function() return world.used end
GetPlayerUnderwaterTimeRemaining = function() return 3.5 end
IsPedSwimmingUnderWater = function() return world.water end
IsPedArmed = function() return world.gun end
GetAmmoInClip, GetAmmoInPedWeapon = function() return true, 12 end, function() return 96 end
GetVehiclePedIsIn = function() return world.vehicle end
GetEntitySpeed, ShouldUseMetricMeasurements = function() return 10.0 end, function() return true end
IsControlJustPressed = function() return world.key end
GetEntityCoords = function() return { x = 100.04, y = 200.0 } end
GetEntityHeading, GetGameplayCamRot = function() return 90.0 end, function() return { z = -45.0 } end
-- Blips by sprite: a shop nearby, one too far, the player, one for the pause map only, a distant objective
local blips = {
    [1] = { { x = 150.0, short = true }, { x = 5000.0, short = true }, { x = 100.0, own = true } },
    [8] = { { x = 100.0, display = 3 }, { x = 5000.0 } },
}
local cursor = {}
local function nextBlip(sprite)
    cursor[sprite] = (cursor[sprite] or 0) + 1
    return blips[sprite] and blips[sprite][cursor[sprite]]
end
GetFirstBlipInfoId, GetNextBlipInfoId = function(sprite) cursor[sprite] = 0 return nextBlip(sprite) end, nextBlip
DoesBlipExist = function(blip) return blip ~= nil end
GetBlipCoords = function(blip) return { x = blip.x, y = 200.0 } end
IsBlipShortRange = function(blip) return blip.short end
GetBlipInfoIdDisplay = function(blip) return blip.display or 2 end
GetBlipAlpha, GetBlipHudColour, GetHudColour = function() return 255 end, function() return 1 end, function() return 1, 2, 3, 255 end
GetMainPlayerBlipId = function() return blips[1][3] end
GetPosAlongGpsTypeRoute = function(_, distance, slot)
    return world.gps == slot, { x = math.min(distance, 60.0), y = 0.0 } -- arrives after 60 m
end

dofile('mrvx_core/client/hud.lua')
local function look()
    clock = clock + 100
    for i = #threads, 1, -1 do assert(coroutine.resume(threads[i])) end
    return sent[#sent].player
end

assert(not look() and not map, 'nothing before a character is loaded')
character = { id = 1, cash = 500, bank = 5000 }

-- All is well: nothing on screen, and nothing sent again
local state = look()
assert(state and not state.health and not state.money and not state.ammo and not state.speed and not map)
local count = #sent look() assert(#sent == count)

-- Each element when it matters
world.health, world.armour, world.used, world.gun = 150, 40, 30, true
state = look()
assert(state.health == 50 and state.armour == 40 and state.stamina == 70)
assert(state.ammo.clip == 12 and state.ammo.reserve == 84)
world.health = 0 assert(look().health == 0)
world.water = true assert(look().oxygen == 35)
world.vehicle = 7 state = look() assert(state.speed == 36 and state.unit == 'km/h')
assert(map.x == 100 and map.view == -45 and map.facing == 90 and map.range == 184)
look()
assert(#points.blips == 2 and points.blips[1].x == 150 and not points.blips[1].far and points.blips[2].far, 'useful blips only')
assert(points.blips[1].color == 'rgb(1, 2, 3)' and #points.route == 0)
world.gps = 1 look() assert(#points.route == 10 and points.route[9] == 60, 'stops at the destination')
world = { health = 200, armour = 0, used = 0, vehicle = 0 }

-- A payment shows for five seconds
character.cash = 450
state = look()
assert(state.money.cash == 450 and state.money.change.amount == -50 and state.money.change.account == 'cash' and not map)
clock = clock + 5000 assert(not look().money)

-- The key recalls everything, for as long
world.key = true look() world.key = false
state = look() assert(state.health == 100 and state.money.bank == 5000 and not state.money.change and map.range == 120)
clock = clock + 5000 assert(not look().money and not map)

-- Hidden behind the dashboard; a payment made meanwhile shows afterwards
world.interface, character.bank = true, 5320 assert(not look() and not map)
world.interface = false assert(look().money.change.amount == 320)

print('ok')
