fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'SunNuDo'
description '선누도 부동산 · 1인 1채 · 사유지 · 집꾸미기 · MDT 매물 사진'
version '1.1.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'

client_script 'client.lua'
server_scripts {
    '@oxmysql/lib/MySQL.lua',   -- 이게 없으면 MySQL 이 비어서 "부동산 DB가 아직 준비되지 않았어요" 가 떠요
    'server.lua',
}

files {
    'README_설치및사용법.txt'
}

dependencies {
    'qb-core',
    'qb-interior',
    'oxmysql',
    'bnd_dev',
    'bnd_label',
}
