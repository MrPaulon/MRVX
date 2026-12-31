-- Runs the real client/prompts.lua against stubbed FiveM natives: lua tests/prompts.lua (from the repo root)
local clock, pressed, down, messages, drawn, api, handlers = 0, {}, false, {}, {}, {}, {}
local screen, walls, entities, caller = {}, {}, {}, 'shop'
local focused = false

local vector = {}
vector.__index = vector
vector.__sub = function(a, b) return vector3(a.x - b.x, a.y - b.y, a.z - b.z) end
vector.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, vector) end

local loop
CreateThread = function(fn)
    if not loop then loop = coroutine.create(fn) else fn() end
end
Wait = coroutine.yield
exports = function(name, fn) api[name] = fn end
AddEventHandler = function(name, fn) handlers[name] = fn end
GlobalState = { ['mrvx:promptDistance'] = 8 }
json = { encode = function(v) return v end }
PlayerPedId = function() return 1 end
GetGameTimer = function() return clock end
GetFrameTime = function() return 0.05 end
GetInvokingResource = function() return caller end
local character
GetCharacter = function() return character end
GetCurrentResourceName = function() return 'mrvx_core' end
IsNuiFocused = function() return focused end
IsPauseMenuActive = function() return false end
IsEntityDead, IsPedInAnyVehicle = IsPauseMenuActive, IsPauseMenuActive
GetEntityCoords = function() return vector3(0, 0, 0) end
GetGameplayCamCoord = GetEntityCoords
DoesEntityExist = function(entity) return entities[entity] ~= nil end
GetOffsetFromEntityInWorldCoords = function(entity) return entities[entity] end
GetActiveScreenResolution = function() return 1920, 1080 end
-- Points are named by their y: where they are on screen, and whether a wall hides them.
GetScreenCoordFromWorldCoord = function(_, y) return true, screen[y] or 0.5, 0.5 end
StartExpensiveSynchronousShapeTestLosProbe = function(_, _, _, _, y) return y end
GetShapeTestResult = function(y) return 2, walls[y] and 1 or 0, vector3(0, 0, 0), nil, 0 end
CreateDui = function() return 1 end
IsDuiAvailable = function() return true end
GetDuiHandle, CreateRuntimeTxd, CreateRuntimeTextureFromDuiHandle = CreateDui, CreateDui, CreateDui
CreateRuntimeTextureFromImage, DestroyDui, ClearDrawOrigin, DisableControlAction = CreateDui, CreateDui, CreateDui, CreateDui
SendDuiMessage = function(_, message) messages[#messages + 1] = message end
local origin
SetDrawOrigin = function(_, y) origin = y end
DrawSprite = function(_, texture) drawn[#drawn + 1] = texture .. origin end
IsUsingKeyboard = function() return true end
GetControlInstructionalButton = function() return 't_E' end
IsControlJustPressed = function() return pressed.use end
IsControlPressed = function() return down end
IsDisabledControlJustPressed = function(_, control) return pressed[control] end

RegisterNUICallback = function() end

dofile('mrvx_core/client/ui.lua')
dofile('mrvx_core/client/prompts.lua')

---Plays some frames of 50 ms. Keys count as just pressed on the first one only.
local function play(frames, keys)
    pressed = keys or {}
    for _ = 1, frames do
        drawn = {}
        assert(coroutine.resume(loop))
        clock = clock + 50
        pressed = {}
    end
end
local function shows(name)
    return (' ' .. table.concat(drawn, ' ') .. ' '):find(' ' .. name .. ' ', 1, true) ~= nil
end
local function last() return messages[#messages] end

local used = {}
local function option(name, extra)
    local result = { label = name, onSelect = function() used[#used + 1] = name end }
    for k, v in pairs(extra or {}) do result[k] = v end
    return result
end

-- Nothing to do without points; a bad call is refused
play(2)
assert(#messages == 0 and #drawn == 0)
assert(not pcall(api.AddPrompt, { options = { option('x') } }))
assert(not pcall(api.AddPrompt, { coords = vector3(0, 1, 0), options = {} }))
assert(not pcall(api.AddPrompt, { coords = vector3(0, 1, 0), options = { { label = 'x' } } }))

-- In reach: prompt. In view: dot. Too far: nothing.
local police = false
local door = api.AddPrompt { coords = vector3(0, 1, 0), options = {
    option('open'), option('force', { hold = 200 }), option('seal', { canInteract = function() return police end }),
} }
api.AddPrompt { coords = vector3(0, 5, 0), options = { option('far') } }
api.AddPrompt { coords = vector3(0, 50, 0), options = { option('hidden') } }
play(6)
assert(shows('prompt1') and shows('dot5') and not shows('dot50') and not shows('prompt50'))
assert(#last().options == 2 and last().index == 0 and last().key == 'E' and not last().holding)

-- Press, scroll (stops at the end), hold
down = true play(1, { use = true }) down = false play(1)
assert(table.concat(used, ',') == 'open')
play(1, { [16] = true }) play(1, { [16] = true })
assert(last().index == 1)
down = true play(2, { use = true })
assert(last().holding and #used == 1)
down = false play(6)
assert(not last().holding and #used == 1, 'released too early')
down = true play(20, { use = true }) down = false play(1)
assert(table.concat(used, ',') == 'open,force', 'fires once however long the key stays down')

-- Options follow canInteract and keep the selected one; a failing check hides its option only
police = true play(6)
assert(#last().options == 3 and last().index == 1)
local broken = api.AddPrompt { coords = vector3(0, 1.5, 0), options = { option('b', { canInteract = function() error('x') end }) } }
play(6)
assert(shows('prompt1') and not shows('dot1.5'))
api.RemovePrompt(broken)

-- The point nearest the middle of the screen wins, walls hide, menus close everything
api.AddPrompt { coords = vector3(0, 2, 0), options = { option('shelf') } }
screen[1] = 0.6 play(12)
assert(shows('prompt2') and shows('dot1') and last().options[1].label == 'shelf')
walls[2] = true play(12)
assert(shows('prompt1') and not shows('dot2'))
focused = true play(1)
assert(#drawn == 0)
focused = false play(12)
assert(shows('prompt1'))

-- Options for members only
local locker = api.AddPrompt { coords = vector3(0, 4, 0), distance = 5, options = {
    option('cop', { job = 'police' }), option('gang', { faction = 'ballas' }),
} }
play(12)
assert(not shows('dot4'))
character = { job = { name = 'police' } } screen[4] = 0.5 screen[1] = 0.8 play(12)
assert(shows('prompt4') and #last().options == 1 and last().options[1].label == 'cop')
character.faction = { name = 'ballas' } play(12)
assert(#last().options == 2)
assert(not pcall(api.AddPrompt, { coords = vector3(0, 1, 0), options = { option('x', { job = { 'police' } }) } }))
api.RemovePrompt(locker) screen[1] = 0.6 play(12)

-- Removal, deleted entities, stopped resources
api.RemovePrompt(door) play(12)
assert(not shows('prompt1'))
entities[7] = vector3(0, 1.2, 0)
api.AddPrompt { entity = 7, options = { option('car') } }
play(12)
assert(shows('prompt1.2'))
entities[7] = nil play(12)
entities[7] = vector3(0, 1.2, 0) play(12)
assert(not shows('prompt1.2'), 'a recycled handle gets no prompt')
walls[2] = nil caller = 'other'
api.AddPrompt { coords = vector3(0, 3, 0), options = { option('kept') } }
handlers.onClientResourceStop('shop') play(12)
assert(table.concat(drawn, ' ') == 'dot3')

print('ok')
