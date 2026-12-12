fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_bank'
description '선누도 시청 은행업무 NPC - 현금 입출금'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'

client_script 'client.lua'
server_script 'server.lua'

dependencies {
    'qb-core',
    'bnd_npc',
}
