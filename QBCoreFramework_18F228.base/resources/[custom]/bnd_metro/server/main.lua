local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local Drivers = {}   -- [src] = { net, next, dir, last, lastPay, stops, earned }
local N = #Config.Stops

local function notify(src, msg, t, len) TriggerClientEvent('QBCore:Notify', src, msg, t or 'primary', len or 5000) end

local function commas(n)
    local s = tostring(math.floor(n))
    local r = s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    if r:sub(1, 1) == ',' then r = r:sub(2) end
    return r
end

local function wrap(i)
    return ((i - 1) % N) + 1
end

local function dist(src, v)
    local c = GetEntityCoords(GetPlayerPed(src))
    local dx, dy, dz = c.x - v.x, c.y - v.y, c.z - v.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function canDrive(P)
    local job = P.PlayerData.job or {}
    if job.name ~= Config.Job then return false, '교통정비공사 직원만 지하철을 운행할 수 있어요.' end
    if (tonumber(job.grade and job.grade.level) or 0) < Config.MinGrade then return false, '아직 운행할 수 있는 등급이 아니에요.' end
    if Config.NeedDuty and not job.onduty then return false, '출근한 다음 운행할 수 있어요.' end
    return true
end

local function countDrivers()
    local n = 0
    for _ in pairs(Drivers) do n = n + 1 end
    return n
end

local function broadcast()
    TriggerClientEvent('bnd_metro:client:drivers', -1, countDrivers())
end

-- 운행표 (왼쪽 패널) 에 보낼 내용
local function meter(src)
    local d = Drivers[src]
    if not d then return end
    TriggerClientEvent('bnd_metro:client:meter', src, {
        stops = d.stops, earned = d.earned, fares = d.fares, riders = d.riders, fines = d.fines, fineCount = d.fineCount,
        maxFines = Config.Rules.MaxFines, startT = d.startT, now = os.time(), log = d.log,
    })
end

local function addLog(d, text, amount)
    table.insert(d.log, 1, { t = text, a = amount })
    while #d.log > 5 do table.remove(d.log) end
end

local function stopDriving(src, msg)
    local d = Drivers[src]
    if not d then return end
    Drivers[src] = nil
    broadcast()
    if msg then
        notify(src, msg, 'primary', 8000)
    end
end

--------------------------------------------------------------------------------
-- 기관사
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_metro:server:start', function(depotIdx)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local depot = Config.Depots[tonumber(depotIdx) or 0]
    if not P or not depot then return end
    if Drivers[src] then return notify(src, '이미 운행 중이에요.', 'error') end
    local ok, why = canDrive(P)
    if not ok then return notify(src, why, 'error') end
    if dist(src, depot.c) > 6.0 then return notify(src, '승무원실에서 시작할 수 있어요.', 'error') end
    Drivers[src] = { next = wrap(depot.stop + 1), dir = 1, last = depot.stop, lastPay = 0, stops = 0, earned = 0,
        fares = 0, riders = 0, fines = 0, fineCount = 0, warned = false, cool = {}, log = {}, startT = os.time() }
    addLog(Drivers[src], depot.label .. ' 에서 출발', 0)
    broadcast()
    meter(src)
    TriggerClientEvent('bnd_metro:client:begin', src, depot.stop, Drivers[src].next)
end)

RegisterNetEvent('bnd_metro:server:spawned', function(netId)
    local src = source
    local d = Drivers[src]
    if not d then return end
    d.net = tonumber(netId)
    local veh = NetworkGetEntityFromNetworkId(d.net or 0)
    if veh and veh ~= 0 and DoesEntityExist(veh) then
        Entity(veh).state:set('bndMetroDriver', src, true)
    end
end)

-- 반대 방향으로 가고 있을 때 (선로 방향이 생각과 다르면 게임에서 알려 줘요)
RegisterNetEvent('bnd_metro:server:flip', function()
    local src = source
    local d = Drivers[src]
    if not d then return end
    d.dir = -d.dir
    d.next = wrap(d.last + d.dir)
    TriggerClientEvent('bnd_metro:client:next', src, d.next)
end)

RegisterNetEvent('bnd_metro:server:arrive', function(stopIdx, riders)
    local src = source
    local d = Drivers[src]
    local P = QBCore.Functions.GetPlayer(src)
    if not d or not P then return end
    stopIdx = tonumber(stopIdx)
    if stopIdx ~= d.next then return end
    local stop = Config.Stops[stopIdx]
    local far = dist(src, stop.c)
    if far > Config.StopRange + 6.0 then return notify(src, '정차 위치에서 너무 멀어요.', 'error') end
    local now = os.time()
    local pay = 0
    if now - d.lastPay >= Config.MinStopGap then
        pay = Config.PayPerStop
        if far <= Config.PerfectRange + 2.0 then pay = pay + Config.PerfectBonus end
        d.lastPay = now
    end
    d.last = stopIdx
    d.next = wrap(stopIdx + d.dir)
    d.stops = d.stops + 1
    if pay > 0 then
        P.Functions.AddMoney('bank', pay, 'bnd-metro-stop')
        d.earned = d.earned + pay
        addLog(d, stop.name .. (pay > Config.PayPerStop and ' 정차 (정확!)' or ' 정차'), pay)
        -- 타고 있는 승객 1명당 더 (접속한 사람 수보다 많을 수 없어요)
        local n = math.max(0, math.min(math.floor(tonumber(riders) or 0), #GetPlayers() - 1))
        if n > 0 and (Config.CarryBonus or 0) > 0 then
            local bonus = n * Config.CarryBonus
            P.Functions.AddMoney('bank', bonus, 'bnd-metro-carry')
            d.earned = d.earned + bonus
            addLog(d, ('승객 %d명 수송'):format(n), bonus)
        end
    else
        addLog(d, stop.name .. ' 정차 (너무 빨라서 돈 없음)', 0)
    end
    TriggerClientEvent('bnd_metro:client:next', src, d.next)
    meter(src)
end)

RegisterNetEvent('bnd_metro:server:finish', function()
    local src = source
    local d = Drivers[src]
    if not d then return end
    stopDriving(src, ('운행 끝! 역 %d곳 · 번 돈 %s원 · 벌금 %s원 · 남은 돈 %s원'):format(d.stops, commas(d.earned), commas(d.fines), commas(d.earned - d.fines)))
end)

-- 운행 규칙 위반 (게임에서 알려 줘요) → 벌금
local COOL = { speed = 15, hitPed = 8, hitCar = 8, skip = 5 }
RegisterNetEvent('bnd_metro:server:violation', function(kind, info)
    local src = source
    local d = Drivers[src]
    local P = QBCore.Functions.GetPlayer(src)
    if not d or not P or not COOL[kind] then return end
    local now = os.time()
    if (d.cool[kind] or 0) > now then return end
    d.cool[kind] = now + COOL[kind]
    info = type(info) == 'table' and info or {}
    local R = Config.Rules
    local fine, label = 0, ''
    if kind == 'speed' then
        local sp, lim = math.floor(tonumber(info.speed) or 0), math.floor(tonumber(info.limit) or R.SpeedLimit)
        if sp <= lim + R.Tolerance then return end
        if R.WarnFirst and not d.warned then
            d.warned = true
            addLog(d, ('과속 경고 %d/%d km/h'):format(sp, lim), 0)
            notify(src, ('과속 경고! 제한 %dkm/h · 다음부터는 벌금이에요.'):format(lim), 'error', 7000)
            return meter(src)
        end
        fine = R.SpeedFine + math.floor((sp - lim) / 10) * R.SpeedFinePer10
        label = ('과속 %d/%d km/h'):format(sp, lim)
    elseif kind == 'hitPed' then
        fine, label = R.HitPedFine, '사람과 충돌'
    elseif kind == 'hitCar' then
        fine, label = R.HitCarFine, '차와 충돌'
    elseif kind == 'skip' then
        local stop = tonumber(info.stop)
        if stop ~= d.next then return end
        fine, label = R.SkipFine, Config.Stops[stop].name .. ' 무정차 통과'
        d.last = stop
        d.next = wrap(stop + d.dir)
        TriggerClientEvent('bnd_metro:client:next', src, d.next)
    end
    if fine <= 0 then return end
    P.Functions.RemoveMoney('bank', fine, 'bnd-metro-fine')     -- 통장은 모자라면 마이너스가 돼요
    d.fines = d.fines + fine
    d.fineCount = d.fineCount + 1
    addLog(d, label, -fine)
    notify(src, ('벌금 %s원 · %s (%d/%d)'):format(commas(fine), label, d.fineCount, R.MaxFines), 'error', 7000)
    meter(src)
    if d.fineCount >= R.MaxFines then
        stopDriving(src, ('벌금이 %d번 쌓여서 운행이 정지됐어요. 벌금 합계 %s원'):format(d.fineCount, commas(d.fines)))
        TriggerClientEvent('bnd_metro:client:forceEnd', src)
    end
end)

AddEventHandler('playerDropped', function()
    stopDriving(source)
end)

-- 퇴근하거나 직업이 바뀌면 운행도 끝
AddEventHandler('QBCore:Server:OnJobUpdate', function(src, job)
    if Drivers[src] and (job.name ~= Config.Job or (Config.NeedDuty and not job.onduty)) then
        stopDriving(src, '근무가 끝나서 운행을 멈췄어요.')
        TriggerClientEvent('bnd_metro:client:forceEnd', src)
    end
end)

--------------------------------------------------------------------------------
-- 승객
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_metro:server:fare', function(src, cb, netId)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return cb(false) end
    local near = false
    for _, s in ipairs(Config.Stops) do
        if dist(src, s.c) < 45.0 then near = true break end
    end
    if not near then return cb(false, '지하철역에서만 탈 수 있어요.') end
    local paid = P.Functions.RemoveMoney('cash', Config.Fare, 'bnd-metro-fare') or P.Functions.RemoveMoney('bank', Config.Fare, 'bnd-metro-fare')
    if not paid then return cb(false, ('요금 %s원이 모자라요.'):format(commas(Config.Fare))) end
    -- 기관사가 운전하는 열차면 요금 일부를 기관사에게
    netId = tonumber(netId) or 0
    for dsrc, d in pairs(Drivers) do
        if d.net and d.net == netId and dsrc ~= src then
            local DP = QBCore.Functions.GetPlayer(dsrc)
            local share = math.floor(Config.Fare * Config.FareToDriver) + (Config.RiderBonus or 0)
            if DP and share > 0 then
                DP.Functions.AddMoney('bank', share, 'bnd-metro-fare-share')
                d.earned = d.earned + share
                d.fares = d.fares + share
                d.riders = d.riders + 1
                addLog(d, '승객 탑승 (요금 + 보너스)', share)
                meter(dsrc)
            end
            break
        end
    end
    cb(true)
end)

AddEventHandler('QBCore:Server:PlayerLoaded', function(P)
    TriggerClientEvent('bnd_metro:client:drivers', P.PlayerData.source, countDrivers())
end)

exports('DriverCount', countDrivers)

--------------------------------------------------------------------------------
-- 자동 운행 열차 (시간표)
--------------------------------------------------------------------------------
local Auto = {}      -- [id] = { at, target, phase = 'dwell' | 'hold' | 'run', untilT, depart, net, spawning }
local Clock = os.time
local SegTime = {}       -- [역 번호] = 그 역에서 다음 역까지 걸린 시간 (초, 실제 운행으로 배워요)

local function segTime(i)
    if SegTime[i] then return SegTime[i] end
    local a, b = Config.Stops[i].c, Config.Stops[wrap(i + 1)].c
    local dx, dy = a.x - b.x, a.y - b.y
    local straight = math.sqrt(dx * dx + dy * dy)
    if straight < 150.0 then straight = 900.0 end   -- 반대편 선로로 돌아가는 구간 (실제로는 훨씬 길어요)
    return math.floor(straight * 1.3 / (Config.Auto.Speed / 3.6)) + 15
end

-- 그 역에 다른 열차가 있거나 그 역으로 가는 중인지
local function occupied(stop, exceptId)
    for id, t in pairs(Auto) do
        if id ~= exceptId then
            if t.phase == 'run' and t.target == stop then return true end
            if t.phase ~= 'run' and t.at == stop then return true end
        end
    end
    for _, d in pairs(Drivers) do
        if d.next == stop or d.last == stop then return true end
    end
    return false
end

local function entityOf(t)
    if not t.net then return nil end
    local e = NetworkGetEntityFromNetworkId(t.net)
    if e and e ~= 0 and DoesEntityExist(e) then return e end
    return nil
end

local function pushState(id)
    local t = Auto[id]
    local e = entityOf(t)
    if not e then return end
    local st = Entity(e).state
    st:set('bndMetroAuto', id, true)
    st:set('bndMetroPhase', t.phase, true)
    st:set('bndMetroTarget', t.target, true)
    st:set('bndMetroDepart', t.depart or 0, true)
    st:set('bndMetroOpen', t.phase ~= 'run', true)
end

local function publishOcc()
    local occ = {}
    for i = 1, N do if occupied(i, nil) then occ[#occ + 1] = i end end
    GlobalState.bndMetroOcc = occ
end

local function initAuto()
    if not Config.Auto or not Config.Auto.Enabled then return end
    for i, stop in ipairs(Config.Auto.Start) do
        Auto[i] = { at = stop, target = wrap(stop + 1), phase = 'dwell', untilT = Clock() + Config.Auto.Dwell }
    end
end

local function pickSpawner(pos)
    local best, bd
    for _, sid in ipairs(GetPlayers()) do
        local s = tonumber(sid)
        local P = QBCore.Functions.GetPlayer(s)
        if P then
            local d = dist(s, pos)
            if not bd or d < bd then best, bd = s, d end
        end
    end
    return best
end

-- 열차 하나 치우기 (그 열차를 가진 사람 게임에서 뒤 칸까지 지워요 · 서버에서도 한 번 더)
local function removeTrain(t)
    if t.net then
        TriggerClientEvent('bnd_metro:client:removeAuto', -1, t.net)
        local net = t.net
        SetTimeout(1500, function()
            local e = NetworkGetEntityFromNetworkId(net)
            if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
        end)
    end
    t.net, t.spawning = nil, nil
end

-- 배치 초기화: 자동 열차를 모두 치우고 처음 역(Config.Auto.Start)에 다시 놓아요
function MetroReset(why)
    for _, t in pairs(Auto) do removeTrain(t) end
    for k in pairs(Auto) do Auto[k] = nil end
    for k in pairs(SegTime) do SegTime[k] = nil end
    TriggerClientEvent('bnd_metro:client:cleanupAuto', -1)
    SetTimeout(2500, initAuto)
    print(('[bnd_metro] 자동 열차 배치 초기화 (%s)'):format(why or '?'))
end

local function tick()
    local now = Clock()
    for id, t in pairs(Auto) do
        local e = entityOf(t)
        -- 안전장치: 달리기 시작한 지 너무 오래됐는데 다음 역에 못 섰으면 (역을 지나쳤거나 선로에 걸림)
        --   → 그 열차를 치우고 다음 역에 다시 놓아요 (다른 열차들이 계속 기다리며 멈추지 않게)
        if e and t.phase == 'run' and t.depart and now - t.depart > math.max(segTime(t.at) * 3, 180) then
            print(('[bnd_metro] 자동 열차 %d 이 %d번 역에 못 서서 다시 놓아요'):format(id, t.target))
            removeTrain(t)
            t.at, t.target, t.phase, t.depart = t.target, wrap(t.target + 1), 'dwell', nil
            e = nil
        end
        if not e then
            t.net = nil
            if not t.spawning or now - t.spawning > 15 then
                local who = pickSpawner(Config.Stops[t.at].c)
                if who then
                    t.spawning = now
                    t.phase, t.target, t.untilT = 'dwell', wrap(t.at + 1), now + Config.Auto.Dwell
                    TriggerClientEvent('bnd_metro:client:spawnAuto', who, id, t.at, wrap(t.at + 1), wrap(t.at - 1))
                end
            end
        elseif t.phase == 'dwell' or t.phase == 'hold' then
            if now >= (t.untilT or 0) then
                if occupied(t.target, id) then
                    if t.phase ~= 'hold' then t.phase = 'hold' pushState(id) end
                else
                    t.phase = 'run'
                    t.depart = now
                    pushState(id)
                end
            end
        end
    end
    publishOcc()
end

CreateThread(function()
    Wait(5000)
    initAuto()
    while true do
        tick()
        Wait(1000)
    end
end)

RegisterNetEvent('bnd_metro:server:autoSpawned', function(id, netId)
    local t = Auto[tonumber(id) or 0]
    if not t then return end
    t.net = tonumber(netId)
    t.spawning = nil
    pushState(tonumber(id))
end)

RegisterNetEvent('bnd_metro:server:autoArrive', function(id, stop)
    id, stop = tonumber(id), tonumber(stop)
    local t = Auto[id or 0]
    if not t or t.phase ~= 'run' or t.target ~= stop then return end
    local e = entityOf(t)
    if e then
        local c = GetEntityCoords(e)
        local s = Config.Stops[stop].c
        local dx, dy = c.x - s.x, c.y - s.y
        if math.sqrt(dx * dx + dy * dy) > 60.0 then return end
    end
    if t.depart then
        local took = Clock() - t.depart
        if took > 5 and took < 600 then
            local from = wrap(stop - 1)
            SegTime[from] = SegTime[from] and math.floor(SegTime[from] * 0.6 + took * 0.4) or took
        end
    end
    t.at = stop
    t.target = wrap(stop + 1)
    t.phase = 'dwell'
    t.untilT = Clock() + Config.Auto.Dwell
    pushState(id)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, t in pairs(Auto) do
        local e = entityOf(t)
        if e then DeleteEntity(e) end
    end
end)

exports('AutoState', function() return Auto end)
exports('Reset', function() MetroReset('export') end)

-- 관리자: 지하철 배치 초기화 (/지하철초기화 · /metroreset · /dev 월드 탭 버튼)
for _, name in ipairs({ '지하철초기화', 'metroreset' }) do
    QBCore.Commands.Add(name, '지하철 자동 열차 배치 초기화 (관리자)', {}, false, function(src)
        MetroReset(GetPlayerName(src) or 'admin')
        TriggerClientEvent('QBCore:Notify', src, '지하철 배치를 초기화했어요. 몇 초 뒤 처음 역들에 열차가 다시 놓여요.', 'success', 7000)
    end, 'admin')
end

--------------------------------------------------------------------------------
-- 휴대폰 지하철 앱: 노선도 · 도착 예정
--------------------------------------------------------------------------------
local HALF = math.floor(N / 2)

-- 열차 하나가 stop 번 정차 위치에 닿기까지 남은 초 (지금 서 있으면 0)
local function etaTo(t, stop, now)
    local at, sec
    if t.phase == 'run' then
        local passed = now - (t.depart or now)
        sec = math.max(5, segTime(t.at) - passed)
        at = t.target
        if at == stop then return sec end
        sec = sec + Config.Auto.Dwell
    else
        if t.at == stop then return 0 end
        sec = math.max(0, (t.untilT or now) - now)
        at = t.at
        sec = sec + segTime(at)
        at = wrap(at + 1)
        if at == stop then return sec end
        sec = sec + Config.Auto.Dwell
    end
    for _ = 1, N do
        sec = sec + segTime(at)
        at = wrap(at + 1)
        if at == stop then return sec end
        sec = sec + Config.Auto.Dwell
    end
    return nil
end

local function trainsList()
    local list = {}
    for _, t in pairs(Auto) do list[#list + 1] = t end
    for dsrc, d in pairs(Drivers) do
        list[#list + 1] = { phase = 'run', at = d.last, target = d.next, depart = Clock() - 30, driver = true, src = dsrc }
    end
    return list
end

local function stationsInfo()
    local out = {}
    for i = 1, HALF do
        local s = Config.Stops[i]
        out[#out + 1] = { name = s.name, x = s.c.x, y = s.c.y }
    end
    return out
end

-- 역 이름으로 양쪽 방향 다음 열차 두 대씩
local function arrivals(name)
    local now = Clock()
    local res = { name = name, up = {}, down = {} }
    for i, s in ipairs(Config.Stops) do
        if s.name == name then
            local key = (i <= HALF) and 'up' or 'down'
            local times = {}
            for _, t in ipairs(trainsList()) do
                local e = etaTo(t, i, now)
                if e then times[#times + 1] = { sec = e, driver = t.driver or false } end
            end
            table.sort(times, function(a, b) return a.sec < b.sec end)
            res[key] = { times[1], times[2] }
            res[key .. 'Stop'] = i
        end
    end
    return res
end

-- 노선도에 그릴 열차 위치 (정방향 1~HALF 기준 위치, 0.0~HALF-1 사이 실수)
local function trainDots()
    local now = Clock()
    local dots = {}
    for _, t in ipairs(trainsList()) do
        local idx, dir
        local function pos(i) if i <= HALF then return i - 1, 'up' end return N - i, 'down' end
        if t.phase == 'run' then
            local a, da = pos(t.at)
            local b = pos(t.target)
            local f = math.min(0.95, math.max(0.05, (now - (t.depart or now)) / math.max(1, segTime(t.at))))
            idx = a + (b - a) * f
            dir = da
            if t.at == HALF or t.at == N then idx = a end   -- 끝에서 돌아가는 구간
        else
            idx, dir = pos(t.at)
        end
        dots[#dots + 1] = { idx = idx, dir = dir, stopped = t.phase ~= 'run', driver = t.driver or false, src = t.src,
            from = Config.Stops[t.at] and Config.Stops[t.at].name or '', to = Config.Stops[t.target] and Config.Stops[t.target].name or '' }
    end
    return dots
end

exports('Stations', function()
    return { ok = true, stations = stationsInfo(), fare = Config.Fare, upLabel = Config.Stops[HALF].name .. ' 방면', downLabel = Config.Stops[1].name .. ' 방면', trains = trainDots() }
end)
exports('Arrivals', function(name)
    local r = arrivals(tostring(name or ''))
    r.ok = true
    r.trains = trainDots()
    return r
end)

-- 운행표 노선도: 열차 위치 (내 열차 표시)
QBCore.Functions.CreateCallback('bnd_metro:server:dots', function(src, cb)
    local dots = trainDots()
    for _, d in ipairs(dots) do d.me = (d.src == src) d.src = nil end
    cb({ stations = stationsInfo(), trains = dots })
end)
