fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_trade'
description '선누도 1:1 거래 (F2 › 시민 행동 › 거래하기): 아이템 · 현금 · 은행 이체 · 차 · 둘 다 잠그고 확정하면 한꺼번에 바꿔요'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
client_script 'client.lua'
server_scripts { '@oxmysql/lib/MySQL.lua', 'server.lua' }

dependencies { 'qb-core', 'qb-inventory' }
