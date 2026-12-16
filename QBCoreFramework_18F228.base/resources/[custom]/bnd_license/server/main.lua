local QBCore = exports['qb-core']:GetCoreObject()

-- 금액 읽기 쉽게: 25000원 → 25,000원
local function commas(s)
    return (tostring(s):gsub('(%d+)원', function(n)
        local r = n:reverse():gsub('(%d%d%d)', '%1,'):reverse()
        if r:sub(1, 1) == ',' then r = r:sub(2) end
        return r .. '원'
    end))
end


RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local Sessions = {}  -- [플레이어 번호] = { cid, questions, key, written, practical }
local Cooldown = {}  -- [citizenid] = 다시 볼 수 있는 시각
local Setup = { npc = nil, car = nil, points = {} }

local REASON = {
    penalty = '감점이 너무 많아요',
    destroyed = '시험 차가 망가졌어요',
    time = '제한 시간을 넘겼어요',
    left = '시험 중에 차에서 내렸어요',
    cancel = '시험을 그만뒀어요',
}

--------------------------------------------------------------------------------
-- 도우미
--------------------------------------------------------------------------------
local function notify(src, msg, nType, length)
    msg = commas(msg)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', length or 6000)
end

local function fail(msg) return { ok = false, error = msg } end

local function shuffle(t)
    for i = #t, 2, -1 do
        local j = math.random(i)
        t[i], t[j] = t[j], t[i]
    end
    return t
end

local function charName(P)
    local ci = P.PlayerData.charinfo or {}
    return (ci.lastname or '') .. (ci.firstname or '')
end

do
    local raw = GetResourceKvpString('setup')
    if raw and raw ~= '' then
        local ok, data = pcall(json.decode, raw)
        if ok and type(data) == 'table' then
            Setup = data
            Setup.points = Setup.points or {}
        end
    end
end

local function saveSetup()
    SetResourceKvp('setup', json.encode(Setup))
    TriggerClientEvent('bnd_lic:client:setup', -1, Setup.npc)
end

local function coordsOf(src)
    local ped = GetPlayerPed(src)
    local c = GetEntityCoords(ped)
    return { x = c.x, y = c.y, z = c.z, h = GetEntityHeading(ped) }
end

local function ready()
    return Setup.car ~= nil and #Setup.points >= 2
end

local function hasLicense(P)
    local lic = P.PlayerData.metadata.licences
    return type(lic) == 'table' and lic.driver == true
end

local function setLicense(P, value, state)
    local lic = P.PlayerData.metadata.licences
    if type(lic) ~= 'table' then lic = {} end
    lic.driver = value
    P.Functions.SetMetaData('licences', lic)
    P.Functions.SetMetaData('bnd_lic_date', value and os.date('%Y.%m.%d') or '')
    P.Functions.SetMetaData('bnd_lic', state)
end

local function removeCards(P)
    local src = P.PlayerData.source
    -- 새 QBCore: 가방은 qb-inventory 로만 다뤄요 (Player.Functions.GetItemByName/RemoveItem 없음)
    local ok, amount = pcall(function() return exports['qb-inventory']:GetItemCount(src, 'driver_license') end)
    amount = ok and tonumber(amount) or 0
    if amount > 0 then
        pcall(function() exports['qb-inventory']:RemoveItem(src, 'driver_license', amount, false, 'bnd-license-revoke') end)
    end
end

local function giveCard(P)
    local src = P.PlayerData.source
    local ci = P.PlayerData.charinfo or {}
    local info = { firstname = ci.firstname, lastname = ci.lastname, birthdate = ci.birthdate, type = 'Class C Driver License' }
    local ok, added = pcall(function() return exports['qb-inventory']:AddItem(src, 'driver_license', 1, false, info, 'bnd-license') end)
    if not ok then added = false end
    if added and QBCore.Shared.Items and QBCore.Shared.Items['driver_license'] then
        TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items['driver_license'], 'add')
    end
end

--------------------------------------------------------------------------------
-- 기본 면허 회수 (처음 한 번만)
--------------------------------------------------------------------------------
local function applyDefault(P)
    if not Config.RevokeDefault or not P then return end
    if P.PlayerData.metadata.bnd_lic ~= nil then return end
    setLicense(P, false, 'none')
    removeCards(P)
end

AddEventHandler('QBCore:Server:PlayerLoaded', applyDefault)

CreateThread(function()
    Wait(1000)
    for _, P in pairs(QBCore.Functions.GetQBPlayers()) do applyDefault(P) end
end)

--------------------------------------------------------------------------------
-- 시험
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_lic:server:getSetup', function(_, cb)
    cb(Setup.npc)
end)

QBCore.Functions.CreateCallback('bnd_lic:server:open', function(source, cb)
    local P = QBCore.Functions.GetPlayer(source)
    if not P then return cb(nil) end
    if hasLicense(P) then return cb({ state = 'has' }) end
    local s = Sessions[source]
    if s and s.written == 'passed' and not s.practical then return cb({ state = 'practical' }) end
    local wait = (Cooldown[P.PlayerData.citizenid] or 0) - os.time()
    if wait > 0 then return cb({ state = 'wait', minutes = math.ceil(wait / 60) }) end
    if not ready() then return cb({ state = 'nosetup' }) end
    cb({
        state = 'ok',
        resume = s ~= nil and s.key ~= nil,
        fee = Config.Fee,
        count = math.min(Config.Written.Count, #Config.Questions),
        pass = Config.Written.Pass,
        speed = Config.Practical.SpeedLimit,
        maxPenalty = Config.Practical.MaxPenalty,
        minutes = math.floor(Config.Practical.TimeLimit / 60),
    })
end)

QBCore.Functions.CreateCallback('bnd_lic:server:startWritten', function(source, cb)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return cb(fail('잠시 뒤에 다시 해 주세요.')) end
    if hasLicense(P) then return cb(fail('이미 운전면허가 있어요.')) end

    -- 응시료를 내고 창을 닫았다면 같은 문제로 이어서 봐요 (돈은 다시 안 받아요)
    local s = Sessions[src]
    if s and s.key then return cb({ ok = true, questions = s.questions }) end

    local cid = P.PlayerData.citizenid
    if (Cooldown[cid] or 0) > os.time() then return cb(fail('아직 다시 볼 수 없어요.')) end
    if not ready() then return cb(fail('관리자가 아직 실기 코스를 만들지 않았어요.')) end

    local fee = Config.Fee
    if fee > 0 and not P.Functions.RemoveMoney('cash', fee, 'bnd-license-fee') and not P.Functions.RemoveMoney('bank', fee, 'bnd-license-fee') then
        return cb(fail(('응시료 %d원이 모자라요.'):format(fee)))
    end

    local pool = {}
    for i = 1, #Config.Questions do pool[i] = i end
    shuffle(pool)
    local questions, key = {}, {}
    for n = 1, math.min(Config.Written.Count, #pool) do
        local q = Config.Questions[pool[n]]
        local order = shuffle({ 1, 2, 3, 4 })
        local choices = {}
        for i, idx in ipairs(order) do
            choices[i] = q.a[idx]
            if idx == q.correct then key[n] = i end
        end
        questions[n] = { q = q.q, a = choices }
    end
    Sessions[src] = { cid = cid, questions = questions, key = key }
    cb({ ok = true, questions = questions })
end)

QBCore.Functions.CreateCallback('bnd_lic:server:submitWritten', function(source, cb, data)
    local src = source
    local s = Sessions[src]
    if not s or not s.key then return cb(fail('시험 정보가 없어요. 다시 응시해 주세요.')) end
    local answers = type(data) == 'table' and type(data.answers) == 'table' and data.answers or {}
    local score, correct = 0, {}
    for i, right in ipairs(s.key) do
        correct[i] = right
        if tonumber(answers[i]) == right then score = score + 1 end
    end
    local passed = score >= Config.Written.Pass
    s.key, s.questions = nil, nil
    local res = { ok = true, passed = passed, score = score, total = #correct, need = Config.Written.Pass, correct = correct }
    if passed then
        s.written = 'passed'
    else
        Sessions[src] = nil
        Cooldown[s.cid] = os.time() + Config.RetryMinutes * 60
        res.retry = Config.RetryMinutes
    end
    cb(res)
end)

QBCore.Functions.CreateCallback('bnd_lic:server:startPractical', function(source, cb)
    local src = source
    local s = Sessions[src]
    if not s or s.written ~= 'passed' or s.practical then return cb(fail('필기시험부터 합격해야 해요.')) end
    if not ready() then return cb(fail('관리자가 아직 실기 코스를 만들지 않았어요.')) end

    local points = {}
    for i, p in ipairs(Setup.points) do points[i] = { x = p.x, y = p.y, z = p.z } end
    points[#points + 1] = { x = Setup.car.x, y = Setup.car.y, z = Setup.car.z } -- 마지막은 출발 장소

    local dist, last = 0, Setup.car
    for _, p in ipairs(points) do
        dist = dist + math.sqrt((p.x - last.x) ^ 2 + (p.y - last.y) ^ 2)
        last = p
    end
    s.practical = { startedAt = os.time(), minTime = math.floor(dist / 70) } -- 시속 250km 로 달려도 걸리는 시간
    cb({ ok = true, vehicle = Config.Practical.Vehicle, car = Setup.car, points = points, rules = Config.Practical })
end)

RegisterNetEvent('bnd_lic:server:practicalResult', function(result)
    local src = source
    local s = Sessions[src]
    if not s or not s.practical then return end
    Sessions[src] = nil
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end

    local elapsed = os.time() - s.practical.startedAt
    local reported = type(result) == 'table' and result or {}
    local passed = reported.passed == true
        and elapsed >= s.practical.minTime
        and elapsed <= Config.Practical.TimeLimit + 15
        and (tonumber(reported.penalty) or 99) <= Config.Practical.MaxPenalty

    if passed then
        setLicense(P, true, 'passed')
        if Config.GiveCard then giveCard(P) end
        notify(src, '축하해요! 운전면허 시험에 합격했어요.', 'success', 10000)
        print(('^2[bnd_license] %s 합격 (%d초, 감점 %d)^7'):format(charName(P), elapsed, tonumber(reported.penalty) or 0))
    else
        Cooldown[s.cid] = os.time() + Config.RetryMinutes * 60
        local why = REASON[reported.reason] or '기준을 못 넘었어요'
        notify(src, ('실기시험 불합격: %s · %d분 뒤에 다시 볼 수 있어요.'):format(why, Config.RetryMinutes), 'error', 10000)
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    if src then Sessions[src] = nil end
end)

--------------------------------------------------------------------------------
-- 관리자: 시험장 만들기
--------------------------------------------------------------------------------
QBCore.Commands.Add('licsetnpc', '지금 자리에 운전면허 시험관을 세워요 (관리자)', {}, false, function(source)
    Setup.npc = coordsOf(source)
    saveSetup()
    notify(source, '시험관 위치를 정했어요.', 'success')
end, 'admin')

QBCore.Commands.Add('licsetcar', '지금 자리를 시험 차가 나오는 곳(출발/도착)으로 정해요 (관리자)', {}, false, function(source)
    Setup.car = coordsOf(source)
    saveSetup()
    notify(source, '시험 차 위치를 정했어요. 차가 바라볼 방향은 지금 내가 보는 방향이에요.', 'success')
end, 'admin')

QBCore.Commands.Add('licaddpoint', '지금 자리를 실기 코스 지점으로 추가해요 (관리자)', {}, false, function(source)
    Setup.points[#Setup.points + 1] = coordsOf(source)
    saveSetup()
    notify(source, ('코스 지점 %d번을 추가했어요.'):format(#Setup.points), 'success')
end, 'admin')

QBCore.Commands.Add('licpoints', '실기 코스 상태 보기 (관리자)', {}, false, function(source)
    notify(source, ('시험관 %s · 시험 차 %s · 코스 지점 %d개 (2개 이상 필요)'):format(
        Setup.npc and '있음' or '없음', Setup.car and '있음' or '없음', #Setup.points), 'primary', 8000)
end, 'admin')

QBCore.Commands.Add('licclearpoints', '실기 코스 지점을 모두 지워요 (관리자)', {}, false, function(source)
    Setup.points = {}
    saveSetup()
    notify(source, '코스 지점을 모두 지웠어요.', 'success')
end, 'admin')

QBCore.Commands.Add('licgive', '운전면허 바로 주기 (관리자)', { { name = 'ID', help = '플레이어 번호' } }, true, function(source, args)
    local P = QBCore.Functions.GetPlayer(tonumber(args[1]))
    if not P then return notify(source, '그 번호의 플레이어가 없어요.', 'error') end
    setLicense(P, true, 'passed')
    if Config.GiveCard then giveCard(P) end
    notify(source, ('%s님에게 운전면허를 줬어요.'):format(charName(P)), 'success')
end, 'admin')

--------------------------------------------------------------------------------
-- 경찰: 면허 조회 / 취소
--------------------------------------------------------------------------------
local function isCop(src)
    local P = QBCore.Functions.GetPlayer(src)
    local job = P and P.PlayerData.job
    return job ~= nil and job.type == 'leo' and job.onduty == true
end

QBCore.Commands.Add('liccheck', '운전면허 조회 (경찰)', { { name = 'ID', help = '플레이어 번호' } }, true, function(source, args)
    if not isCop(source) then return notify(source, '근무 중인 경찰만 조회할 수 있어요.', 'error') end
    local P = QBCore.Functions.GetPlayer(tonumber(args[1]))
    if not P then return notify(source, '그 번호의 플레이어가 없어요.', 'error') end
    local state = P.PlayerData.metadata.bnd_lic
    local text = hasLicense(P) and '유효한 운전면허 있음' or (state == 'revoked' and '면허 취소됨' or '운전면허 없음')
    notify(source, ('%s · %s'):format(charName(P), text), hasLicense(P) and 'success' or 'error', 8000)
end, 'user')

QBCore.Commands.Add('licrevoke', '운전면허 취소 (경찰)', { { name = 'ID', help = '플레이어 번호' } }, true, function(source, args)
    if not isCop(source) then return notify(source, '근무 중인 경찰만 취소할 수 있어요.', 'error') end
    local P = QBCore.Functions.GetPlayer(tonumber(args[1]))
    if not P then return notify(source, '그 번호의 플레이어가 없어요.', 'error') end
    if not hasLicense(P) then return notify(source, '이미 면허가 없어요.', 'error') end
    setLicense(P, false, 'revoked')
    removeCards(P)
    notify(source, ('%s님의 운전면허를 취소했어요.'):format(charName(P)), 'success')
    notify(P.PlayerData.source, '경찰이 당신의 운전면허를 취소했어요. 다시 시험을 봐야 해요.', 'error', 10000)
end, 'user')

-- 경찰 MDT (bnd_phone 'police.license'): 취소 · 경찰이 취소한 면허 되돌리기. 부르는 쪽이 경찰인지 · 거리 확인
--   on = true 는 'revoked' 상태만 되돌려요 (시험을 안 본 사람에게 면허를 주지는 않아요)
exports('PoliceSetLicense', function(target, on)
    local P = QBCore.Functions.GetPlayer(tonumber(target))
    if not P then return false, '그 사람을 찾을 수 없어요.' end
    if on then
        if hasLicense(P) then return false, '이미 면허가 있어요.' end
        if P.PlayerData.metadata.bnd_lic ~= 'revoked' then return false, '경찰이 취소한 면허만 되돌릴 수 있어요. (시험을 안 본 사람)' end
        setLicense(P, true, 'passed')
        if Config.GiveCard then giveCard(P) end
        notify(P.PlayerData.source, '경찰이 취소했던 운전면허를 되돌려 줬어요.', 'success', 10000)
        return true, ('%s님의 운전면허를 되돌렸어요.'):format(charName(P))
    end
    if not hasLicense(P) then return false, '이미 면허가 없어요.' end
    setLicense(P, false, 'revoked')
    removeCards(P)
    notify(P.PlayerData.source, '경찰이 당신의 운전면허를 취소했어요. 다시 시험을 봐야 해요.', 'error', 10000)
    return true, ('%s님의 운전면허를 취소했어요.'):format(charName(P))
end)
