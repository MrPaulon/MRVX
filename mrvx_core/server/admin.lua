-- Staff commands, usable from the server console too.

---@param type 'success'|'error'
local function reply(src, type, message)
    if src == 0 then return print('[mrvx] ' .. message) end
    Notify(src, { type = type, title = 'Administration', message = message })
end

function Audit(src, message)
    print(('[mrvx] %s (%d) %s'):format(src == 0 and 'console' or GetPlayerName(src), src, message))
end

---@param permission string see Staff.can
local function staffCommand(command, permission, run)
    RegisterCommand(command, function(src, args)
        if not Staff.can(src, permission) then return reply(src, 'error', "Tu n'as pas accès à cette commande.") end
        run(src, args)
    end, false)
end

local function moneyCommand(command, change, verb)
    staffCommand(command, 'characters', function(src, args)
        local target, account, amount = tonumber(args[1]), args[2], tonumber(args[3])
        if not change(target, account, amount, 'admin:' .. src) then
            return reply(src, 'error', ('Échec. Usage : /%s <id> <cash|bank> <montant>'):format(command))
        end
        Audit(src, ('%s %s %s, player %d'):format(verb, args[3], account, target))
        reply(src, 'success', ('Nouveau solde %s : %d'):format(account, GetCharacter(target)[account]))
    end)
end

moneyCommand('givemoney', AddMoney, 'gave')
moneyCommand('takemoney', RemoveMoney, 'took')

---@return boolean? success, string? message
function Kick(src, target, reason)
    if not Staff.outranks(src, GetPlayerIdentifierByType(target, 'license')) then
        return nil, 'Ce joueur a un grade égal ou supérieur au tien.'
    end
    reason = reason and reason:match('%S') and reason or 'Expulsé par un administrateur.'
    Audit(src, ('kicked player %d: %s'):format(target, reason))
    DropPlayer(target, reason)
    return true
end

---Moves player `from` to player `to`; both need a loaded character.
function Teleport(src, from, to)
    from, to = tonumber(from), tonumber(to)
    if not GetCharacter(from) or not GetCharacter(to) then return false end
    local coords = GetEntityCoords(GetPlayerPed(to))
    SetEntityCoords(GetPlayerPed(from), coords.x, coords.y, coords.z, false, false, false, false)
    Audit(src, ('moved player %d to player %d'):format(from, to))
    return true
end

staffCommand('kick', 'kick', function(src, args)
    local target = tonumber(args[1])
    if not target or not GetPlayerName(target) then return reply(src, 'error', 'Usage : /kick <id> [raison]') end
    local done, message = Kick(src, target, table.concat(args, ' ', 2))
    if not done then reply(src, 'error', message) end
end)

staffCommand('goto', 'players', function(src, args)
    if not Teleport(src, src, args[1]) then reply(src, 'error', 'Usage en jeu : /goto <id>') end
end)

staffCommand('bring', 'players', function(src, args)
    if not Teleport(src, args[1], src) then reply(src, 'error', 'Usage en jeu : /bring <id>') end
end)

---Opens the appearance editor of a player, for a staff member.
function EditSkin(src, target)
    if not OpenSkin(target) then return false end
    Audit(src, ('opened the appearance editor of player %d'):format(target))
    return true
end

staffCommand('skin', 'characters', function(src, args)
    if not EditSkin(src, tonumber(args[1]) or src) then reply(src, 'error', 'Usage : /skin [id], avec un personnage en jeu') end
end)

-- The way to appoint the first god: "setstaff <id> god" in the server console.
staffCommand('setstaff', 'staff', function(src, args)
    local id, rank = tonumber(args[1]), args[2]
    local license = args[1]
    if id then license = GetPlayerName(id) and GetPlayerIdentifierByType(id, 'license') end
    if not license or not rank then
        return reply(src, 'error', 'Usage : setstaff <id ou license:...> <god|admin|mod|sup|none>')
    end
    local done, message = Staff.set(src, license, rank == 'none' and '' or rank)
    reply(src, done and 'success' or 'error', done and 'Grade modifié.' or message)
end)
