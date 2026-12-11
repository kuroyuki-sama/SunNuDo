fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_duty'
description '선누도 근무 표시 · 직업별 근무복'
version '1.1.0'

ui_page 'html/index.html'
files { 'html/index.html', 'html/style.css', 'html/app.js' }

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'
client_script 'client.lua'

dependencies { 'qb-core' }
