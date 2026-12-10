fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_clothes'
description '선누도 옷가게 · 미용실 (bnd_creator 꾸미기 화면으로 골라서 사요)'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'

dependencies { 'qb-core', 'bnd_creator' }
