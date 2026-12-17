fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_chat'
description '선누도 채팅: 기본 채팅창 대신 독립 채팅 UI (T) · 근처 사람 머리 위(이름표 위)에 말풍선 · / 명령어 그대로'
version '1.0.0'

shared_script 'config.lua'
client_script 'client.lua'
server_script 'server.lua'

ui_page 'html/index.html'
files { 'html/index.html' }

dependencies { 'qb-core' }
