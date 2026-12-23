fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_pandora'
description '선누도 판도라 연구소: 언더그라운드 약품 작업대 (긴급 소생 팩 · 리미트 오버 패치 · 회복 주사 · H-패치) · /pandorabench 로 자리 옮기기'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭) · /pandorabench 로 저장한 자리
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core', 'qb-inventory', 'bnd_npc' }
