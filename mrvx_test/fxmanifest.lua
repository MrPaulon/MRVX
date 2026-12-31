fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'mrvx_test'
author 'MrPaulon'
description 'MRVX - in-game tests of the interfaces, for development servers'
version '0.1.0'

dependency 'mrvx_core'

server_scripts { '@mrvx_core/lib/net.lua', 'server.lua' }
client_script 'client.lua'
