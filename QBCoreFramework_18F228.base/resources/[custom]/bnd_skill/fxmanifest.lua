fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_skill'
description '선누도 숙련도: 직업을 할수록 레벨이 올라요 (다른 직업 모드가 함께 써요)'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
server_script 'server.lua'
client_script 'client.lua'

dependencies { 'qb-core' }
