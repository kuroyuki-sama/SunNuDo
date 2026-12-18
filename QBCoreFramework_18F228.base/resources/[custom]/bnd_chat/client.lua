-- 선누도 채팅: T 로 여는 독립 채팅창 · 근처 사람에게만 · 머리 위 말풍선(bnd_identity 이름표 위)
--   / 로 시작하면 명령어로 실행해요 (기본 채팅창과 같아요)
local open = false
local history = {}

local function setOpen(v)
    open = v
    SetNuiFocus(v, false)
    SendNUIMessage({ action = 'input', open = v })
end

RegisterCommand('bnd_chat_open', function()
    if open or IsPauseMenuActive() then return end
    if IsNuiFocused() then return end   -- 휴대폰 · MDT 등 다른 화면을 쓰는 중엔 안 열려요 (글자 치다 T 를 눌러도)
    setOpen(true)
end, false)
RegisterKeyMapping('bnd_chat_open', '선누도 채팅 열기', 'keyboard', Config.Key)

-- 기본 채팅창 막기
--   T: 기본 채팅은 이 조작(245)을 눌렀는지 보고 열려요 → 막아요
--   L: 기본 채팅은 L(toggleChat)로 '항상 보이기 / 숨기기'를 바꿔요 (차 잠금 L 과 겹침)
--      → 기본 채팅창을 늘 '숨김'으로 돌려놔요. 메시지는 전부 이 채팅창에 보여요
local function hideDefault()
    if GetResourceState('chat') == 'started' then ExecuteCommand('toggleChat hidden') end
end
if Config.BlockDefaultChat then
    CreateThread(function()
        Wait(3000)
        hideDefault()
        while true do
            DisableControlAction(0, 245, true)
            if IsControlJustPressed(0, 182) or IsDisabledControlJustPressed(0, 182) then   -- L
                SetTimeout(60, hideDefault)
            end
            Wait(0)
        end
    end)
    AddEventHandler('onClientResourceStart', function(r) if r == 'chat' then SetTimeout(1000, hideDefault) end end)
end

RegisterNUICallback('send', function(d, cb)
    cb(1)
    setOpen(false)
    local text = tostring(d and d.text or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if text == '' then return end
    if history[#history] ~= text then history[#history + 1] = text if #history > 30 then table.remove(history, 1) end end
    if text:sub(1, 1) == '/' then
        ExecuteCommand(text:sub(2))
    else
        TriggerServerEvent('bnd_chat:server:say', text)
    end
end)
RegisterNUICallback('close', function(_, cb) cb(1) setOpen(false) end)
RegisterNUICallback('history', function(_, cb) cb(history) end)

-- 근처 사람이 말했어요
RegisterNetEvent('bnd_chat:client:say', function(sid, name, text)
    SendNUIMessage({ action = 'msg', kind = 'say', name = name, text = text, me = sid == GetPlayerServerId(PlayerId()) })
end)

-- 다른 모드가 보내는 채팅 (공지 · 명령어 결과 등)도 이 창에 보여 줘요
local function strip(s) return (tostring(s or ''):gsub('%^%d', '')) end
RegisterNetEvent('chat:addMessage', function(m)
    if type(m) == 'string' then return SendNUIMessage({ action = 'msg', kind = 'sys', text = strip(m) }) end
    if type(m) ~= 'table' then return end
    local a = m.args or {}
    local c = m.color
    SendNUIMessage({ action = 'msg', kind = 'sys', name = a[2] and strip(a[1]) or nil, text = strip(a[2] or a[1] or m.template or ''),
        color = type(c) == 'table' and ('rgb(%d,%d,%d)'):format(c[1] or 255, c[2] or 255, c[3] or 255) or nil })
end)
RegisterNetEvent('chatMessage', function(author, color, text)
    SendNUIMessage({ action = 'msg', kind = 'sys', name = author ~= '' and strip(author) or nil, text = strip(text),
        color = type(color) == 'table' and ('rgb(%d,%d,%d)'):format(color[1] or 255, color[2] or 255, color[3] or 255) or nil })
end)
RegisterNetEvent('chat:clear', function() SendNUIMessage({ action = 'clear' }) end)

-- 명령어 도움말 (/ 를 치면 아래에 떠요)
local Sugg = {}
local function addSugg(name, help)
    if type(name) ~= 'string' then return end
    name = name:gsub('^/', '')
    Sugg[name] = help or ''
end
RegisterNetEvent('chat:addSuggestion', function(name, help) addSugg(name, help) end)
RegisterNetEvent('chat:addSuggestions', function(list) for _, s in ipairs(list or {}) do addSugg(s.name, s.help) end end)
RegisterNetEvent('chat:removeSuggestion', function(name) if type(name) == 'string' then Sugg[name:gsub('^/', '')] = nil end end)
RegisterNUICallback('suggest', function(d, cb)
    local q = tostring(d and d.q or ''):lower()
    local out = {}
    for name, help in pairs(Sugg) do
        if name:lower():sub(1, #q) == q then out[#out + 1] = { name = name, help = help } end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    while #out > 6 do table.remove(out) end
    cb(out)
end)

CreateThread(function()
    Wait(1000)
    SendNUIMessage({ action = 'config', logSeconds = Config.LogSeconds, logMax = Config.LogMax, maxLength = Config.MaxLength })
end)

AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() and open then SetNuiFocus(false, false) end end)
