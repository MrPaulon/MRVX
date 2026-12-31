-- Runs the real client/ui.lua against stubbed FiveM natives: lua tests/ui.lua (from the repo root)
local api, handlers, callbacks, sent = {}, {}, {}, {}
local clock, focus, caller, cancel, dead = 0, false, 'shop', false, false

exports = function(name, fn) api[name] = fn end
AddEventHandler = function(name, fn) handlers[name] = fn end
RegisterNUICallback = function(name, fn) callbacks[name] = fn end
SendNUIMessage = function(message) sent[#sent + 1] = message end
SetNuiFocus = function(on) focus = on end
GetInvokingResource = function() return caller end
GetGameTimer = function() return clock end
IsUsingKeyboard = function() return true end
GetControlInstructionalButton = function() return 't_X' end
DisableControlAction, PlayerPedId = function() end, function() return 1 end
IsEntityDead = function() return dead end
IsDisabledControlJustPressed = function() return cancel end
Wait = coroutine.yield
CreateThread = function(fn) fn() end
promise = { new = function()
    return { resolve = function(self, value)
        self.done, self.value = true, value
        if self.waiting then assert(coroutine.resume(self.waiting)) end
    end }
end }
Citizen = { Await = function(p)
    if not p.done then
        p.waiting = coroutine.running()
        coroutine.yield()
    end
    return p.value
end }

dofile('mrvx_core/client/ui.lua')

---Runs a script until it waits. The result gets `done` and `value` once it returns.
local function start(fn)
    local result = {}
    result.thread = coroutine.create(function() result.value = fn() result.done = true end)
    assert(coroutine.resume(result.thread))
    return result
end
local function last() return sent[#sent] end
local function answer(id, value) callbacks.dialogResult({ id = id, result = value }, function() end) end

-- Menu: value, position, closing, stale answers
local options = { { label = 'Water', value = 'water' }, { label = 'Bread' }, { label = 'No', value = false } }
local function menu() return api.OpenMenu({ title = 'Shop', options = options }) end
local run = start(menu)
assert(focus and last().dialog.kind == 'menu' and not run.done)
answer(last().dialog.id - 1, { item = 1 })
assert(not run.done, 'an old answer is ignored')
answer(last().dialog.id, { item = 1 })
assert(run.value == 'water' and not focus and last().type == 'dialog' and not last().dialog)
run = start(menu) answer(last().dialog.id, { item = 2 }) assert(run.value == 2)
run = start(menu) answer(last().dialog.id, { item = 3 }) assert(run.value == false)
run = start(menu) answer(last().dialog.id, nil) assert(run.done and run.value == nil)

-- A menu opened by the answer to another keeps the focus
run = start(function() menu() return menu() end)
answer(last().dialog.id, { item = 1 })
assert(focus and last().dialog and not run.done)
-- A new dialog closes the previous one
local confirm = start(function() return api.Confirm({ title = 'Sure?' }) end)
assert(run.done and run.value == nil and focus and last().dialog.kind == 'confirm')
answer(last().dialog.id, true) assert(confirm.value == true)
confirm = start(function() return api.Confirm({ title = 'Sure?' }) end)
answer(last().dialog.id, nil) assert(confirm.value == false)

-- Every kind of option, live changes, submenus
local events = {}
local function record(name) return function(value) events[#events + 1] = name .. '=' .. tostring(value) end end
local values
run = start(function()
    local value
    value, values = api.OpenMenu({ title = 'Tuning', options = {
        { label = 'Colour', type = 'carousel', name = 'colour', choices = { 'Red', { value = 7, label = 'Blue' } }, onChange = record('colour') },
        { label = 'Neon', type = 'checkbox', name = 'neon', onChange = record('neon') },
        { label = 'More', type = 'separator' },
        { label = 'Engine', options = {
            { label = 'Level', type = 'slider', name = 'level', min = 0, max = 4, default = 2 },
            { label = 'Test', onSelect = record('test') },
            { label = 'Buy' },
        } },
    } })
    return value
end)
local page = last().dialog
local colour, neon, engine = page.options[1], page.options[2], page.options[4]
assert(colour.default == 'Red' and colour.choices[2].value == 7 and neon.default == false and not colour.onChange)
assert(engine.type == 'submenu' and engine.options[1].default == 2 and engine.options[2].stays and not engine.options[3].stays)
local function event(id, item, value) callbacks.menuEvent({ id = id, item = item.id, value = value }, function() end) end
event(page.id, colour, 7) event(page.id, neon, true) event(page.id, engine.options[2]) event(page.id, engine.options[1], 3)
event(page.id - 1, neon, false)
assert(table.concat(events, ' ') == 'colour=7 neon=true test=nil' and not run.done)
answer(page.id, { item = engine.options[3].id, values = { colour = 7, level = 3 } })
assert(run.value == 3 and values.level == 3, 'position in its own submenu')
run = start(function() local value value, values = menu() return value end)
answer(last().dialog.id, { values = { neon = true } })
assert(run.done and run.value == nil and values.neon, 'values are returned when closed too')
run = start(menu) api.CloseMenu() assert(run.done and not focus)
for _, bad in ipairs {
    { label = 'x', type = 'typo' }, { label = 'x', type = 'carousel' }, { label = 'x', type = 'slider', min = 1 },
    { label = 'x', options = {} },
} do
    assert(not pcall(api.OpenMenu, { title = 'x', options = { bad } }))
end

-- The dashboard and the character selection are never disturbed
SetInterface('dashboard')
run = start(menu)
assert(run.done and run.value == nil and focus)
SetInterface(nil)

-- Form
local form = start(function()
    return api.OpenForm({ title = 'Transfer', fields = { { name = 'amount', label = 'Amount', type = 'number' } } })
end)
answer(last().dialog.id, { amount = 5 }) assert(form.value.amount == 5)
for _, fields in ipairs { {}, { { label = 'x' } }, { { name = 'x' } }, { { name = 'x', label = 'x', type = 'select' } },
    { { name = 'x', label = 'x', type = 'choice', options = {} } } } do
    assert(not pcall(api.OpenForm, { title = 'x', fields = fields }))
end
assert(not pcall(api.OpenMenu, { title = 'x', options = {} }))

-- Progress: finishes, one at a time, cancel, death
local function progress(extra)
    return start(function() return api.Progress({ label = 'Repair', duration = 1000, canCancel = extra }) end)
end
local function step(result) clock = clock + 400 assert(coroutine.resume(result.thread)) end
run = progress()
assert(IsProgressActive() and progress().value == false)
cancel = true step(run) step(run) step(run)
assert(run.value == true and not IsProgressActive() and not last().progress, 'cannot be cancelled unless allowed')
cancel = false run = progress(true) cancel = true step(run) assert(run.value == false and not IsProgressActive())
cancel = false run = progress() dead = true step(run) assert(run.value == false)
dead = false

-- A stopped resource leaves nothing on screen
run = start(menu)
api.ShowHint({ label = 'Garage', key = 'E' })
local bar = progress()
handlers.onClientResourceStop('other')
assert(focus and IsProgressActive())
handlers.onClientResourceStop('shop')
assert(run.done and not focus and not IsProgressActive())
step(bar) assert(bar.value == false)

print('ok')
