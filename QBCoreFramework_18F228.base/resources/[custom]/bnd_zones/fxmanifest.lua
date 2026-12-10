fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_zones'
description '선누도 구역(동네) 지도 · 현재 위치 표시'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client/main.lua'
server_script 'server/main.lua'

ui_page 'html/index.html'
files { 'html/index.html' }
