-- Appearance editor. Only the server opens it, and a client can save only while it is open for them.
local editing = {} -- [source] = the character being edited

---@return boolean opened
function OpenSkin(src)
    src = tonumber(src)
    local c = Characters.live(src)
    if not c or not c.spawned then return false end
    editing[src] = c
    TriggerClientEvent('mrvx:openSkin', src, c.appearance == nil) -- a new character cannot skip it
    return true
end

MRVX.onNet('mrvx:saveAppearance', {
    cooldown = 1000,
    args = { function(v) return type(v) == 'table' end },
}, function(src, values)
    local c = editing[src]
    if not c or Characters.live(src) ~= c then return end
    values = Appearance.clean(values)
    if not values then return Notify(src, { type = 'error', message = 'Apparence invalide.' }) end

    local isNew = c.appearance == nil
    if not pcall(MySQL.update.await, 'UPDATE mrvx_characters SET appearance = ? WHERE id = ?', { json.encode(values), c.id }) then
        return Notify(src, { type = 'error', message = 'Erreur du serveur, réessaie.' })
    end
    if Characters.live(src) ~= c then return end -- left meanwhile
    c.appearance = values
    editing[src] = nil
    if isNew then SetPlayerRoutingBucket(src, 0) end -- they were alone until now, see loadCharacter
    TriggerClientEvent('mrvx:appearanceSaved', src, values)
    TriggerEvent('mrvx:appearanceChanged', src, values)
end)

MRVX.onNet('mrvx:cancelSkin', { cooldown = 0, args = {} }, function(src)
    if editing[src] and editing[src].appearance then editing[src] = nil end
end)

AddEventHandler('playerDropped', function() editing[source] = nil end)

exports('OpenSkin', OpenSkin)
exports('GetAppearance', function(src)
    local c = Characters.live(tonumber(src))
    return c and c.appearance
end)
