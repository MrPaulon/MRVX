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
    'lib/appearance.lua',
    'server/validate.lua',
    'server/database.lua',
    'server/settings.lua',
    'server/staff.lua',
    'server/organizations.lua',
    'server/main.lua',
    'server/skin.lua',
    'server/admin.lua',
    'server/dashboard.lua',
}

client_scripts {
    'lib/appearance.lua',
    'client/ui.lua',
    'client/main.lua',
    'client/skin.lua',
    'client/selection.lua',
    'client/dashboard.lua',
    'client/prompts.lua',
    'client/hud.lua',
}

ui_page 'web/dist/index.html'

loadscreen 'web/dist/loading/index.html'
loadscreen_manual_shutdown 'yes' -- closed by client/main.lua

files { 'web/dist/index.html', 'web/dist/assets/*', 'web/dist/map/*', 'web/dist/loading/*', 'assets/dot.png' }
