fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_logistics'
description '선누도 물류센터: BILGECO 건물 ↔ GTA 대형 창고 내부, 택배 분류 일 (트럭 운송 지게차 싣기도 여기서)'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core', 'bnd_label' }
