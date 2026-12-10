fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_creator'
description '선누도 캐릭터 커스터마이징 (처음 캐릭터 만들기 · 관리자 /creator). qb-clothing 저장 방식 그대로라 옷 · 얼굴이 그대로 불러와져요'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

client_script 'client.lua'

dependencies { 'qb-core' }
