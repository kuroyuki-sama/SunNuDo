fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_cityhall'
description '선누도 시청 (무료): 시청 정문 ↔ 사무실 내부, 시장 · 공무원 책상과 앉을 수 있는 의자'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core' }
