fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_radio'
description '선누도 무전기: 오른쪽 위 무전 참여자 목록 · 작은 채널 창 · 지직 소리'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core', 'pma-voice' }
