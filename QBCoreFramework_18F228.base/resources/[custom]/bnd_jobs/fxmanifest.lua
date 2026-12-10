fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_jobs'
description '선누도식 조직·직업 기본 세팅 (QBCore)'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
server_script 'server.lua'

dependency 'qb-core'
