-- Applies the appearance of the character and runs its editor: camera, live preview, limits of each choice.
local VIEWS = { -- height from the middle of the body and distance, in metres
    head = { 0.66, 0.85 }, torso = { 0.25, 1.6 }, body = { 0.0, 3.0 }, legs = { -0.45, 1.6 }, feet = { -0.8, 1.1 },
}

local saved   -- as stored by the server, nil until the player has made one
local draft   -- being edited
local view, zoom = 'head', 1.0

local apply = {
    heritage = function(ped, v)
        SetPedHeadBlendData(ped, v.mother, v.father, 0, v.mother, v.father, 0, v.shapeMix / 100, v.skinMix / 100, 0.0, false)
    end,
    feature = function(ped, v, part) SetPedFaceFeature(ped, part.index, v[part.key] / 100) end,
    overlay = function(ped, v, part)
        local style, i = v[part.key], part.index
        SetPedHeadOverlay(ped, i, style < 0 and 255 or style, v[part.key .. '_opacity'] / 100)
        local color = v[part.key .. '_color']
        -- 1: hair colours (beard, eyebrows, chest), 2: make-up colours (blush, lipstick)
        local palette = (i == 1 or i == 2 or i == 10) and 1 or (i == 5 or i == 8) and 2 or 0
        SetPedHeadOverlayColor(ped, i, palette, color, color)
    end,
    hair = function(ped, v)
        SetPedComponentVariation(ped, 2, v.hair, 0, 0)
        SetPedHairColor(ped, v.hair_color, v.hair_highlight)
    end,
    eyes = function(ped, v) SetPedEyeColor(ped, v.eyes) end,
    component = function(ped, v, part)
        SetPedComponentVariation(ped, part.index, v[part.key], v[part.key .. '_texture'], 0)
    end,
    prop = function(ped, v, part)
        if v[part.key] < 0 then return ClearPedProp(ped, part.index) end
        SetPedPropIndex(ped, part.index, v[part.key], v[part.key .. '_texture'], true)
    end,
}

---@param values table<string, integer>? the saved appearance by default
---@param ped integer? the player by default
function ApplyAppearance(values, ped)
    ped = ped or PlayerPedId()
    values = values or saved or Appearance.clean({})
    for _, part in ipairs(Appearance.parts) do apply[part.kind](ped, values, part) end
end

function SetSavedAppearance(values)
    saved = values
end

---Highest style, or highest texture of the style worn. nil when the general limit applies.
local function highest(ped, key, part)
    local isTexture = key == part.key .. '_texture'
    local count
    if part.kind == 'component' then
        count = isTexture and GetNumberOfPedTextureVariations(ped, part.index, draft[part.key])
            or GetNumberOfPedDrawableVariations(ped, part.index)
    elseif part.kind == 'prop' then
        if isTexture and draft[part.key] < 0 then return 0 end
        count = isTexture and GetNumberOfPedPropTextureVariations(ped, part.index, draft[part.key])
            or GetNumberOfPedPropDrawableVariations(ped, part.index)
    elseif key == 'hair' then
        count = GetNumberOfPedDrawableVariations(ped, 2)
    elseif part.kind == 'overlay' and key == part.key then
        count = GetPedHeadOverlayNum(part.index)
    end
    return count and math.max(count - 1, 0)
end

local function limitsOf(keys)
    local ped, limits = PlayerPedId(), {}
    for key in pairs(keys) do
        local field = Appearance.fields[key]
        limits[key] = { min = field.min, max = highest(ped, key, field.part) or field.max }
    end
    return limits
end

local function palette(count, colorOf)
    local colors = {}
    for i = 1, math.min(count, 64) do
        local r, g, b = colorOf(i - 1)
        colors[i] = ('rgb(%d, %d, %d)'):format(r, g, b)
    end
    return colors
end

local function runCamera()
    local ped = PlayerPedId()
    local position, facing = GetEntityCoords(ped), math.rad(GetEntityHeading(ped))
    local forwardX, forwardY = -math.sin(facing), math.cos(facing)
    local height, distance = table.unpack(VIEWS[view])
    local cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamFov(cam, 40.0)
    RenderScriptCams(true, true, 400, true, true)
    SetPlayerInvincible(PlayerId(), true) -- frozen, and cannot see what happens around

    while draft do
        FreezeEntityPosition(ped, true)
        HideHudAndRadarThisFrame()
        local step = math.min(1.0, GetFrameTime() * 7)
        height = height + (VIEWS[view][1] - height) * step
        distance = distance + (VIEWS[view][2] * zoom - distance) * step
        local x, y, z = position.x + forwardX * distance, position.y + forwardY * distance, position.z + height
        SetCamCoord(cam, x, y, z)
        PointCamAtCoord(cam, position.x, position.y, z)
        DrawLightWithRange(x, y, z + 0.5, 255, 250, 240, 6.0, 1.5) -- readable at night
        Wait(0)
    end

    RenderScriptCams(false, true, 400, true, true)
    DestroyCam(cam, false)
    SetPlayerInvincible(PlayerId(), false)
    FreezeEntityPosition(ped, false)
end

local function closeEditor()
    draft = nil
    SendNUIMessage({ type = 'skin' })
    SetInterface(nil)
end

RegisterNetEvent('mrvx:openSkin', function(required)
    if draft then return end
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedInAnyVehicle(ped, true) then
        TriggerServerEvent('mrvx:cancelSkin')
        return Notify({ type = 'error', message = "Impossible de modifier l'apparence dans un véhicule ou à terre." })
    end

    CloseDialog(nil)
    SendNUIMessage({ type = 'close' })
    draft = Appearance.clean(saved or {})
    view, zoom = 'head', 1.0
    ApplyAppearance(draft)
    SetInterface('skin')
    SendNUIMessage({
        type = 'skin',
        skin = {
            required = required,
            sex = GetCharacter().sex,
            values = draft,
            limits = limitsOf(Appearance.fields),
            palettes = {
                hair = palette(GetNumHairColors(), GetPedHairRgbColor),
                makeup = palette(GetNumMakeupColors(), GetPedMakeupRgbColor),
            },
        },
    })
    runCamera()
end)

RegisterNUICallback('skinSet', function(data, cb)
    if not draft then return cb({}) end
    local changed, textures = {}, {}
    for key, value in pairs(data.values) do
        local field = Appearance.fields[key]
        if field and math.tointeger(value) then
            draft[key] = math.tointeger(value)
            changed[field.part] = true
            if Appearance.fields[key .. '_texture'] then textures[key .. '_texture'] = true end
        end
    end
    for part in pairs(changed) do apply[part.kind](PlayerPedId(), draft, part) end
    cb({ limits = limitsOf(textures) }) -- each garment has its own number of textures
end)

RegisterNUICallback('skinView', function(data, cb)
    if VIEWS[data.view] then view, zoom = data.view, 1.0 end
    cb({})
end)

RegisterNUICallback('skinMove', function(data, cb)
    if draft then
        local ped = PlayerPedId()
        SetEntityHeading(ped, GetEntityHeading(ped) + data.turn)
        zoom = math.max(0.6, math.min(1.6, zoom + data.zoom))
    end
    cb({})
end)

RegisterNUICallback('skinSave', function(_, cb)
    if draft then TriggerServerEvent('mrvx:saveAppearance', draft) end
    cb({})
end)

RegisterNUICallback('skinCancel', function(_, cb)
    cb({})
    if not draft or not saved then return end
    closeEditor()
    ApplyAppearance()
    TriggerServerEvent('mrvx:cancelSkin')
end)

RegisterNetEvent('mrvx:appearanceSaved', function(values)
    saved = values
    if draft then closeEditor() end
    ApplyAppearance()
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource == GetCurrentResourceName() and draft then
        RenderScriptCams(false, false, 0, true, true)
        SetPlayerInvincible(PlayerId(), false)
        FreezeEntityPosition(PlayerPedId(), false)
    end
end)

exports('ApplyAppearance', function() ApplyAppearance() end) -- after another script changed the model or clothes
