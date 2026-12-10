local QBCore = exports['qb-core']:GetCoreObject()
local lastAlert = {}

local function bacOf(src) return tonumber(Player(src).state.bac) or 0 end
local function onDutyPolice(P)
    local j = P and P.PlayerData.job or {}
    return Config.BreathJobs[j.name or ''] and j.onduty ~= false
end

-- 담배
QBCore.Functions.CreateUseableItem(Config.CigItem, function(src)
    if Config.NeedLighter and not exports['qb-inventory']:HasItem(src, 'lighter', 1) then
        return TriggerClientEvent('QBCore:Notify', src, '라이터가 있어야 불을 붙일 수 있어요. 편의점에서 팔아요.', 'error')
    end
    TriggerClientEvent('bnd_drunk:client:smoke', src)
end)

RegisterNetEvent('bnd_drunk:server:lit', function()
    local src = source
    if exports['qb-inventory']:RemoveItem(src, Config.CigItem, 1, false, 'bnd_drunk smoke') then
        TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[Config.CigItem], 'remove')
        TriggerClientEvent('bnd_drunk:client:smokeStart', src)
    end
end)

-- 음주측정기
QBCore.Functions.CreateUseableItem(Config.BreathItem, function(src)
    if not onDutyPolice(QBCore.Functions.GetPlayer(src)) then
        return TriggerClientEvent('QBCore:Notify', src, '음주측정기는 출근한 경찰만 쓸 수 있어요.', 'error')
    end
    TriggerClientEvent('bnd_drunk:client:breath', src)
end)

local function verdict(b)
    if b >= 0.08 then return '면허 취소 수준', 'error' end
    if b >= 0.03 then return '면허 정지 수준', 'error' end
    if b > 0 then return '단속 기준 미만', 'primary' end
    return '음주 감지 안 됨', 'success'
end

local measuring = {}   -- [경찰] = 대상

local function nameOf(P)
    local ci = P and P.PlayerData.charinfo or {}
    local n = (ci.lastname or '') .. (ci.firstname or '')
    return n ~= '' and n or '시민'
end

local function canMeasure(src, target)
    local P, T = QBCore.Functions.GetPlayer(src), target and QBCore.Functions.GetPlayer(target)
    if not onDutyPolice(P) or not T or target == src then return end
    if not exports['qb-inventory']:HasItem(src, Config.BreathItem, 1) then return end
    local a, b = GetEntityCoords(GetPlayerPed(src)), GetEntityCoords(GetPlayerPed(target))
    if #(a - b) > Config.BreathRange + 1.5 then
        TriggerClientEvent('QBCore:Notify', src, '측정할 사람이 너무 멀어요.', 'error')
        return
    end
    return P, T
end

-- 측정 시작: 경찰 · 대상 둘 다 측정기 화면이 떠요
RegisterNetEvent('bnd_drunk:server:measureStart', function(target)
    local src = source
    target = tonumber(target)
    local P, T = canMeasure(src, target)
    if not P then return end
    measuring[src] = target
    local d = { phase = 'blow', seconds = Config.BreathSeconds, subject = nameOf(T), officer = nameOf(P) }
    d.me = 'officer' TriggerClientEvent('bnd_drunk:client:breathUI', src, d)
    TriggerClientEvent('bnd_drunk:client:breathUI', target, { phase = 'blow', seconds = Config.BreathSeconds, subject = d.subject, officer = d.officer, me = 'subject' })
end)

RegisterNetEvent('bnd_drunk:server:measureCancel', function()
    local src = source
    local t = measuring[src]
    measuring[src] = nil
    TriggerClientEvent('bnd_drunk:client:breathUI', src, { phase = 'cancel' })
    if t then TriggerClientEvent('bnd_drunk:client:breathUI', t, { phase = 'cancel' }) end
end)

RegisterNetEvent('bnd_drunk:server:measure', function(target)
    local src = source
    target = tonumber(target)
    if measuring[src] and measuring[src] ~= target then return end
    measuring[src] = nil
    local P, T = canMeasure(src, target)
    if not P then
        TriggerClientEvent('bnd_drunk:client:breathUI', src, { phase = 'cancel' })
        if target then TriggerClientEvent('bnd_drunk:client:breathUI', target, { phase = 'cancel' }) end
        return
    end
    local bac = math.floor(bacOf(target) * 1000 + 0.5) / 1000
    local txt, kind = verdict(bac)
    local d = { phase = 'result', bac = bac, verdict = txt, kind = kind, subject = nameOf(T), officer = nameOf(P) }
    d.me = 'officer' TriggerClientEvent('bnd_drunk:client:breathUI', src, d)
    TriggerClientEvent('bnd_drunk:client:breathUI', target, { phase = 'result', bac = bac, verdict = txt, kind = kind, subject = d.subject, officer = d.officer, me = 'subject' })
end)

AddEventHandler('playerDropped', function() measuring[source] = nil end)

-- 음주운전 신고
RegisterNetEvent('bnd_drunk:server:report', function(info)
    local src = source
    local t = os.time()
    if lastAlert[src] and t - lastAlert[src] < Config.AlertCooldown then return end
    if bacOf(src) < Config.DriveLimit then return end
    local ped = GetPlayerPed(src)
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then return end
    lastAlert[src] = t
    local c = GetEntityCoords(ped)
    info = type(info) == 'table' and info or {}
    local plate = tostring(GetVehicleNumberPlateText(veh) or ''):gsub('%s+', '')
    local hint = #plate > 2 and (plate:sub(1, 2) .. string.rep('*', #plate - 2)) or '확인 안 됨'
    local data = {
        x = c.x + math.random(-60, 60), y = c.y + math.random(-60, 60), z = c.z,
        street = tostring(info.street or ''):sub(1, 60), car = tostring(info.car or ''):sub(1, 40), color = tostring(info.color or ''):sub(1, 20), plate = hint,
    }
    -- bnd_police 가 있으면 지도 아이콘이 운전자를 따라다녀요 (차에서 내리면 사람을 따라가요)
    if GetResourceState('bnd_police') == 'started' then
        local ok = pcall(function()
            exports.bnd_police:TrackSuspect(src, '음주운전 의심', ('%s %s · 번호판 %s'):format(data.color, data.car, data.plate), Config.AlertBlipSeconds)
        end)
        if ok then return end
    end
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if onDutyPolice(OP) then TriggerClientEvent('bnd_drunk:client:alert', osrc, data) end
    end
end)

AddEventHandler('playerDropped', function() lastAlert[source] = nil end)

--------------------------------------------------------------------------------
-- 스트레스 풀기: 가만히 쉬기 · 술 (서버가 간격과 조건을 확인해요)
--------------------------------------------------------------------------------
local Calm = {}   -- [src] = { rest = 시각, restPos = 좌표, drink = 시각, drinkBac = 취기 }

local function relieve(src, P, amount)
    local cur = tonumber(P.PlayerData.metadata.stress) or 0
    if cur <= 0 then return 0 end
    local new = math.max(0, cur - amount)
    P.Functions.SetMetaData('stress', new)
    TriggerClientEvent('hud:client:UpdateStress', src, new)
    return cur - new
end

RegisterNetEvent('bnd_drunk:server:calm', function(kind)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local t = os.time()
    Calm[src] = Calm[src] or {}
    local c = Calm[src]
    local ped = GetPlayerPed(src)

    if kind == 'rest' then
        if t - (c.rest or 0) < Config.RestSeconds - 2 then return end
        if GetVehiclePedIsIn(ped, false) ~= 0 then return end
        local pos = GetEntityCoords(ped)
        -- 지난번 쉬기와 이어지면 그 자리에 그대로 있어야 해요
        if c.restPos and t - c.rest <= Config.RestSeconds + 5 and #(pos - c.restPos) > 3.0 then
            c.rest, c.restPos = t, pos
            return
        end
        c.rest, c.restPos = t, pos
        relieve(src, P, Config.RestStress)
    elseif kind == 'drink' then
        local b = bacOf(src)
        if t - (c.drink or 0) < 5 then return end
        -- 정말 마셔서 취기가 올랐을 때만 (지난번 취기에서 그동안 깬 만큼을 빼고 비교)
        local expected = math.max(0, (c.drinkBac or 0) - (t - (c.drink or t)) / 60 * Config.SoberPerMinute)
        if b < expected + 0.01 then return end
        c.drink, c.drinkBac = t, b
        if b > Config.DrinkStressCap then
            return TriggerClientEvent('QBCore:Notify', src, '이미 많이 취해서 더 마셔도 스트레스는 안 풀려요.', 'error', 4000)
        end
        if relieve(src, P, Config.DrinkStress) > 0 then
            TriggerClientEvent('QBCore:Notify', src, '술 한 잔에 스트레스가 조금 풀려요.', 'success', 3000)
        end
    end
end)

AddEventHandler('playerDropped', function() Calm[source] = nil end)
