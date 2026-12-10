fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_portal'
description '선누도 포탈: 두 자리를 [E] 로 오가요 (카지노 앞 ↔ 펜트하우스 등)'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_script 'server.lua'

dependency 'qb-core'
