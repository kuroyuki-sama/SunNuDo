-- fxmanifest.lua
fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_mechanic'
description '선누도 수리기사: 교통정비공사 렉카 · 정비 (개발 중)'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client/main.lua'
server_script 'server/main.lua'

dependencies { 'qb-core' }