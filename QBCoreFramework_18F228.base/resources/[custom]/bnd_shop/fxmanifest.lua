fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_shop'
description '선누도 편의점: 점원 NPC 에게서 샌드위치 · 물 · 붕대 사기'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core' }
