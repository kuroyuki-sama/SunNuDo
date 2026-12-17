local QBCore = exports['qb-core']:GetCoreObject()
local Last = {}

local function clean(s)
    s = tostring(s or ''):gsub('[%c]', ' '):gsub('%^%d', ''):gsub('^%s+', ''):gsub('%s+$', '')
    -- 글자 수 자르기 (한글이 깨지지 않게 UTF-8 글자 단위)
    local out, n = {}, 0
    for ch in s:gmatch('[\0-\127\194-\244][\128-\191]*') do
        n = n + 1
        if n > Config.MaxLength then break end
        out[n] = ch
    end
    return table.concat(out)
end

RegisterNetEvent('bnd_chat:server:say', function(text)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local now = GetGameTimer() / 1000
    if Last[src] and now - Last[src] < Config.Cooldown then
        return TriggerClientEvent('QBCore:Notify', src, '채팅이 너무 빨라요. 잠깐만 기다려 주세요.', 'error', 2000)
    end
    text = clean(text)
    if text == '' or text:sub(1, 1) == '/' then return end
    Last[src] = now
    local ci = P.PlayerData.charinfo or {}
    local name = (ci.lastname or '') .. (ci.firstname or '')
    local me = GetEntityCoords(GetPlayerPed(src))
    for _, id in ipairs(GetPlayers()) do
        local pid = tonumber(id)
        local ped = GetPlayerPed(pid)
        if ped ~= 0 and #(GetEntityCoords(ped) - me) <= Config.Range then
            TriggerClientEvent('bnd_chat:client:say', pid, src, name, text)
        end
    end
    print(('[bnd_chat] %s(%d): %s'):format(name, src, text))
end)

AddEventHandler('playerDropped', function() Last[source] = nil end)
