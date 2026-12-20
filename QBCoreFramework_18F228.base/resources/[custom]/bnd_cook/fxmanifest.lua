fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_cook'
description '선누도 요리: 식당(옐로 잭 인 바) · 집(가스레인지 가구)에서 레시피로 요리 · 식당 사기 (주인 · 진열 · 금고)'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)

ui_page 'html/index.html'
files { 'html/index.html' }

client_scripts { 'client.lua', 'shop_client.lua' }
server_scripts { 'shop_server.lua', 'server.lua' }

dependencies { 'qb-core', 'qb-inventory', 'qb-menu' }