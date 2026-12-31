-- Hardened net events. Usable from any resource: server_script '@mrvx_core/lib/net.lua'
MRVX = MRVX or {}

local checks = {
    string = function(v) return type(v) == 'string' and #v <= 1024 end,
    boolean = function(v) return type(v) == 'boolean' end,
    -- v == v rejects NaN
    number = function(v) return type(v) == 'number' and v == v and v ~= math.huge and v ~= -math.huge end,
    integer = function(v) return type(v) == 'number' and math.tointeger(v) ~= nil end,
}

local lastCall = {}
local lastWarning = {}

AddEventHandler('playerDropped', function()
    lastCall[source], lastWarning[source] = nil, nil
end)

---Registers a client -> server event. Calls that are too frequent or malformed never reach the handler.
---@param name string
---@param options { cooldown: integer, args: (string|fun(value: any): boolean)[] } cooldown in ms, per player
---@param handler fun(source: integer, ...)
function MRVX.onNet(name, options, handler)
    local args = {}
    for i, check in ipairs(options.args) do
        args[i] = type(check) == 'function' and check or checks[check]
            or error(('%s: unknown argument type "%s"'):format(name, check), 2)
    end

    RegisterNetEvent(name, function(...)
        local src = source
        -- Empty/zero source: triggered by the server itself, not by a player.
        if type(src) ~= 'number' or src <= 0 then return end

        local now = GetGameTimer()
        local calls = lastCall[src] or {}
        lastCall[src] = calls
        if calls[name] and now - calls[name] < options.cooldown then return end
        calls[name] = now

        local valid = select('#', ...) <= #args
        for i = 1, #args do
            valid = valid and args[i]((select(i, ...)))
        end
        if not valid then
            -- At most one per player and minute: a cheater must not flood the console.
            if not lastWarning[src] or now - lastWarning[src] >= 60000 then
                lastWarning[src] = now
                print(('^3[mrvx] %s: invalid arguments from player %d^7'):format(name, src))
            end
            return
        end

        handler(src, ...)
    end)
end
