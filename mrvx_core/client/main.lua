local character
local uiLoaded = false

local function spawn(position, sex)
    DoScreenFadeOut(0)
    local model = joaat(sex == 'f' and 'mp_f_freemode_01' or 'mp_m_freemode_01')
    RequestModel(model)
    while not HasModelLoaded(model) do Wait(0) end
    SetPlayerModel(PlayerId(), model)
    SetModelAsNoLongerNeeded(model)

    -- Freemode peds are invisible without components and a head blend.
    local ped = PlayerPedId()
    SetPedDefaultComponentVariation(ped)
    SetPedHeadBlendData(ped, 0, 0, 0, 0, 0, 0, 0.0, 0.0, 0.0, false)

    FreezeEntityPosition(ped, true)
    RequestCollisionAtCoord(position.x, position.y, position.z)
    SetEntityCoordsNoOffset(ped, position.x, position.y, position.z, false, false, false)
    NetworkResurrectLocalPlayer(position.x, position.y, position.z, position.heading, 0, false)
    ped = PlayerPedId()
    ClearPedTasksImmediately(ped)
    FreezeEntityPosition(ped, true)

    local timeout = GetGameTimer() + 10000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < timeout do Wait(0) end
    FreezeEntityPosition(ped, false)
    DoScreenFadeIn(500)
end

CreateThread(function()
    -- Messages sent before the page has loaded would be lost.
    while not (uiLoaded and NetworkIsSessionStarted()) do Wait(100) end
    DoScreenFadeOut(0)
    ShutdownLoadingScreen()
    ShutdownLoadingScreenNui()
    TriggerServerEvent('mrvx:ready')
end)

-- Character selection ---------------------------------------------------------

RegisterNetEvent('mrvx:characters', function(list, max, message)
    CloseDialog(nil)
    SetInterface('selection')
    SendNUIMessage({ type = 'characters', list = list, max = max, message = message })
end)

RegisterNetEvent('mrvx:selectionError', function(message)
    SendNUIMessage({ type = 'error', message = message })
end)

RegisterNUICallback('loaded', function(_, cb)
    uiLoaded = true
    cb({})
end)

RegisterNUICallback('select', function(data, cb)
    TriggerServerEvent('mrvx:selectCharacter', data.id)
    cb({})
end)

RegisterNUICallback('create', function(data, cb)
    TriggerServerEvent('mrvx:createCharacter', data.firstName, data.lastName, data.birthdate, data.sex)
    cb({})
end)

-- In game ---------------------------------------------------------------------

RegisterNetEvent('mrvx:characterLoaded', function(data, position)
    character = data
    SetInterface(nil)
    SendNUIMessage({ type = 'close' })
    spawn(position, data.sex)
    TriggerServerEvent('mrvx:spawned')

    while true do
        Wait(1000)
        local delay = GlobalState['mrvx:respawnDelay']
        if delay > 0 and IsEntityDead(PlayerPedId()) then
            Wait(delay * 1000)
            -- Another resource may have revived the player meanwhile.
            if IsEntityDead(PlayerPedId()) then spawn(GlobalState['mrvx:spawn'], character.sex) end
        end
    end
end)

RegisterNetEvent('mrvx:moneyChanged', function(account, balance)
    if character then character[account] = balance end
end)

RegisterNetEvent('mrvx:characterUpdated', function(data)
    character = data
end)

---@param data { type: 'success'|'error'|'warning'|'info'?, title: string?, message: string, duration: integer? } duration in ms
local function notify(data)
    SendNUIMessage({
        type = 'notify',
        notification = {
            type = tostring(data.type or 'info'),
            title = data.title and tostring(data.title),
            message = tostring(data.message),
            duration = tonumber(data.duration) or 5000,
        },
    })
end

RegisterNetEvent('mrvx:notify', notify)

exports('Notify', notify)

function GetCharacter() return character end
exports('GetCharacter', GetCharacter)
