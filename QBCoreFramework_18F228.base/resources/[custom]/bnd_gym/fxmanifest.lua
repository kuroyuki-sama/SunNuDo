fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_gym'
description '선누도식 헬스장: 운동하면 체력, 근력, 폐활량이 올라요 (QBCore)'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client/main.lua'

ui_page 'html/index.html'
files { 'html/index.html' }
server_script 'server/main.lua'

dependency 'qb-core'
