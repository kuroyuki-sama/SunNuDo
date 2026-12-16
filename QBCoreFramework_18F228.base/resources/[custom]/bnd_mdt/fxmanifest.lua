fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'SunNuDo'
description '선누도 직업별 모바일 데이터 터미널(MDT)'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'

client_script 'client/main.lua'
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/bonus.lua',
}

ui_page 'html/index.html'
files {
    'html/index.html',
    'html/style.css',
    'html/richtext.js',
    'html/app.js',
    'html/group.js',
    'html/traffic.js',
    'html/bonus.js',
}

dependencies {
    'qb-core',
    'bnd_phone',
    'bnd_property',
}
