fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'bnd_phone'
description '선누도 휴대폰 (전화 · 문자 · 카메라 · 갤러리 · 선스타그램 · 톡톡 · 서비스 · 뉴스 · 은행 · 녹음 · 메모 · 설정)'
version '1.0.0'

shared_script 'config.lua'
shared_script '@bnd_dev/cfgsync.lua'   -- 게임 안 설정 (F9 › 설정 탭)
client_scripts {
    'client/main.lua',
    'client/live.lua',
}
server_script {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/upload.lua',   -- 선포티파이 음악 올리기 (내 PC 브라우저 → 서버)
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
    'html/upmusic.js',
    'html/ios.css',
    'html/fonts/*.woff2',
    'html/music/*.mp3',   -- 선누도 음악 (서버 공용 곡) · config.lua 의 Config.Music.Library
    'html/music/*.ogg',
    'html/music/*.m4a',
    'html/music/*.MP3',
}

dependencies {
    'qb-core',
    'oxmysql',
}
