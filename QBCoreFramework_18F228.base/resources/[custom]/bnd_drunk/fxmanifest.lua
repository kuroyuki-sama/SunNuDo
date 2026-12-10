fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_drunk'
description '선누도 술 · 담배: 취기(흐림 · 비틀거림 · 시간 지나면 깸) · 담배 피우기 · 경찰 음주측정기 · 음주운전 신고'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core' }
