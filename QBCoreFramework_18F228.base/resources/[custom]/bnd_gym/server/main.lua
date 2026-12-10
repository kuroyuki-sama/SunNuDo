local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local Last = {} -- [citizenid][종류] = 마지막 운동 시각 (기구 / 잠수 따로)

-- 받침에 맞춰 조사 붙이기 ('체력' -> '체력은')
local function josa(word, withFinal, withoutFinal)
    local last = nil
    for _, code in utf8.codes(word) do last = code end
    if last and last >= 0xAC00 and last <= 0xD7A3 and (last - 0xAC00) % 28 ~= 0 then return word .. withFinal end
    return word .. withoutFinal
end

local function notify(src, msg, nType, length)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', length or 5000)
end

local function statsOf(P)
    local s = P.PlayerData.metadata.bnd_gym
    if type(s) ~= 'table' then s = {} end
    for key in pairs(Config.Stats) do s[key] = tonumber(s[key]) or 0 end
    if type(s.gained) ~= 'table' then s.gained = {} end
    local today = os.date('%Y-%m-%d')
    if s.day ~= today then
        s.day = today
        s.gained = {}
    end
    return s
end

local function sendStats(src, s)
    local out = {}
    for key in pairs(Config.Stats) do out[key] = s[key] end
    TriggerClientEvent('bnd_gym:client:stats', src, out)
end

QBCore.Functions.CreateCallback('bnd_gym:server:info', function(source, cb)
    local P = QBCore.Functions.GetPlayer(source)
    local stats = {}
    if P then
        local s = statsOf(P)
        for key in pairs(Config.Stats) do stats[key] = { value = s[key], today = tonumber(s.gained[key]) or 0 } end
    end
    cb({ stats = stats })
end)

RegisterNetEvent('bnd_gym:server:train', function(stat, kind)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local def = Config.Stats[stat]
    if not P or not def then return end
    kind = kind == 'swim' and 'swim' or 'equipment'
    if kind == 'swim' and stat ~= 'lung' then return end

    -- 너무 빠른 반복은 무시 (기구는 운동 시간, 잠수는 잠수 시간 간격)
    local cid = P.PlayerData.citizenid
    Last[cid] = Last[cid] or {}
    local gap = (kind == 'swim') and Config.SwimSeconds or Config.Seconds
    if os.time() - (Last[cid][kind] or 0) < gap - 1 then return end
    Last[cid][kind] = os.time()

    local s = statsOf(P)
    local today = tonumber(s.gained[stat]) or 0
    if s[stat] >= Config.Max then
        return notify(src, ('%s 이미 최고(%d)예요.'):format(josa(def.label, '은', '는'), Config.Max), 'primary')
    end
    if today >= Config.DailyCap then
        P.Functions.SetMetaData('bnd_gym', s)
        return notify(src, ('오늘은 %s 운동을 충분히 했어요. 내일 다시 오세요. (하루 +%d까지)'):format(def.label, Config.DailyCap), 'error', 7000)
    end
    local gain = s[stat] < Config.Gain.highFrom and Config.Gain.low or Config.Gain.high
    gain = math.min(gain, Config.DailyCap - today, Config.Max - s[stat])
    s[stat] = s[stat] + gain
    s.gained[stat] = today + gain
    P.Functions.SetMetaData('bnd_gym', s)
    sendStats(src, s)
    notify(src, ('%s +%d → %d (오늘 %d/%d)'):format(def.label, gain, s[stat], today + gain, Config.DailyCap), 'success', 5000)
end)

RegisterNetEvent('bnd_gym:server:request', function()
    local P = QBCore.Functions.GetPlayer(source)
    if P then sendStats(source, statsOf(P)) end
end)
