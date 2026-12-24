fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_illegal'
description '선누도 불법 사업체 인수: 언더그라운드 브로커(한실장) 메뉴 → 사업체 목록 창 → 갱단이 인수 · 포기'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core', 'bnd_underground' }
