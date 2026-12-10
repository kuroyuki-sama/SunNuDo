fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_police'
description '선누도 경찰: 경찰서 사이 이동 · 경찰서 출근 · 개인 경찰차 · 신고 추적 · 유치장 구금'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
ui_page 'html/jail.html'
files { 'html/jail.html' }

client_scripts { 'client.lua', 'jail_client.lua' }
server_scripts { 'server.lua', 'jail_server.lua' }

dependencies { 'qb-core', 'bnd_npc' }
