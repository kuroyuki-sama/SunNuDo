local QBCore = exports['qb-core']:GetCoreObject()

-- 무전 채널마다 누가 있는지 (캐릭터 이름 · 직급) 1초마다 모아서 그 채널 사람들에게만 보내요
local Last = {}   -- [src] = 마지막으로 보낸 목록 문자열

local function nameOf(P)
    local c = P.PlayerData.charinfo or {}
    return (c.lastname or '') .. (c.firstname or '')
end

CreateThread(function()
    while true do
        Wait(1000)
        local channels = {}
        for _, pid in ipairs(GetPlayers()) do
            local src = tonumber(pid)
            local ch = src and tonumber(Player(src).state.radioChannel) or 0
            if ch and ch > 0 then
                local P = QBCore.Functions.GetPlayer(src)
                if P then
                    local job = P.PlayerData.job or {}
                    channels[ch] = channels[ch] or {}
                    table.insert(channels[ch], { id = src, name = nameOf(P), grade = job.grade and job.grade.name or '' })
                end
            end
        end
        local seen = {}
        for ch, list in pairs(channels) do
            table.sort(list, function(a, b) return a.id < b.id end)
            local key = ch .. json.encode(list)
            for _, m in ipairs(list) do
                seen[m.id] = true
                if Last[m.id] ~= key then
                    Last[m.id] = key
                    TriggerClientEvent('bnd_radio:client:members', m.id, ch, list)
                end
            end
        end
        for src in pairs(Last) do
            if not seen[src] then
                Last[src] = nil
                TriggerClientEvent('bnd_radio:client:members', src, 0, {})
            end
        end
    end
end)

AddEventHandler('playerDropped', function() Last[source] = nil end)
