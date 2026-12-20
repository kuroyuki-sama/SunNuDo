local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local Down = {}        -- [src] = { at, lastCall }
local Debuff = {}      -- [citizenid] = 끝나는 시각

local function notify(src, m, t, len) TriggerClientEvent('QBCore:Notify', src, m, t or 'primary', len or 6000) end
local function commas(n)
    local s = tostring(math.floor(n))
    local r = s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    if r:sub(1, 1) == ',' then r = r:sub(2) end
    return r
end
local function nameOf(P) local c = P.PlayerData.charinfo or {} return (c.lastname or '') .. (c.firstname or '') end

local function isEms(P)
    local j = P.PlayerData.job or {}
    return j.name == Config.EmsJob and j.onduty
end
local function isPandora(P)
    local g = P.PlayerData.gang or {}
    return g.name == Config.PandoraGang
end

local function online(check)
    local list = {}
    for src, P in pairs(QBCore.Functions.GetQBPlayers()) do if check(P) then list[#list + 1] = src end end
    return list
end

local function state(src)
    local d = Down[src]
    if not d then return nil end
    local P = QBCore.Functions.GetPlayer(src)
    local sr = Config.EmsSelfRevive or {}
    return { elapsed = os.time() - d.at, ems = #online(isEms) > 0, selfEms = sr.Enabled ~= false and P ~= nil and isEms(P) or false, pandora = #online(isPandora) > 0, callLeft = math.max(0, (d.lastCall or 0) + Config.CallCooldown - os.time()) }
end

local function push(src) TriggerClientEvent('bnd_death:client:state', src, state(src)) end

--------------------------------------------------------------------------------
-- 기절
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_death:server:down', function()
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    if not Down[src] then
        local at = tonumber(P.PlayerData.metadata.bnd_down_at)
        if not (P.PlayerData.metadata.isdead and at) then at = os.time() end
        Down[src] = { at = at }
        P.Functions.SetMetaData('isdead', true)
        P.Functions.SetMetaData('bnd_down_at', at)
        TriggerEvent('bnd_death:server:downed', src)   -- 다른 모드가 기절을 알 수 있게 (예: 밀수 작전 공용 목숨)
    end
    push(src)
end)

RegisterNetEvent('bnd_death:server:refresh', function() push(source) end)

-- 사람을 죽이면 평판 하락 (bnd_underground Config.RepStep.Kill) · 근무 중 경찰 · EMS 는 빼요
local KillSeen = {}
RegisterNetEvent('bnd_death:server:killedBy', function(killer)
    local src = source
    killer = tonumber(killer)
    if not killer or killer == src or not GetPlayerName(killer) then return end
    local t = os.time()
    if KillSeen[src] and t - KillSeen[src] < 10 then return end   -- 한 번 쓰러질 때 한 번만
    KillSeen[src] = t
    local K = QBCore.Functions.GetPlayer(killer)
    if not K then return end
    local job = K.PlayerData.job or {}
    if job.onduty and (job.type == 'leo' or job.name == 'police' or job.name == 'ambulance' or job.type == 'ems') then return end
    if #(GetEntityCoords(GetPlayerPed(killer)) - GetEntityCoords(GetPlayerPed(src))) > 300.0 then return end
    if GetResourceState('bnd_underground') ~= 'started' then return end
    pcall(function() exports['bnd_underground']:RepDrop(killer, 'kill') end)   -- 알림은 '평판이 소폭 하락했습니다' (bnd_underground)
end)
AddEventHandler('playerDropped', function() KillSeen[source] = nil end)

local function revive(src, how)
    local P = QBCore.Functions.GetPlayer(src)
    Down[src] = nil
    if P then
        P.Functions.SetMetaData('isdead', false)
        P.Functions.SetMetaData('inlaststand', false)
        P.Functions.SetMetaData('bnd_down_at', nil)
    end
    TriggerClientEvent('bnd_death:client:revive', src, how)
    TriggerClientEvent('bnd_death:client:callClear', -1, src)
end

-- 호출 (EMS / 판도라)
RegisterNetEvent('bnd_death:server:call', function(kind)
    local src = source
    local d = Down[src]
    local P = QBCore.Functions.GetPlayer(src)
    if not d or not P then return end
    if (d.lastCall or 0) + Config.CallCooldown > os.time() then return notify(src, '조금 뒤에 다시 호출할 수 있어요.', 'error') end
    local targets = kind == 'pandora' and online(isPandora) or online(isEms)
    if #targets == 0 then return notify(src, kind == 'pandora' and '접속한 판도라 연구소 사람이 없어요.' or '근무 중인 EMS 가 없어요.', 'error') end
    d.lastCall = os.time()
    local c = GetEntityCoords(GetPlayerPed(src))
    local zone = ''
    if GetResourceState('bnd_zones') == 'started' then pcall(function() zone = exports['bnd_zones']:GetZoneName(c.x, c.y) or '' end) end
    for _, t in ipairs(targets) do
        TriggerClientEvent('bnd_death:client:call', t, { id = src, name = nameOf(P), x = c.x, y = c.y, z = c.z, zone = zone, kind = kind })
    end
    notify(src, (kind == 'pandora' and '판도라 연구소' or 'EMS') .. ' 에 구조 요청을 보냈어요. (' .. #targets .. '명)', 'success')
    push(src)
end)

-- EMS 자가 회복 (출근 중 EMS · 기절하고 Config.EmsSelfRevive.After 초 뒤)
RegisterNetEvent('bnd_death:server:selfRevive', function()
    local src = source
    local d = Down[src]
    local P = QBCore.Functions.GetPlayer(src)
    local sr = Config.EmsSelfRevive or {}
    if not d or not P or sr.Enabled == false then return end
    if not isEms(P) then return notify(src, 'EMS 로 출근 중일 때만 자가 회복을 할 수 있어요.', 'error') end
    if os.time() - d.at < (sr.After or 120) then return notify(src, '아직 자가 회복을 할 수 없어요.', 'error') end
    revive(src, { by = '자가 회복' })
end)

-- 소생 포기 / 병원에서 깨어나기
RegisterNetEvent('bnd_death:server:respawn', function()
    local src = source
    local d = Down[src]
    local P = QBCore.Functions.GetPlayer(src)
    if not d or not P then return end
    local el = os.time() - d.at
    if el < Config.GiveUpAfter then return notify(src, '아직 소생 포기를 할 수 없어요.', 'error') end
    local debuff = el < Config.RespawnAfter
    local fee = Config.HospitalFee
    if fee > 0 then
        if not P.Functions.RemoveMoney('bank', fee, 'bnd-hospital') and not P.Functions.RemoveMoney('cash', fee, 'bnd-hospital') then fee = 0 end
    end
    local c = GetEntityCoords(GetPlayerPed(src))
    local best, bd
    for _, h in ipairs(Config.Hospitals) do
        local dx, dy = c.x - h.c.x, c.y - h.c.y
        local dd = dx * dx + dy * dy
        if not bd or dd < bd then best, bd = h, dd end
    end
    if debuff then Debuff[P.PlayerData.citizenid] = os.time() + Config.Debuff.Minutes * 60 end
    revive(src, { hospital = { x = best.c.x, y = best.c.y, z = best.c.z, w = best.c.w }, name = best.name, debuff = debuff and Config.Debuff.Minutes * 60 or 0, fee = fee })
end)

-- EMS · 판도라가 살리기
QBCore.Functions.CreateCallback('bnd_death:server:canRevive', function(src, cb, target)
    local P = QBCore.Functions.GetPlayer(src)
    cb(P and (isEms(P) or isPandora(P)) and Down[tonumber(target) or -1] ~= nil)
end)

RegisterNetEvent('bnd_death:server:revive', function(target)
    local src = source
    target = tonumber(target)
    local P = QBCore.Functions.GetPlayer(src)
    if not P or not target or not Down[target] then return end
    if not (isEms(P) or isPandora(P)) then return notify(src, 'EMS 나 판도라 연구소만 살릴 수 있어요.', 'error') end
    local a, b = GetEntityCoords(GetPlayerPed(src)), GetEntityCoords(GetPlayerPed(target))
    if #(a - b) > 4.0 then return notify(src, '너무 멀어요.', 'error') end
    revive(target, { by = nameOf(P) })
    -- 치료비: 살아난 사람 계좌에서 빠져 살린 사람에게 (잔고가 모자라면 마이너스)
    local T = QBCore.Functions.GetPlayer(target)
    if Config.ReviveReward > 0 then
        if T then
            T.Functions.RemoveMoney('bank', Config.ReviveReward, 'bnd-revive-fee')
            notify(target, ('%s 님이 살려 줬어요. 치료비 %s원이 계좌에서 빠졌어요.'):format(nameOf(P), commas(Config.ReviveReward)), 'primary')
        end
        P.Functions.AddMoney('bank', Config.ReviveReward, 'bnd-revive')
    end
    -- EMS MDT 업무 기록 (소생 · 수익)
    if GetResourceState('bnd_phone') == 'started' then
        pcall(function()
            exports.bnd_phone:OrgStat(src, 'ems', 'revives', 1)
            if Config.ReviveReward > 0 then exports.bnd_phone:OrgStat(src, 'ems', 'income', Config.ReviveReward) end
        end)
    end
    notify(src, ('소생 성공! +%s원'):format(commas(Config.ReviveReward)), 'success')
end)

-- 다른 모드 · 관리자 메뉴 호환 (qb-ambulancejob 의 되살리기 이벤트)
RegisterNetEvent('hospital:server:RevivePlayer', function(target)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if P and (isEms(P) or isPandora(P)) and Down[tonumber(target) or -1] then revive(tonumber(target), { by = nameOf(P) }) end
end)

QBCore.Commands.Add('revive', '되살리기 (관리자)', { { name = 'id', help = '플레이어 번호 (비우면 나)' } }, false, function(src, args)
    local t = tonumber(args[1]) or src
    if not QBCore.Functions.GetPlayer(t) then return notify(src, '그 번호의 플레이어가 없어요.', 'error') end
    if Down[t] then revive(t, { by = '관리자' }) else TriggerClientEvent('bnd_death:client:revive', t, { by = '관리자' }) end
    if t ~= src then notify(src, t .. '번을 살렸어요.', 'success') end
end, 'admin')

-- 기존 기절 모드(qb-ambulancejob)가 같이 켜져 있으면 화면이 겹치고 /revive 가 서로 엉켜요 → 끄라고 알려요
CreateThread(function()
    Wait(5000)
    while true do
        if GetResourceState('qb-ambulancejob') == 'started' and GetResourceMetadata('qb-ambulancejob', 'name', 0) ~= 'bnd_death' then
            print('^1[bnd_death] qb-ambulancejob 이 켜져 있어요! 기절 화면이 겹치고 /revive 가 안 돼요. resources\\[qb]\\qb-ambulancejob 폴더를 [off] 로 옮기고 서버를 다시 켜세요.^7')
            for _, id in ipairs(QBCore.Functions.GetPlayers()) do
                if QBCore.Functions.HasPermission(id, 'admin') then
                    notify(id, 'qb-ambulancejob 이 켜져 있어서 기절 화면이 겹쳐요. [off] 로 옮겨 주세요.', 'error')
                end
            end
        end
        Wait(10 * 60 * 1000)
    end
end)

-- EMS 출근 · 퇴근 (병원에서 /duty)
QBCore.Commands.Add('duty', '출근 · 퇴근', {}, false, function(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    P.Functions.SetJobDuty(not P.PlayerData.job.onduty)
    notify(src, P.PlayerData.job.onduty and '출근했어요.' or '퇴근했어요.', 'success')
    TriggerClientEvent('QBCore:Client:SetDuty', src, P.PlayerData.job.onduty)
end)

-- 다시 접속하면 기절 상태 이어서 · 디버프 이어서
AddEventHandler('QBCore:Server:PlayerLoaded', function(P)
    local src = P.PlayerData.source
    if P.PlayerData.metadata.isdead then
        SetTimeout(4000, function() TriggerClientEvent('bnd_death:client:forceDown', src) end)
    end
    local until_ = Debuff[P.PlayerData.citizenid]
    if until_ and until_ > os.time() then
        SetTimeout(4000, function() TriggerClientEvent('bnd_death:client:debuff', src, until_ - os.time()) end)
    end
end)

AddEventHandler('playerDropped', function() Down[source] = nil TriggerClientEvent('bnd_death:client:callClear', -1, source) end)

exports('IsDown', function(src) return Down[src] ~= nil end)
-- 다른 모드가 그 자리에서 살리기: exports.bnd_death:Revive(src, { msg = '...' })
exports('Revive', function(src, how)
    src = tonumber(src)
    if not src or not Down[src] then return false end
    revive(src, how or {})
    return true
end)
