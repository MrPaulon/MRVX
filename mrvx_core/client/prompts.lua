-- 3D prompts pinned to places and entities. An off-screen page (web/src/Prompt.tsx) renders the open prompt and
-- the game paints it at the point itself, so it never lags behind the camera.
local TXD = 'mrvx_prompts'
local WIDTH, HEIGHT, ANCHOR = 620, 186, 43.4 -- page size and centre of the tile in pixels at 1080p, see prompt.css
local USE = 51 -- INPUT_CONTEXT: E, right on the d-pad
local NEXT, PREVIOUS = { 16, 173 }, { 17, 172 } -- mouse wheel, arrows, d-pad
local BLOCKED = { 14, 15, 16, 17, 27, 172, 173 } -- weapon wheel and phone, while the prompt can be scrolled
local MAX_NEAR = 30 -- the game allows 32 draw origins per frame
local FOCUS_RADIUS = 0.35 -- from the middle of the screen, in screen heights
local FADE = 0.12 -- seconds

local points, lastId = {}, 0
local near = {}  -- points in sight, refreshed 4 times a second: { point, options, reachable }
local dui, aspect
local shown      -- the point whose prompt is on screen
local selected   -- its option on the tile
local heldSince  -- since when the key has been down on it
local alpha = 0
local dirty = false -- the page must be told about a change

local function positionOf(point)
    if not point.entity then return point.coords end
    return GetOffsetFromEntityInWorldCoords(point.entity, point.offset.x, point.offset.y, point.offset.z)
end

---Entities can vanish between two scans.
local function isAlive(point)
    return points[point.id] and (not point.entity or DoesEntityExist(point.entity))
end

local function isMember(organization, name)
    return not name or (organization ~= nil and organization.name == name)
end

local function availableOptions(point)
    local list, character = {}, GetCharacter() or {}
    for _, option in ipairs(point.options) do
        local ok, allowed = true, isMember(character.job, option.job) and isMember(character.faction, option.faction)
        if allowed and option.canInteract then ok, allowed = pcall(option.canInteract) end
        if ok and allowed then list[#list + 1] = option end
    end
    return list
end

local function isHiddenByWall(point, position, ped)
    local camera = GetGameplayCamCoord()
    -- 1 world, 2 vehicles, 16 objects
    local probe = StartExpensiveSynchronousShapeTestLosProbe(camera.x, camera.y, camera.z,
        position.x, position.y, position.z, 1 | 2 | 16, ped, 4)
    local _, hit, hitAt, _, entity = GetShapeTestResult(probe)
    if hit ~= 1 and hit ~= true then return false end
    -- Points often sit just inside the thing they belong to.
    return entity ~= point.entity and #(hitAt - position) > 0.5
end

local function scan(ped)
    local width, height = GetActiveScreenResolution()
    aspect = width / height
    local origin, view = GetEntityCoords(ped), GlobalState['mrvx:promptDistance'] or 0
    local list = {}
    for id, point in pairs(points) do
        if not isAlive(point) then
            points[id] = nil -- the game may give this handle to another entity
        else
            local distance = #(origin - positionOf(point))
            if distance <= math.max(view, point.distance) then list[#list + 1] = { point = point, distance = distance } end
        end
    end
    table.sort(list, function(a, b) return a.distance < b.distance end)

    near = {}
    for i = 1, math.min(#list, MAX_NEAR) do
        local point = list[i].point
        local options = availableOptions(point)
        if #options > 0 and not isHiddenByWall(point, positionOf(point), ped) then
            near[#near + 1] = { point = point, options = options, reachable = list[i].distance <= point.distance }
        end
    end
    dirty = true -- also refreshes the key, and a page that was still loading
end

---@return table? item of `near` closest to the middle of the screen
local function findFocus()
    local best, bestScore = nil, FOCUS_RADIUS ^ 2
    for _, item in ipairs(near) do
        local point = item.point
        if item.reachable and isAlive(point) then
            local position = positionOf(point)
            local onScreen, x, y = GetScreenCoordFromWorldCoord(position.x, position.y, position.z)
            local score = ((x - 0.5) * aspect) ^ 2 + (y - 0.5) ^ 2
            if point == shown then score = score * 0.6 end -- no flicker between two close points
            if onScreen and score < bestScore then best, bestScore = item, score end
        end
    end
    return best
end

local function select(option)
    selected, heldSince, dirty = option, nil, true
end

local function close()
    shown, selected, heldSince, alpha = nil, nil, nil, 0
end

local function justPressed(controls)
    for _, control in ipairs(controls) do
        if IsDisabledControlJustPressed(0, control) then return true end
    end
    return false
end

local function handleInput(options)
    local index
    for i, option in ipairs(options) do
        if option == selected then index = i end
    end
    if not index then
        index = 1
        select(options[1])
    end

    if #options > 1 then
        for _, control in ipairs(BLOCKED) do DisableControlAction(0, control, true) end
        local step = justPressed(NEXT) and 1 or justPressed(PREVIOUS) and -1 or 0
        if step ~= 0 and options[index + step] then select(options[index + step]) end
    end

    if IsControlJustPressed(0, USE) then
        heldSince, dirty = GetGameTimer(), true
    elseif heldSince and not IsControlPressed(0, USE) then
        heldSince, dirty = nil, true
    end
    if heldSince and GetGameTimer() - heldSince >= (selected.hold or 0) then
        heldSince, dirty = nil, true
        local onSelect = selected.onSelect
        CreateThread(function() onSelect() end) -- it may wait or fail without stopping the prompts
    end
end

local function send(options)
    local list, index = {}, 0
    for i, option in ipairs(options) do
        if option == selected then index = i - 1 end
        list[i] = { label = option.label, description = option.description, icon = option.icon, hold = option.hold }
    end
    SendDuiMessage(dui, json.encode({
        options = list,
        index = index,
        key = ControlKey(USE), -- none on a controller
        holding = heldSince ~= nil,
    }))
    dirty = false
end

local function draw(point, texture, width, height, offset, opacity)
    local position = positionOf(point)
    SetDrawOrigin(position.x, position.y, position.z, false)
    DrawSprite(TXD, texture, offset / 1080 / aspect, 0.0, width / 1080 / aspect, height / 1080, 0.0, 255, 255, 255, opacity)
    ClearDrawOrigin()
end

local function frame()
    local item = findFocus()
    local focus = item and item.point
    local fade = 255 * GetFrameTime() / FADE

    if shown and shown ~= focus then
        heldSince = nil
        alpha = alpha - fade
        if alpha <= 0 or not isAlive(shown) then close() end
    end
    if focus and not shown then
        shown = focus
        select(item.options[1])
    end
    if shown and shown == focus then
        alpha = math.min(255, alpha + fade)
        handleInput(item.options)
        if dirty then send(item.options) end
    end

    for _, other in ipairs(near) do
        if other.point ~= shown and isAlive(other.point) then
            local size = other.reachable and 17 or 12
            draw(other.point, 'dot', size, size, 0, 220)
        end
    end
    if shown then draw(shown, 'prompt', WIDTH, HEIGHT, WIDTH / 2 - ANCHOR, math.floor(alpha)) end
end

local function createPage()
    -- shortcut: sized once, slightly blurred if the player raises the resolution until they reconnect
    local _, height = GetActiveScreenResolution()
    local scale = height / 1080
    dui = CreateDui(('https://cfx-nui-%s/web/dist/index.html#prompt'):format(GetCurrentResourceName()),
        math.floor(WIDTH * scale), math.floor(HEIGHT * scale))
    while not IsDuiAvailable(dui) do Wait(50) end
    local txd = CreateRuntimeTxd(TXD)
    CreateRuntimeTextureFromDuiHandle(txd, 'prompt', GetDuiHandle(dui))
    CreateRuntimeTextureFromImage(txd, 'dot', 'assets/dot.png')
end

CreateThread(function()
    local nextScan = 0
    while true do
        local ped = PlayerPedId()
        if not next(points) or IsNuiFocused() or IsProgressActive() or IsPauseMenuActive() or IsEntityDead(ped) or IsPedInAnyVehicle(ped, true) then
            near = {}
            nextScan = 0
        else
            if not dui then createPage() end
            if GetGameTimer() >= nextScan then
                scan(ped)
                nextScan = GetGameTimer() + 250
            end
        end
        if #near > 0 then
            frame()
            Wait(0)
        else
            close()
            Wait(250)
        end
    end
end)

---@class PromptOption
---@field label string
---@field description string? second line
---@field icon string? name on lucide.dev, 'hand' by default
---@field hold integer? how long to hold the key, in ms
---@field job string? only for members of this job
---@field faction string? only for members of this faction
---@field canInteract (fun(): boolean)? asked 4 times a second when the player is near: must answer at once
---@field onSelect fun()

---@param data { coords: vector3?, entity: integer?, offset: vector3?, distance: number?, options: PromptOption[] }
---@return integer id
exports('AddPrompt', function(data)
    assert(data.coords or data.entity, 'AddPrompt: coords or entity is required')
    assert(type(data.options) == 'table' and #data.options > 0, 'AddPrompt: at least one option is required')
    for _, option in ipairs(data.options) do
        assert(type(option.label) == 'string' and option.onSelect, 'AddPrompt: each option needs a label and onSelect')
        assert(type(option.job or '') == 'string' and type(option.faction or '') == 'string',
            'AddPrompt: job and faction are names')
    end
    lastId = lastId + 1
    points[lastId] = {
        id = lastId,
        resource = GetInvokingResource(),
        coords = data.coords and vector3(data.coords.x, data.coords.y, data.coords.z),
        entity = data.entity,
        offset = data.offset or vector3(0.0, 0.0, 0.0),
        distance = data.distance or 2.0,
        options = data.options,
    }
    return lastId
end)

exports('RemovePrompt', function(id) points[id] = nil end)

AddEventHandler('onClientResourceStop', function(resource)
    for id, point in pairs(points) do
        if point.resource == resource then points[id] = nil end
    end
    if resource == GetCurrentResourceName() and dui then DestroyDui(dui) end
end)
