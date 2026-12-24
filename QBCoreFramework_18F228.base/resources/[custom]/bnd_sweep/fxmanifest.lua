fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_sweep'
description '선누도 재료 소탕: 불법 사업체별 PVE (판도라 = 약국 · 총기 제작소 = 총기 창고) → 경비 소탕 → 상자에서 제작 재료'
version '1.0.0'

ui_page 'html/index.html'
files { 'html/index.html' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client.lua'
server_script 'server.lua'

dependencies { 'qb-core', 'qb-inventory' }
