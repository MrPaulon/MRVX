-- /test is reserved to admins: some tests give a weapon, a vehicle or money.
local core = exports.mrvx_core

local function allowed(src)
    local rank = core:GetStaffRank(src)
    return rank == 'admin' or rank == 'god'
end

local tests = {}

function tests.money(src)
    if not core:AddMoney(src, 'cash', 250, 'test') then return end
    Wait(3000)
    core:RemoveMoney(src, 'cash', 250, 'test')
end

function tests.skin(src)
    core:OpenSkin(src)
end

function tests.servernotify(src)
    core:Notify(src, { type = 'success', title = 'Serveur', message = 'Notification envoyée par le serveur.' })
end

RegisterCommand('test', function(src, args)
    if src == 0 then return print('[mrvx_test] /test only works in game') end
    if not allowed(src) then
        return core:Notify(src, { type = 'error', title = 'Test', message = 'Réservé aux grades admin et god.' })
    end
    TriggerClientEvent('mrvx_test:run', src, args[1])
end, false)

-- The tests that need the server, asked by client.lua
MRVX.onNet('mrvx_test:server', { cooldown = 500, args = { 'string' } }, function(src, name)
    if tests[name] and allowed(src) then tests[name](src) end
end)
