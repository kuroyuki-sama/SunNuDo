fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_group'
description '선누도 그룹 시스템 (봉누도2식 그룹 MDT): 구성원 · 근무 · 공지 · 익명 게시판 · 전체 채팅 · 공용 계좌 · 인사 · 계급 · 이름표 이모지'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_scripts { '@oxmysql/lib/MySQL.lua', 'server.lua' }

dependencies { 'qb-core', 'oxmysql' }
