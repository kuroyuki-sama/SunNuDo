fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_property'
author 'SunNuDo'
description '선누도 1인 1채 부동산 · 개인 인테리어 · 가구 배치'
version '1.0.0'

shared_scripts {
    'config.lua',
    '@bnd_dev/cfgsync.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server.lua',
}

client_scripts {
    'client.lua',
}

dependencies {
    'qb-core',
    'qb-menu',
    'qb-interior',
    'oxmysql',
    'bnd_dev',
    'qb-input',
}
