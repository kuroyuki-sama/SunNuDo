fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_taxi'
description '선누도 택시: 교통정비공사 직원이 택시 운행 · 이동 거리 미터기'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
shared_script 'fare.lua'
client_script 'client/main.lua'
server_script 'server/main.lua'

dependencies { 'qb-core' }