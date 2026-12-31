-- Runs the real client/skin.lua against stubbed FiveM natives: lua tests/skin.lua (from the repo root)
local calls, callbacks, handlers, sent, served = {}, {}, {}, {}, {}
local running, interface

-- Every native not defined below records its last arguments.
setmetatable(_G, { __index = function(_, name)
    if not name:find('^%u') then return nil end
    return function(...) calls[name] = { ... } end
end })
exports = function() end
RegisterNUICallback = function(name, fn) callbacks[name] = fn end
RegisterNetEvent = function(name, fn) handlers[name] = fn end
AddEventHandler = RegisterNetEvent
SendNUIMessage = function(message) sent[#sent + 1] = message end
TriggerServerEvent = function(name, data) served[#served + 1] = { name = name, data = data } end
SetInterface = function(name) interface = name end
GetCharacter = function() return { sex = 'f' } end
PlayerPedId = function() return 1 end
PlayerId = PlayerPedId
IsEntityDead = function() return false end
IsPedInAnyVehicle = IsEntityDead
GetEntityCoords = function() return { x = 0.0, y = 0.0, z = 0.0 } end
GetEntityHeading = function() return 0.0 end
GetFrameTime = function() return 1.0 end
CreateCam = function() return 5 end
Wait = coroutine.yield
GetNumberOfPedDrawableVariations = function(_, i) return i * 10 end
GetNumberOfPedTextureVariations = function(_, _, drawable) return drawable + 1 end
GetNumberOfPedPropDrawableVariations = function() return 0 end
GetNumberOfPedPropTextureVariations = function() return 3 end
GetPedHeadOverlayNum = function() return 24 end
GetNumHairColors, GetNumMakeupColors = function() return 64 end, function() return 80 end
GetPedHairRgbColor = function(i) return i, 0, 0 end
GetPedMakeupRgbColor = GetPedHairRgbColor

dofile('mrvx_core/lib/appearance.lua')
dofile('mrvx_core/client/skin.lua')

local function open(required)
    running = coroutine.create(handlers['mrvx:openSkin'])
    assert(coroutine.resume(running, required))
end
local function post(name, data)
    local answer
    callbacks[name](data or {}, function(result) answer = result end)
    return answer
end
local function frame() if coroutine.status(running) ~= 'dead' then assert(coroutine.resume(running)) end end

-- A new character: defaults, cannot be cancelled
SetSavedAppearance(nil)
open(true)
local page = sent[#sent].skin
assert(interface == 'skin' and page.required and page.sex == 'f' and page.values.prop0 == -1)
assert(page.limits.component11.max == 109 and page.limits.hair.max == 19 and page.limits.overlay3.max == 23)
assert(page.limits.prop0.min == -1 and page.limits.prop0.max == 0 and page.limits.prop0_texture.max == 0)
assert(page.limits.feature0.min == -100 and page.limits.eyes.max == 31)
assert(#page.palettes.hair == 64 and #page.palettes.makeup == 64)
post('skinCancel') assert(interface == 'skin')

-- Changes: only the part concerned, textures follow the garment, junk ignored
calls = {}
local answer = post('skinSet', { values = { component11 = 7, component11_texture = 0, unknown = 3 } })
assert(answer.limits.component11_texture.max == 7 and not calls.SetPedHeadBlendData)
assert(calls.SetPedComponentVariation[2] == 11 and calls.SetPedComponentVariation[3] == 7)
post('skinSet', { values = { feature4 = -50 } })
assert(calls.SetPedFaceFeature[2] == 4 and calls.SetPedFaceFeature[3] == -0.5)
post('skinSet', { values = { overlay1 = 3, overlay1_color = 9 } })
assert(calls.SetPedHeadOverlay[3] == 3 and calls.SetPedHeadOverlayColor[3] == 1 and calls.SetPedHeadOverlayColor[4] == 9)
post('skinSet', { values = { overlay1 = -1 } }) assert(calls.SetPedHeadOverlay[3] == 255)
post('skinSet', { values = { prop0 = 2 } }) assert(calls.SetPedPropIndex[3] == 2)
post('skinSet', { values = { prop0 = -1 } }) assert(calls.ClearPedProp[2] == 0)

-- The camera moves to the asked view, and stops with the editor
post('skinView', { view = 'feet' }) post('skinView', { view = 'typo' }) frame()
assert(math.abs(calls.SetCamCoord[3] - 1.1) < 1e-9 and math.abs(calls.SetCamCoord[4] + 0.8) < 1e-9)
post('skinSave')
assert(served[#served].name == 'mrvx:saveAppearance' and served[#served].data.component11 == 7)
handlers['mrvx:appearanceSaved'](served[#served].data) frame()
assert(interface == nil and calls.DestroyCam and calls.FreezeEntityPosition[2] == false and not sent[#sent].skin)

-- Cancelling puts the saved appearance back
open(false)
post('skinSet', { values = { hair = 9 } }) assert(calls.SetPedComponentVariation[3] == 9)
post('skinCancel') frame()
open(false)
assert(sent[#sent].skin.values.hair == 0 and sent[#sent].skin.values.component11 == 7)
assert(served[#served].name == 'mrvx:cancelSkin')

-- The page and lib/appearance.lua must know the same keys
local file = assert(io.open('mrvx_core/web/src/skin/tabs.ts'))
local tabs = file:read('a') file:close()
local shown = {}
for key in tabs:gmatch("key: '([%w_]+)'") do
    shown[key] = true
    assert(Appearance.fields[key], key)
end
for key in tabs:gmatch("color%('([%w_]+)'") do assert(Appearance.fields[key], key) end
for key in pairs(Appearance.fields) do
    assert(shown[key] or key:find('_'), key .. ' cannot be edited')
end

print('ok')
