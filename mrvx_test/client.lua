-- One test per interface. /test opens the list, /test <name> runs one directly.
-- To add a test, complete `tests` below: it then appears in the list and in the command.
local core = exports.mrvx_core
local PISTOL = joaat('WEAPON_PISTOL')

local prompts, blips = {}, {}
local ped, vehicle  -- created by the tests
local before        -- { health, armour, armed } before the HUD test

local function notify(type, title, message)
    core:Notify({ type = type, title = title, message = message })
end

---Shows what an interface returned, in game and in the F8 console.
local function report(title, ...)
    local parts = {}
    for i = 1, select('#', ...) do
        local value = select(i, ...)
        parts[i] = type(value) == 'table' and json.encode(value) or tostring(value)
    end
    local message = table.concat(parts, ' | ')
    print(('[mrvx_test] %s: %s'):format(title, message))
    notify('info', title, 'Réponse : ' .. message)
end

local function server(name)
    return function() TriggerServerEvent('mrvx_test:server', name) end
end

local function loadModel(model)
    RequestModel(model)
    local timeout = GetGameTimer() + 10000
    while not HasModelLoaded(model) do
        if GetGameTimer() > timeout then
            notify('error', 'Test', 'Le modèle ne se charge pas.')
            return false
        end
        Wait(0)
    end
    return true
end

---@return vector3 a place in front of the player and to their right, in metres
local function around(forward, right)
    return GetOffsetFromEntityInWorldCoords(PlayerPedId(), right or 0.0, forward, 0.0)
end

local function used(label)
    return function() notify('success', 'Prompt', label) end
end

local function clearPrompts()
    for _, id in ipairs(prompts) do core:RemovePrompt(id) end
    prompts = {}
    if ped then DeleteEntity(ped) end
    ped = nil
end

local function clearHud()
    for _, blip in ipairs(blips) do RemoveBlip(blip) end
    blips = {}
    if vehicle then
        DeleteEntity(vehicle)
        SetWaypointOff()
    end
    vehicle = nil
    if before then
        local player = PlayerPedId()
        if not IsEntityDead(player) then
            SetEntityHealth(player, before.health)
            SetPedArmour(player, before.armour)
        end
        if not before.armed then RemoveWeaponFromPed(player, PISTOL) end
    end
    before = nil
end

local function clear()
    core:CloseMenu()
    core:HideHint()
    clearPrompts()
    clearHud()
end

local tests = {
    { section = 'Menus et formulaires' },
    { name = 'menu', label = 'Menu complet', icon = 'list', description = 'Tous les éléments, avec un sous-menu', run = function()
        report('Menu', core:OpenMenu({
            title = 'Personnalisation', description = 'Tous les éléments du menu', icon = 'car',
            options = {
                { type = 'carousel', label = 'Couleur', name = 'color', default = 'red',
                    choices = { { value = 'black', label = 'Noir' }, { value = 'red', label = 'Rouge' }, { value = 'blue', label = 'Bleu' } },
                    onChange = function(value) print('[mrvx_test] color = ' .. tostring(value)) end },
                { type = 'checkbox', label = 'Néons', name = 'neon', default = true },
                { type = 'slider', label = 'Teinte', name = 'tint', min = 0, max = 100, step = 5, unit = '%' },
                { type = 'separator', label = 'Mécanique' },
                { label = 'Moteur', description = 'Sous-menu', icon = 'cog', options = {
                    { type = 'checkbox', label = 'Turbo', name = 'turbo' },
                    { label = 'Essayer', description = 'Le menu reste ouvert', onSelect = function() notify('info', 'Menu', 'Vroum !') end },
                    { label = 'Encore un niveau', options = { { label = 'Choisir', value = 'deep' } } },
                } },
                { label = 'Indisponible', description = 'Ne doit pas réagir', icon = 'lock', disabled = true },
                { label = 'Valider', right = '2 400 $', icon = 'check', value = 'buy' },
            },
        }))
    end },
    { name = 'longmenu', label = 'Menu long', icon = 'scroll-text', description = '30 lignes, pour le défilement', run = function()
        local options = {}
        for i = 1, 30 do options[i] = { label = 'Article ' .. i, right = i * 10 .. ' $', icon = 'package' } end
        report('Menu long', core:OpenMenu({ title = 'Menu long', options = options }))
    end },
    { name = 'form', label = 'Formulaire', icon = 'text-cursor-input', description = 'Tous les types de champs', run = function()
        report('Formulaire', core:OpenForm({
            title = 'Virement', description = 'Tous les types de champs', submit = 'Envoyer',
            fields = {
                { name = 'name', label = 'Destinataire', required = true, placeholder = 'Prénom Nom', min = 2, max = 32 },
                { name = 'amount', label = 'Montant', type = 'number', required = true, min = 1, max = 100000 },
                { name = 'reason', label = 'Motif', type = 'choice',
                    options = { { value = 'gift', label = 'Cadeau' }, { value = 'bill', label = 'Facture' } } },
                { name = 'company', label = 'Entreprise', type = 'select', placeholder = 'Choisir une entreprise',
                    options = { { value = 'lsc', label = 'Los Santos Customs' }, { value = 'burgershot', label = 'Burger Shot' } } },
                { name = 'receipt', label = 'Recevoir un reçu', type = 'checkbox', default = true },
            },
        }))
    end },
    { name = 'confirm', label = 'Confirmation', icon = 'circle-question-mark', run = function()
        report('Confirmation', core:Confirm({ title = 'Acheter la maison ?', message = 'Elle coûte 250 000 $.', confirm = 'Acheter' }))
    end },
    { name = 'danger', label = 'Confirmation dangereuse', icon = 'triangle-exclamation-point', run = function()
        report('Confirmation', core:Confirm({ title = 'Vendre la maison ?', message = 'Action définitive.', confirm = 'Vendre', danger = true }))
    end },

    { section = 'Notifications et actions' },
    { name = 'notify', label = 'Notifications', icon = 'bell', description = 'Les 4 types, puis une du serveur', run = function()
        for _, type in ipairs { 'success', 'error', 'warning', 'info' } do
            notify(type, 'Type ' .. type, 'Exemple de notification.')
            Wait(400)
        end
        server('servernotify')()
    end },
    { name = 'progress', label = 'Barre de progression', icon = 'loader', description = '5 s, annulable, sans bouger', run = function()
        report('Progression', core:Progress({ label = 'Réparation du moteur', duration = 5000, canCancel = true, canMove = false }))
    end },
    { name = 'progressmove', label = 'Progression en marchant', icon = 'footprints', description = '5 s, non annulable', run = function()
        report('Progression', core:Progress({ label = 'Recherche dans les poches', duration = 5000, canMove = true }))
    end },
    { name = 'hint', label = 'Touche à afficher', icon = 'keyboard', description = 'Pendant 5 s', run = function()
        core:ShowHint({ key = 'E', label = 'Ranger le véhicule' })
        Wait(5000)
        core:HideHint()
    end },

    { section = 'Prompts 3D' },
    { name = 'prompt', label = 'Prompts autour de toi', icon = 'map-pin', description = 'Simple, à options et à maintenir', run = function()
        clearPrompts()
        local job = (core:GetCharacter() or {}).job
        local several = {
            { label = 'Parler', icon = 'message-circle', onSelect = used('Parler') },
            { label = 'Ouvrir le vestiaire', description = 'Maintenir 1,5 s', icon = 'shirt', hold = 1500, onSelect = used('Vestiaire') },
            { label = 'ERREUR : option visible', description = "canInteract l'interdit", canInteract = function() return false end, onSelect = used('ERREUR') },
            { label = 'ERREUR : option visible', description = 'Métier inexistant', job = 'mrvx_test_none', onSelect = used('ERREUR') },
        }
        if job then
            several[#several + 1] = { label = 'Réservé à ton métier', description = job.label, icon = 'briefcase', job = job.name, onSelect = used('Métier') }
        end
        prompts = {
            core:AddPrompt({ coords = around(3.0, -2.5), options = { { label = 'Prompt simple', onSelect = used('Simple') } } }),
            core:AddPrompt({ coords = around(3.0), options = several }),
            core:AddPrompt({ coords = around(3.0, 2.5), options = {
                { label = 'Crocheter', description = 'Maintenir 3 s', icon = 'lock', hold = 3000, onSelect = used('Crocheter') },
            } }),
        }
        notify('info', 'Prompts', '3 prompts devant toi. /test clear pour les retirer.')
    end },
    { name = 'promptped', label = 'Prompt sur un personnage', icon = 'user', description = 'Il marche, le prompt doit le suivre', run = function()
        clearPrompts()
        local model = joaat('a_m_y_business_01')
        if not loadModel(model) then return end
        local at = around(3.0)
        ped = CreatePed(4, model, at.x, at.y, at.z - 1.0, GetEntityHeading(PlayerPedId()) + 180.0, false, false)
        SetModelAsNoLongerNeeded(model)
        SetEntityInvincible(ped, true)
        SetBlockingOfNonTemporaryEvents(ped, true)
        TaskWanderInArea(ped, at.x, at.y, at.z, 5.0, 1.0, 5.0)
        prompts = { core:AddPrompt({ entity = ped, offset = vector3(0.0, 0.0, 0.3), options = {
            { label = 'Parler', icon = 'message-circle', onSelect = used('Parler au personnage') },
        } }) }
    end },

    { section = 'HUD et écrans' },
    { name = 'hud', label = 'HUD à pied', icon = 'heart-pulse', description = 'Blessure, gilet et munitions', run = function()
        clearHud()
        local player = PlayerPedId()
        before = { health = GetEntityHealth(player), armour = GetPedArmour(player), armed = HasPedGotWeapon(player, PISTOL, false) }
        SetEntityHealth(player, 150)
        SetPedArmour(player, 60)
        if not before.armed then GiveWeaponToPed(player, PISTOL, 48, false, true) end
        SetCurrentPedWeapon(player, PISTOL, true)
        notify('info', 'HUD', "Cours pour l'endurance, plonge pour l'oxygène. /test clear pour tout remettre.")
    end },
    { name = 'vehicle', label = 'Vitesse et minicarte', icon = 'car', description = 'Véhicule, itinéraire et 2 blips', run = function()
        clearHud()
        local player, model = PlayerPedId(), joaat('blista')
        if IsPedInAnyVehicle(player, true) then return notify('error', 'Test', 'Descends de ton véhicule.') end
        if not loadModel(model) then return end
        local at = around(4.0)
        vehicle = CreateVehicle(model, at.x, at.y, at.z, GetEntityHeading(player), true, false)
        SetModelAsNoLongerNeeded(model)
        SetPedIntoVehicle(player, vehicle, -1)
        local goal = around(800.0)
        SetNewWaypoint(goal.x, goal.y)
        for i, place in ipairs { around(100.0, 40.0), around(1500.0, 300.0) } do
            blips[i] = AddBlipForCoord(place.x, place.y, place.z)
            SetBlipColour(blips[i], i == 1 and 2 or 1)
            SetBlipAsShortRange(blips[i], i == 1)
        end
        notify('info', 'Minicarte', 'Le blip vert disparaît de loin, le rouge reste au bord. /test clear pour tout retirer.')
    end },
    { name = 'money', label = 'Argent', icon = 'banknote', description = '+250 $ puis -250 $', run = server('money') },
    { name = 'skin', label = "Éditeur d'apparence", icon = 'shirt', run = server('skin') },
    { name = 'dashboard', label = 'Dashboard', icon = 'layout-dashboard', run = function() ExecuteCommand('dashboard') end },

    { section = 'Nettoyage' },
    { name = 'clear', label = 'Tout retirer', icon = 'trash', description = 'Prompts, véhicule, arme et blips des tests', run = clear },
}

local function find(name)
    for _, test in ipairs(tests) do
        if test.name and test.name == name then return test end
    end
end

local function chooseTest()
    local options = {}
    for i, test in ipairs(tests) do
        options[i] = test.section and { type = 'separator', label = test.section }
            or { label = test.label, description = test.description, icon = test.icon, right = test.name, value = test.name }
    end
    return (core:OpenMenu({ title = 'Tests MRVX', description = '/test <nom> pour en lancer un directement', icon = 'flask-conical', options = options }))
end

RegisterNetEvent('mrvx_test:run', function(name)
    if not core:GetCharacter() then return end
    name = name or chooseTest()
    if not name then return end
    local test = find(name)
    if not test then return notify('error', 'Test', ('« %s » n\'existe pas. Tape /test pour la liste.'):format(name)) end
    test.run()
end)

CreateThread(function()
    local names = {}
    for _, test in ipairs(tests) do names[#names + 1] = test.name end
    TriggerEvent('chat:addSuggestion', '/test', 'Tester les interfaces MRVX', { { name = 'nom', help = table.concat(names, ', ') } })
end)

-- mrvx_core removes the interfaces and prompts of a stopped resource; the entities are ours.
AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if ped then DeleteEntity(ped) end
    clearHud()
end)
