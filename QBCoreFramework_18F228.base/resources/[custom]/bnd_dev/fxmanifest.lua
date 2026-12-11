fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_dev'
description '선누도 관리자 개발 도구: 게임 안 설정 · 노클립 · 좌표 복사 · 물체 살펴보기 · 순간이동 · 차량 · 내 상태 · 시간/날씨 · 개체 수'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html', 'cfgsync.lua' }

client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core', 'bnd_label' }
