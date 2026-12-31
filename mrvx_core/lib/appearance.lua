-- What an appearance is made of: a flat table of whole numbers, checked by the server and applied by the client.
-- The page labels these keys in web/src/skin/tabs.ts.
Appearance = {
    parts = {},  -- what is applied together: { kind, index, key }
    fields = {}, -- [key] = { part, min, max, default }
}

local function part(kind, index, key, fields)
    local new = { kind = kind, index = index, key = key }
    Appearance.parts[#Appearance.parts + 1] = new
    for name, field in pairs(fields) do
        Appearance.fields[name] = { part = new, min = field[1], max = field[2], default = field[3] }
    end
end

-- First: the game ignores the rest of the face without it. Mixes go from 0 (mother) to 100 (father).
part('heritage', nil, 'heritage', {
    mother = { 0, 45, 21 }, father = { 0, 45, 0 }, shapeMix = { 0, 100, 50 }, skinMix = { 0, 100, 50 },
})

for i = 0, 19 do
    part('feature', i, 'feature' .. i, { ['feature' .. i] = { -100, 100, 0 } })
end

for i = 0, 12 do
    local key = 'overlay' .. i
    part('overlay', i, key, {
        [key] = { -1, 254, i == 2 and 0 or -1 }, -- -1 for none; everyone starts with eyebrows
        [key .. '_opacity'] = { 0, 100, 100 },
        [key .. '_color'] = { 0, 63, 0 },
    })
end

part('hair', nil, 'hair', { hair = { 0, 9999, 0 }, hair_color = { 0, 63, 0 }, hair_highlight = { 0, 63, 0 } })
part('eyes', nil, 'eyes', { eyes = { 0, 31, 0 } })

-- The highest clothing numbers depend on the packs the server streams: only the client knows them.
for _, i in ipairs { 1, 3, 4, 5, 6, 7, 8, 9, 10, 11 } do
    local key = 'component' .. i
    part('component', i, key, { [key] = { 0, 9999, 0 }, [key .. '_texture'] = { 0, 255, 0 } })
end
for _, i in ipairs { 0, 1, 2, 6, 7 } do
    local key = 'prop' .. i
    part('prop', i, key, { [key] = { -1, 9999, -1 }, [key .. '_texture'] = { 0, 255, 0 } })
end

---@param values table missing fields get their default, unknown ones are dropped
---@return table<string, integer>? complete appearance, nil when a value is invalid
function Appearance.clean(values)
    local result = {}
    for key, field in pairs(Appearance.fields) do
        local value = values[key]
        if value == nil then value = field.default end
        value = type(value) == 'number' and math.tointeger(value)
        if not value or value < field.min or value > field.max then return nil end
        result[key] = value
    end
    return result
end
