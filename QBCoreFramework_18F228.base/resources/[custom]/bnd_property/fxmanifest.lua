fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'SunNuDo'
description '선누도 부동산 · 1인 1채 · 사유지 · 집꾸미기 · MDT 미리보기'
version '1.1.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'

client_script 'client.lua'
server_script 'server.lua'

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
