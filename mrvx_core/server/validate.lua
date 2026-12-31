Validate = {}

---@return string? trimmed name, nil when invalid
function Validate.name(value)
    if type(value) ~= 'string' or #value > 128 then return end
    value = value:match('^%s*(.-)%s*$')
    local length = utf8.len(value)
    -- ^ and ~ are FiveM/GTA colour codes
    if not length or length < 2 or length > 32 or value:find('[%c%d<>"&%%^~]') then return end
    return value
end

---Free text shown to players, such as a job or grade name.
function Validate.label(value)
    if type(value) ~= 'string' or #value > 200 then return end
    value = value:match('^%s*(.-)%s*$')
    local length = utf8.len(value)
    if not length or length < 1 or length > 50 or value:find('%c') then return end
    return value
end

---@param value any expected as YYYY-MM-DD
---@param today string YYYY-MM-DD
function Validate.birthdate(value, today)
    if type(value) ~= 'string' then return false end
    local y, m, d = value:match('^(%d%d%d%d)%-(%d%d)%-(%d%d)$')
    if not y then return false end
    y, m, d = tonumber(y), tonumber(m), tonumber(d)

    -- Not os.time: it fails for dates before 1970 on Windows.
    local days = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
    if y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0) then days[2] = 29 end
    if y < 1900 or not days[m] or d < 1 or d > days[m] then return false end

    local latest = ('%04d%s'):format(tonumber(today:sub(1, 4)) - Settings.minAge, today:sub(5))
    return value <= latest
end
