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
    ApplyAppearance()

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
    SendLoadingScreenMessage(json.encode({ eventName = 'mrvx:done' }))
    Wait(800) -- the page fades out
    ShutdownLoadingScreen()
    ShutdownLoadingScreenNui()
    TriggerServerEvent('mrvx:ready')
end)

RegisterNUICallback('loaded', function(_, cb)
    uiLoaded = true
    cb({})
end)

-- In game ---------------------------------------------------------------------

RegisterNetEvent('mrvx:characterLoaded', function(data, position, appearance)
    character = data
    SetSavedAppearance(appearance)
    SetInterface(nil)
    SendNUIMessage({ type = 'close' })
    CloseSelection()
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
function Notify(data)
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

RegisterNetEvent('mrvx:notify', Notify)

exports('Notify', Notify)

function GetCharacter() return character end
exports('GetCharacter', GetCharacter)
