fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_bike'
description '선누도식 자전거 대여소 (QBCore)'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client/main.lua'
server_script 'server/main.lua'

dependencies {
    'qb-core',
    'qb-menu',
}
