fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_work'
description '선누도식 시민 직업 8가지: 운송, 채광, 환경미화, 벌목, 요리, 낚시, 노가다, 청소 (QBCore)'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_scripts {
    'client/main.lua',
    'client/route.lua',
}
server_script 'server/main.lua'

dependencies {
    'qb-core',
    'qb-menu',
}
