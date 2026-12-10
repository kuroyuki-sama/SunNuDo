fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_duty'
description '선누도 근무 표시 · 근무복 (출근하면 근무복, 퇴근하면 원래 옷)'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'

dependencies { 'qb-core' }
