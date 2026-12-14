fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_voice'
description '선누도 음성 범위: ` 짧게 누르면 단계 바꾸기 · ` 누른 채 휠로 1m 씩 조절 · /voicerange 숫자 · 확성기 아이템 (50m)'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'pma-voice', 'qb-core' }
