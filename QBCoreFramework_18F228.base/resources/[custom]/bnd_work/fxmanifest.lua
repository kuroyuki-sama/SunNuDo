fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_work'
description '선누도식 시민 직업 8가지 (QBCore)'
version '1.0.0'

shared_script 'config.lua'
shared_script 'shared/utils.lua'
shared_script '@bnd_dev/cfgsync.lua'

client_scripts {
    'client/main.lua',
    'client/route.lua',
    'client/mining.lua',
    'client/fishing.lua',
    'client/construction.lua',
    'client/cleaning.lua',
    'client/logging.lua',           -- ★ 신규
}
server_scripts {
    'server/main.lua',
    'server/construction.lua',           -- ★ 신규
    'server/fishing.lua',
}

ui_page 'html/index.html'
files {
    'html/index.html',
    'html/style.css',
    'html/script.js',
}

dependencies {
    'qb-core',
    'qb-menu',
}