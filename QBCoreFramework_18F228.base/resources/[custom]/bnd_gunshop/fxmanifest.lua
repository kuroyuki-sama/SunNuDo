fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_gunshop'
description '선누도 총기 상점 (남부 · 북부): 점원과 대화 → 사진 목록에서 권총 · 산탄총 · 소총 · 탄약 사기'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭) · /gunshoppoint 로 저장한 자리
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core', 'qb-inventory', 'bnd_npc' }
