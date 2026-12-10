fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_fuel'
description '선누도 기름 (돈 내고 주유) — LegacyFuel 대신 사용'
version '1.0.0'

-- 다른 모드가 exports['LegacyFuel'] 을 불러도 이 모드가 대신 대답해요
provide 'LegacyFuel'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_script 'client/main.lua'
server_script 'server/main.lua'

ui_page 'html/index.html'
files { 'html/index.html' }

dependency 'qb-core'
