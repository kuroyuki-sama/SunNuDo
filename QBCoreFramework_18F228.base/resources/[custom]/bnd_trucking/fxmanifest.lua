fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_trucking'
description '선누도 트럭 운송: 지게차로 싣고 → 픽업트럭으로 트레일러 배송 → 반납 (숙련도 bnd_skill)'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client/main.lua'
server_script 'server/main.lua'

dependencies { 'qb-core' }
