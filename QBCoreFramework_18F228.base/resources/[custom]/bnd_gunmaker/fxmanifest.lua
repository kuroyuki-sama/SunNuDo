fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_gunmaker'
description '선누도 불법 총기 제작소: 언더그라운드 제작대에서 총기 · 총기 부품 제작 · /gunbench 로 자리 옮기기'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭) · /gunbench 로 저장한 자리
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core', 'qb-inventory', 'bnd_illegal' }
