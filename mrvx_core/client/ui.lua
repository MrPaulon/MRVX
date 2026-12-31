-- Interfaces any script can use: menu, form, confirmation, progress bar and key hint. The ones that ask
-- something wait for the player and return the answer.
local CANCEL = 73 -- X, A on a controller
local ALWAYS_BLOCKED = { 23, 24, 25, 75, 140, 141, 142, 257, 263 } -- attack, aim, enter and leave vehicles
local MOVEMENT = { 21, 22, 30, 31, 59, 71, 72 } -- sprint, jump, walk, drive

local interface          -- what holds the mouse and keyboard: 'selection', 'dashboard', 'dialog' or nil
local dialog, lastId = nil, 0 -- { id, resource, answer = promise, items = menu only }
local progress           -- { resource }
local hintOwner

---@param name string? nil to give the controls back to the game
function SetInterface(name)
    interface = name
    SetNuiFocus(name ~= nil, name ~= nil)
end

---@return boolean covers the game; menus, forms and confirmations do not
function IsInterfaceOpen()
    return interface ~= nil and interface ~= 'dialog'
end

function CloseDialog(result)
    if not dialog then return end
    local answer = dialog.answer
    dialog = nil
    SendNUIMessage({ type = 'dialog' })
    if interface == 'dialog' then SetInterface(nil) end
    answer:resolve(result) -- last: the script may open its next menu right away
end

---@return any answer nil when the player closed it, or when the character selection or the dashboard is open
local function ask(kind, data, items)
    if interface and interface ~= 'dialog' then return nil end
    CloseDialog(nil)
    lastId = lastId + 1
    local answer = promise.new()
    dialog = { id = lastId, resource = GetInvokingResource(), answer = answer, items = items }
    data.id, data.kind = lastId, kind
    SendNUIMessage({ type = 'dialog', dialog = data })
    SetInterface('dialog')
    return Citizen.Await(answer)
end

RegisterNUICallback('dialogResult', function(data, cb)
    cb({})
    if dialog and dialog.id == data.id then CloseDialog(data.result) end
end)

local function checkList(list, name, field)
    assert(type(list) == 'table' and #list > 0, name .. ' is required')
    for _, item in ipairs(list) do
        assert(type(item.label) == 'string', name .. ': label is required')
        assert(not field or type(item[field]) == 'string', ('%s: %s is required'):format(name, field))
    end
end

---@class MenuOption
---@field type 'button'|'carousel'|'checkbox'|'slider'|'separator'|nil 'button' by default
---@field label string
---@field description string? second line
---@field right string? short text on the right: a price, a quantity
---@field icon string? name on lucide.dev
---@field disabled boolean?
---@field options MenuOption[]? makes it a submenu
---@field value any button: what OpenMenu returns
---@field onSelect fun()? button: called instead of closing the menu
---@field name string? carousel, checkbox, slider: key in the values OpenMenu returns
---@field default any carousel, checkbox, slider: starting value
---@field onChange fun(value: any)? carousel, checkbox, slider: called at each change
---@field choices (string|{ value: string|number, label: string })[]? carousel
---@field min number? slider
---@field max number? slider
---@field step number? slider, 1 by default
---@field unit string? slider

local prepare = {
    button = function(option, item) item.stays = option.onSelect ~= nil end,
    separator = function() end,
    checkbox = function(option, item) item.default = option.default == true end,
    carousel = function(option, item)
        item.choices = {}
        for i, choice in ipairs(option.choices or {}) do
            item.choices[i] = type(choice) == 'string' and { value = choice, label = choice } or choice
        end
        checkList(item.choices, option.label .. ' choices', nil)
        item.default = option.default == nil and item.choices[1].value or option.default
    end,
    slider = function(option, item)
        assert(type(option.min) == 'number' and type(option.max) == 'number' and option.min < option.max,
            option.label .. ': min and max are required')
        item.min, item.max, item.step, item.unit = option.min, option.max, option.step or 1, option.unit
        item.default = option.default or option.min
    end,
}

---What the page needs, without the functions. `known` receives every option of every level by id.
local function prepareOptions(options, known)
    checkList(options, 'options')
    local items = {}
    for i, option in ipairs(options) do
        local kind = option.options and 'submenu' or option.type or 'button'
        local item = {
            id = #known + 1, type = kind, label = option.label, description = option.description, icon = option.icon,
            right = option.right and tostring(option.right), disabled = option.disabled, name = option.name,
        }
        known[item.id] = { option = option, position = i }
        if kind == 'submenu' then
            item.options = prepareOptions(option.options, known)
        else
            assert(prepare[kind], ('%s: unknown type "%s"'):format(option.label, tostring(kind)))(option, item)
        end
        items[i] = item
    end
    return items
end

---@param data { title: string, description: string?, icon: string?, options: MenuOption[] }
---@return any? value of the chosen button, or its position when it has none; nil when closed
---@return table<string, any>? values of the named carousels, checkboxes and sliders, also when the player closed the menu
exports('OpenMenu', function(data)
    local known = {}
    local options = prepareOptions(data.options, known)
    local result = ask('menu', {
        title = tostring(data.title), description = data.description, icon = data.icon, options = options,
    }, known)
    if not result then return nil end
    local chosen = known[result.item]
    if not chosen then return nil, result.values end
    if chosen.option.value == nil then return chosen.position, result.values end
    return chosen.option.value, result.values
end)

exports('CloseMenu', function()
    if dialog and dialog.items then CloseDialog(nil) end
end)

RegisterNUICallback('menuEvent', function(data, cb)
    cb({})
    local known = dialog and dialog.id == data.id and dialog.items and dialog.items[data.item]
    local handler = known and (known.option.onChange or known.option.onSelect)
    if handler then CreateThread(function() handler(data.value) end) end -- it may wait or fail
end)

---@class FormField
---@field name string key in the result
---@field label string
---@field type 'text'|'number'|'select'|'choice'|'checkbox'|nil 'text' by default; 'choice' shows every option, for short lists
---@field default any
---@field required boolean?
---@field placeholder string?
---@field min number? lowest number, or shortest text
---@field max number? highest number, or longest text
---@field options { value: string|number, label: string }[]? for 'select' and 'choice'

---@param data { title: string, description: string?, submit: string?, fields: FormField[] }
---@return table<string, any>? values by field name; an empty number or select is absent
exports('OpenForm', function(data)
    checkList(data.fields, 'fields', 'name')
    for _, field in ipairs(data.fields) do
        if field.type == 'select' or field.type == 'choice' then checkList(field.options, field.name .. ' options') end
    end
    return ask('form', { title = tostring(data.title), description = data.description, submit = data.submit, fields = data.fields })
end)

---@param data { title: string, message: string?, confirm: string?, cancel: string?, danger: boolean? }
---@return boolean
exports('Confirm', function(data)
    return ask('confirm', { title = tostring(data.title), message = data.message, confirm = data.confirm,
        cancel = data.cancel, danger = data.danger }) == true
end)

---Name of the key bound to a control: nil on a controller.
function ControlKey(control)
    if not IsUsingKeyboard(0) then return nil end
    return GetControlInstructionalButton(0, control, true):match('^t_(.+)') or '?' -- "t_E"
end

function IsProgressActive()
    return progress ~= nil
end

---@param data { label: string, duration: integer, canCancel: boolean?, canMove: boolean? } duration in ms
---@return boolean finished false when cancelled, dead, or when another one is already running
exports('Progress', function(data)
    assert(type(data.label) == 'string' and type(data.duration) == 'number', 'Progress: label and duration are required')
    if progress then return false end
    local current = { resource = GetInvokingResource() }
    progress = current
    SendNUIMessage({
        type = 'progress',
        progress = { label = data.label, duration = data.duration, canCancel = data.canCancel, cancelKey = ControlKey(CANCEL) },
    })

    local finished, finishAt = true, GetGameTimer() + data.duration
    while GetGameTimer() < finishAt do
        for _, control in ipairs(ALWAYS_BLOCKED) do DisableControlAction(0, control, true) end
        if not data.canMove then
            for _, control in ipairs(MOVEMENT) do DisableControlAction(0, control, true) end
        end
        if data.canCancel then DisableControlAction(0, CANCEL, true) end
        if progress ~= current or IsEntityDead(PlayerPedId())
            or (data.canCancel and IsDisabledControlJustPressed(0, CANCEL)) then
            finished = false
            break
        end
        Wait(0)
    end

    if progress == current then
        progress = nil
        SendNUIMessage({ type = 'progress' })
    end
    return finished
end)

local function hideHint()
    hintOwner = nil
    SendNUIMessage({ type = 'hint' })
end

---Stays until HideHint. Handling the key is up to the script.
---@param data { label: string, key: string? }
exports('ShowHint', function(data)
    hintOwner = GetInvokingResource()
    SendNUIMessage({ type = 'hint', hint = { label = tostring(data.label), key = data.key } })
end)

exports('HideHint', hideHint)

AddEventHandler('onClientResourceStop', function(resource)
    if dialog and dialog.resource == resource then CloseDialog(nil) end
    if hintOwner == resource then hideHint() end
    if progress and progress.resource == resource then
        progress = nil
        SendNUIMessage({ type = 'progress' })
    end
end)
