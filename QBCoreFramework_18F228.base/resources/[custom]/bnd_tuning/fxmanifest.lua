fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_tuning'
description '선누도 튜닝샵: 내 차를 몰고 가서 엔진 · 브레이크 · 색 등을 골라 보고 결제 (값은 차 값에 비례)'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭) · /tuningpoint 로 저장한 자리
shared_script 'price.lua'
client_script 'client.lua'
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server.lua',
}

dependencies { 'qb-core', 'oxmysql' }
