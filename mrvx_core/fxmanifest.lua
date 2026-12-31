fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'mrvx_core'
author 'MrPaulon'
description 'MRVX - core roleplay framework'
version '0.1.0'

dependencies { '/onesync', 'oxmysql' }

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'lib/net.lua',
    'server/validate.lua',
    'server/database.lua',
    'server/settings.lua',
    'server/staff.lua',
    'server/organizations.lua',
    'server/main.lua',
    'server/admin.lua',
    'server/dashboard.lua',
}

client_scripts { 'client/ui.lua', 'client/main.lua', 'client/dashboard.lua', 'client/prompts.lua' }

ui_page 'web/dist/index.html'
files { 'web/dist/index.html', 'web/dist/assets/*', 'assets/dot.png' }
