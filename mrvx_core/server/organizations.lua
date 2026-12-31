-- Jobs and factions: named groups of characters with ordered grades, edited from the dashboard.
-- A character has at most one of each. Everything is kept in memory; the database is only written on changes.
-- Grades go from lowest to highest. Their id never changes, so reordering them promotes nobody.

---@param Organization table fields shown at the end of this file; functions are added to it
local function create(Organization)
    local items = {} -- [name] = { name, label, grades = { { id, label, salary } } }

    function Organization.load()
        for _, row in ipairs(MySQL.query.await('SELECT name, label, grades FROM ' .. Organization.table)) do
            items[row.name] = { name = row.name, label = row.label, grades = json.decode(row.grades) }
        end
    end

    function Organization.list()
        local list = {}
        for _, item in pairs(items) do list[#list + 1] = item end
        table.sort(list, function(a, b) return a.label < b.label end)
        return list
    end

    ---Falls back to the lowest grade when the grade is gone, and to '' and 0 when the organization is gone.
    ---@return string name, integer gradeId
    function Organization.resolve(name, gradeId)
        local item = items[name]
        if not item then return '', 0 end
        for _, grade in ipairs(item.grades) do
            if grade.id == gradeId then return name, gradeId end
        end
        return name, item.grades[1].id
    end

    ---@return integer? gradeId of the grade at this rank, 1 being the lowest
    function Organization.gradeAt(name, rank)
        local grade = items[name] and items[name].grades[rank]
        return grade and grade.id
    end

    ---What scripts see of a character's job or faction.
    function Organization.describe(name, gradeId)
        local item = items[name]
        for rank, grade in ipairs(item and item.grades or {}) do
            if grade.id == gradeId then
                return { name = name, label = item.label, grade = rank, gradeLabel = grade.label, salary = grade.salary }
            end
        end
    end

    ---@param data { name: string, label: string, grades: { id: integer?, label: string, salary: integer? }[], create: boolean? }
    function Organization.save(data)
        local name, label = data.name, Validate.label(data.label)
        if type(name) ~= 'string' or #name > 32 or not name:find('^%l[%l%d_]*$') then
            return nil, 'Identifiant invalide : minuscules, chiffres et _ (32 maximum).'
        end
        local current = items[name]
        if data.create and current then return nil, 'Cet identifiant est déjà utilisé.' end
        if not data.create and not current then return nil, Organization.unknown end
        if not label then return nil, 'Nom invalide (1 à 50 caractères).' end
        if type(data.grades) ~= 'table' or #data.grades < 1 or #data.grades > 50 then
            return nil, 'Il faut entre 1 et 50 grades.'
        end

        local known, nextId = {}, 1
        for _, grade in ipairs(current and current.grades or {}) do
            known[grade.id] = true
            nextId = math.max(nextId, grade.id + 1)
        end

        local grades, ids = {}, {}
        for i, grade in ipairs(data.grades) do
            local gradeLabel = type(grade) == 'table' and Validate.label(grade.label)
            local salary
            if not gradeLabel then return nil, ('Grade %d : nom invalide.'):format(i) end
            if Organization.paid then
                salary = type(grade.salary) == 'number' and math.tointeger(grade.salary)
                if not salary or salary < 0 or salary > 1000000000 then
                    return nil, ('%s : salaire invalide.'):format(gradeLabel)
                end
            end
            local id = grade.id
            if known[id] then
                known[id] = nil -- a second grade with the same id gets a new one
            else
                id, nextId = nextId, nextId + 1
            end
            grades[i], ids[i] = { id = id, label = gradeLabel, salary = salary }, id
        end

        local saved = MySQL.transaction.await({
            { query = ('REPLACE INTO %s (name, label, grades) VALUES (?, ?, ?)'):format(Organization.table), values = { name, label, json.encode(grades) } },
            { query = ('UPDATE mrvx_characters SET %s = ? WHERE %s = ? AND %s NOT IN (%s)')
                :format(Organization.gradeColumn, Organization.column, Organization.gradeColumn, table.concat(ids, ', ')),
                values = { ids[1], name } },
        })
        if not saved then error(Organization.table .. ' not saved') end
        items[name] = { name = name, label = label, grades = grades }
        Characters.refreshMembers(Organization, name)
        return items[name]
    end

    function Organization.delete(name)
        if not items[name] then return nil, Organization.unknown end
        local deleted = MySQL.transaction.await({
            { query = ('DELETE FROM %s WHERE name = ?'):format(Organization.table), values = { name } },
            { query = ("UPDATE mrvx_characters SET %s = '', %s = 0 WHERE %s = ?"):format(Organization.column, Organization.gradeColumn, Organization.column), values = { name } },
        })
        if not deleted then error(Organization.table .. ' not deleted') end
        items[name] = nil
        Characters.refreshMembers(Organization, name)
        return true
    end

    return Organization
end

-- field/gradeField: on characters in memory. column/gradeColumn: in mrvx_characters.
Jobs = create {
    table = 'mrvx_jobs', field = 'job', gradeField = 'grade', column = 'job', gradeColumn = 'grade',
    event = 'mrvx:jobChanged', paid = true, unknown = "Ce métier ou ce grade n'existe plus.",
}

Factions = create {
    table = 'mrvx_factions', field = 'faction', gradeField = 'factionGrade', column = 'faction', gradeColumn = 'faction_grade',
    event = 'mrvx:factionChanged', paid = false, unknown = "Cette faction ou ce grade n'existe plus.",
}
