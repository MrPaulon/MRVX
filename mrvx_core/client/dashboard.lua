-- Opens the dashboard and carries its requests. The server checks every permission.
local requests, lastId = {}, 0

RegisterCommand('dashboard', function()
    TriggerServerEvent('mrvx:openDashboard')
end, false)
RegisterKeyMapping('dashboard', 'Ouvrir le dashboard MRVX', 'keyboard', 'F10')

RegisterNetEvent('mrvx:openDashboard', function(permissions)
    CloseDialog(nil)
    SetInterface('dashboard')
    SendNUIMessage({ type = 'dashboard', permissions = permissions })
end)

RegisterNUICallback('closeDashboard', function(_, cb)
    SetInterface(nil)
    cb({})
end)

RegisterNUICallback('request', function(data, cb)
    lastId = lastId + 1
    requests[lastId] = cb
    TriggerServerEvent('mrvx:dashboard', lastId, data.action, data.data)
end)

RegisterNetEvent('mrvx:dashboardResult', function(id, ok, result)
    local cb = requests[id]
    requests[id] = nil
    if cb then cb({ ok = ok, result = result }) end
end)
