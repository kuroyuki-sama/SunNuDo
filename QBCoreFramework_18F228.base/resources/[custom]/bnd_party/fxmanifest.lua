fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_party'
description '선누도식 파티 시스템 (QBCore)'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client/main.lua'
server_script 'server/main.lua'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
}

dependency 'qb-core'
