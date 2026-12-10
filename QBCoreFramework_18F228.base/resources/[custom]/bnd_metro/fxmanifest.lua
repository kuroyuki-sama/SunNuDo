fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_metro'
description '선누도 지하철: 교통정비공사 기관사가 직접 운행 · 승객 요금 · 기관사가 없으면 자동 운행'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client/main.lua'
server_script 'server/main.lua'

dependencies { 'qb-core' }
