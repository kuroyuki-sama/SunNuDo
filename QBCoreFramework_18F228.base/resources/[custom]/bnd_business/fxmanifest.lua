fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_business'
description '선누도 사업체 시스템'
version '1.0.0'

shared_script 'config.lua'
client_script 'client/main.lua'
server_script 'server/main.lua'

dependencies {
    'qb-core',
    'bnd_group',
}