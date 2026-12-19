fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_smuggle'
description '선누도 PVE: 화물선 마약 밀수 작전 (1단계 화물선 수색 · 2단계 차량 운반)'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core' }
