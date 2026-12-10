fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_hud'
description '선누도 HUD (봉누도식): 미니맵 아래 체력 바 · 배고픔 · 목마름 · 스트레스, 오른쪽 위 날짜 · 시간 · 고유번호'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core' }
