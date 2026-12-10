fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_death'
description '선누도 기절 · 소생: 기절 화면, EMS · 판도라 호출, EMS · 판도라만 소생, 5분 뒤 소생 포기, 15분 뒤 병원 리스폰'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core' }

-- 기존 qb-ambulancejob 을 빼도, 그걸 필요로 하는 다른 모드가 안 멈추게 대신 이름을 맡아요
provide 'qb-ambulancejob'
