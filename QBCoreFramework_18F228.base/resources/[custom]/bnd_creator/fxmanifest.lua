fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_creator'
description '선누도 캐릭터 커스터마이징 · 옷가게 · 미용실 (qb-clothing 저장 방식 그대로)'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_script '@oxmysql/lib/MySQL.lua'
server_script 'server.lua'

dependencies { 'qb-core' }
