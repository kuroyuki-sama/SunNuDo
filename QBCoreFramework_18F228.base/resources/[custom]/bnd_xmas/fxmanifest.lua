fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_xmas'
description '선누도 크리스마스 이벤트: 맵 곳곳의 선물상자를 찾으면 랜덤 보상'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core', 'qb-inventory' }
