fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_license'
description '선누도식 운전면허 시험: 필기 + 실기 코스 (QBCore)'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client/main.lua'
server_script 'server/main.lua'

ui_page 'html/index.html'

files {
    'html/index.html',
}

dependency 'qb-core'
