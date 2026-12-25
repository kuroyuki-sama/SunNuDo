fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_salvage'
description '선누도 폐차 수리: 튜닝샵 직원이 사업체 MDT 에서 의뢰를 받아 폐차 직전의 차를 몰고 와서 고치는 일'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html', 'html/games.js', 'html/engine.js', 'html/shop.js' }

shared_script 'config.lua'
shared_script 'catalog.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_scripts { 'zones_client.lua', 'parts_client.lua', 'client.lua', 'tires_client.lua' }
server_scripts { 'zones_server.lua', 'parts_server.lua', 'server.lua', 'tires_server.lua' }

dependencies { 'qb-core', 'qb-inventory', 'bnd_group', 'bnd_tuning' }
