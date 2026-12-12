fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_identity'
description '선누도식 신원 확인: 신분증을 본 사람만 이름이 보여요 (QBCore)'
version '2.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client/main.lua'
server_script 'server/main.lua'

ui_page 'html/index.html'

files {
    'html/index.html',
}

dependencies {
    'qb-core',
    'bnd_underground',
}
