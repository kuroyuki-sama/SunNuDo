-- 다른 모드에서 쓰기: exports['bnd_zones']:GetZoneName(x, y) → '데이비스'
exports('GetZone', function(x, y)
    local z = Config.ZoneAt(tonumber(x) or 0, tonumber(y) or 0)
    return { id = z.id, name = z.name, en = z.en }
end)
exports('GetZoneName', function(x, y)
    return Config.ZoneAt(tonumber(x) or 0, tonumber(y) or 0).name
end)

--------------------------------------------------------------------------------
-- 서버 공지 (관리자 /공지 내용 · 서버 콘솔에서도 공지 내용)
--------------------------------------------------------------------------------
local QBCore = exports['qb-core']:GetCoreObject()
local N = Config.Notice or {}

local function announce(text, by)
    text = tostring(text or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if text == '' then return false end
    if #text > 300 then text = text:sub(1, 300) end
    TriggerClientEvent('bnd_zones:client:notice', -1, text, tonumber(N.Seconds) or 10)
    if N.Chat ~= false then
        TriggerClientEvent('chat:addMessage', -1, { color = { 255, 196, 0 }, multiline = true, args = { '[공지]', text } })
    end
    print(('[bnd_zones] 공지 (%s): %s'):format(by or '콘솔', text))
    return true
end
exports('Announce', function(text) return announce(text, '모드') end)

for _, name in ipairs(N.Commands or { '공지' }) do
    QBCore.Commands.Add(name, '서버 전체 공지 (관리자)', { { name = '내용', help = '공지할 내용' } }, true, function(src, args)
        if not announce(table.concat(args or {}, ' '), GetPlayerName(src)) then
            TriggerClientEvent('QBCore:Notify', src, '공지할 내용을 적어 주세요. 예) /공지 1분 뒤 서버를 껐다 켭니다', 'error')
        end
    end, 'admin')
end
-- 서버 콘솔 · txAdmin 에서: 공지 내용
RegisterCommand('공지콘솔', function(src, args)
    if src ~= 0 then return end
    announce(table.concat(args, ' '), '콘솔')
end, true)
