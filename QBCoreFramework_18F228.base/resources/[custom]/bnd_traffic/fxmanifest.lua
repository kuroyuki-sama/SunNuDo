fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_traffic'
description '선누도 교통정비공사: 기지 사이 이동 · 기지 출근 · 개인 작업차'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core', 'bnd_npc' }
