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
    -- 하루 = GTA 하루 (게임 시계 자정에 초기화) · 날씨 · 시간 모드가 꺼져 있으면 현실 날짜
    local okD, gday = pcall(function() return exports['qb-weathersync']:getDay() end)
    local today = okD and gday and ('gta' .. gday) or os.date('%Y-%m-%d')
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

-- 헬스장 운동 자리 확인: 그 자리의 운동 종류가 맞고, 정말 그 자리 가까이에 있는지
local function atStation(src, stat, gi, si)
    local gym = Config.Gyms[tonumber(gi) or 0]
    local st = gym and gym.stations and gym.stations[tonumber(si) or 0]
    local t = st and Config.StationTypes[st.type]
    if not t or t.stat ~= stat then return false end
    local p = GetEntityCoords(GetPlayerPed(src))
    local dx, dy = p.x - st.pos.x, p.y - st.pos.y
    return dx * dx + dy * dy < 3.0 * 3.0
end

RegisterNetEvent('bnd_gym:server:train', function(stat, kind, gi, si, good)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local def = Config.Stats[stat]
    if not P or not def then return end
    if kind == 'station' then
        if not atStation(src, stat, gi, si) then return end
        kind = 'equipment' -- 운동 간격은 기구와 같이 세요
    else
        kind = kind == 'swim' and 'swim' or 'equipment'
    end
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
        return notify(src, ('오늘은 %s 운동을 충분히 했어요. 게임 시계 자정(GTA 하루)에 다시 할 수 있어요. (하루 +%d까지)'):format(def.label, Config.DailyCap), 'error', 7000)
    end
    -- shortcut: 미니게임 성공 여부는 게임에서 보낸 값을 믿어요 (+1 / +2 차이 · 하루 한도가 있어서)
    local gain = kind == 'swim' and (s[stat] < Config.Gain.highFrom and Config.Gain.low or Config.Gain.high)
        or (good == true and Config.Minigame.Good or Config.Minigame.Bad)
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

--------------------------------------------------------------------------------
-- 관리자: 헬스장 자리 저장  /gympoint [헬스장번호] [blip|1~5]
--   blip  : 지도 표시를 지금 자리로
--   1~5   : 그 번호 운동 자리를 지금 자리 · 바라보는 방향으로
--------------------------------------------------------------------------------
QBCore.Commands.Add('gympoint', '헬스장 자리를 내 위치로 저장 (관리자)', {
    { name = '헬스장', help = '헬스장 번호 (번호 없이 쓰면 목록)' },
    { name = '자리', help = 'blip (지도 표시) · 운동 자리 번호' },
}, false, function(src, args)
    local gi, what = tonumber(args[1]), args[2]
    local gym = gi and Config.Gyms[gi]
    local si = tonumber(what or '')
    local st = gym and si and gym.stations and gym.stations[si]
    if not gym or not (what == 'blip' or st) then
        for i, g in ipairs(Config.Gyms) do
            local kinds = {}
            for n, s in ipairs(g.stations or {}) do
                local t = Config.StationTypes[s.type]
                kinds[#kinds + 1] = ('%d %s'):format(n, t and t.label or s.type)
            end
            notify(src, ('%d · %s%s'):format(i, g.label, #kinds > 0 and (' (' .. table.concat(kinds, ', ') .. ')') or ''), 'primary', 10000)
        end
        return notify(src, '예: /gympoint 2 blip · /gympoint 2 1 (운동 자리는 운동할 방향을 보고 서서)', 'primary', 10000)
    end

    local ped = GetPlayerPed(src)
    local p, w = GetEntityCoords(ped), GetEntityHeading(ped)
    local path, val
    if what == 'blip' then
        path, val = ('Gyms.%d.blip'):format(gi), { x = p.x, y = p.y, z = p.z }
    else
        path, val = ('Gyms.%d.stations.%d.pos'):format(gi, si), { x = p.x, y = p.y, z = p.z, w = w }
    end

    local ok = GetResourceState('bnd_dev') == 'started' and pcall(function() return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), path, val) end)
    if not ok then
        -- bnd_dev 가 없으면 이번 서버 켜짐 동안만 바꿔요
        if what == 'blip' then gym.blip = vector3(val.x, val.y, val.z)
        else st.pos = vector4(val.x, val.y, val.z, val.w) end
        TriggerClientEvent('bnd_cfg:set', -1, GetCurrentResourceName(), path, val)
        notify(src, '저장은 안 되고 서버를 끌 때까지만 바뀌어요. (bnd_dev 를 켜 주세요)', 'error')
    end
    local name = what == 'blip' and '지도 표시' or (('%d번 운동 자리'):format(si))
    notify(src, ('%s · %s를 지금 자리로 바꿨어요.'):format(gym.label, name), 'success')
    print(('[bnd_gym] %s 님이 %s = %.2f, %.2f, %.2f, %.1f'):format(GetPlayerName(src), path, val.x, val.y, val.z, val.w or 0))
end, 'admin')
