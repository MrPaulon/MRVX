Database = {}

---Upgrades a table created by an earlier version.
local function addColumns(tableName, firstColumn, definition)
    if #MySQL.query.await(("SHOW COLUMNS FROM %s LIKE '%s'"):format(tableName, firstColumn)) == 0 then
        MySQL.query.await(('ALTER TABLE %s %s'):format(tableName, definition))
    end
end

function Database.prepare()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS mrvx_users (
            license VARCHAR(64) NOT NULL PRIMARY KEY,
            name VARCHAR(255) NOT NULL,
            last_seen TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
        ) DEFAULT CHARSET = utf8mb4
    ]])
    addColumns('mrvx_users', 'staff', "ADD COLUMN staff VARCHAR(8) NOT NULL DEFAULT ''")
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS mrvx_characters (
            id INT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
            license VARCHAR(64) NOT NULL,
            first_name VARCHAR(32) NOT NULL,
            last_name VARCHAR(32) NOT NULL,
            birthdate DATE NOT NULL,
            sex CHAR(1) NOT NULL,
            cash BIGINT NOT NULL,
            bank BIGINT NOT NULL,
            x DOUBLE NOT NULL,
            y DOUBLE NOT NULL,
            z DOUBLE NOT NULL,
            heading DOUBLE NOT NULL,
            created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            INDEX (license)
        ) DEFAULT CHARSET = utf8mb4
    ]])
    -- '' and 0 mean no job, or no faction
    addColumns('mrvx_characters', 'job',
        "ADD COLUMN job VARCHAR(32) NOT NULL DEFAULT '', ADD COLUMN grade INT NOT NULL DEFAULT 0")
    addColumns('mrvx_characters', 'faction',
        "ADD COLUMN faction VARCHAR(32) NOT NULL DEFAULT '', ADD COLUMN faction_grade INT NOT NULL DEFAULT 0")
    -- NULL until the player has made one
    addColumns('mrvx_characters', 'appearance', 'ADD COLUMN appearance TEXT')
    addColumns('mrvx_characters', 'last_played', 'ADD COLUMN last_played TIMESTAMP NULL')
    for _, name in ipairs { 'mrvx_jobs', 'mrvx_factions' } do
        MySQL.query.await(([[
            CREATE TABLE IF NOT EXISTS %s (
                name VARCHAR(32) NOT NULL PRIMARY KEY,
                label VARCHAR(50) NOT NULL,
                grades TEXT NOT NULL
            ) DEFAULT CHARSET = utf8mb4
        ]]):format(name))
    end
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS mrvx_settings (
            name VARCHAR(64) NOT NULL PRIMARY KEY,
            value TEXT NOT NULL
        ) DEFAULT CHARSET = utf8mb4
    ]])
end
