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

local Last = {}    -- [citizenid][직업] = 마지막으로 일한 시각 (너무 빠른 반복 막기)
local Routes = {}  -- [플레이어] = { job, stops, earned, last = {x,y}, lastAt }
-- 지금 하는 route 일 (예: 'garbage'). bnd_crime 이 환경미화 중 쓰레기통 뒤지기를 막을 때 써요
exports('RouteJobOf', function(src) local r = Routes[tonumber(src)] return r and r.job or nil end)

--------------------------------------------------------------------------------
-- 일 피로 (스트레스) · 시민 업무에서만 쌓여요
--------------------------------------------------------------------------------
local Working = {}   -- [src] = 마지막으로 일한 시각 (os.time)
local WS = Config.WorkStress or {}
local LastJob = {}   -- [src] = { job, at } 마지막으로 한 일 (한 번에 한 가지 일만)
function WorkMark(src, jobId)
    src = tonumber(src)
    Working[src] = os.time()
    if jobId then LastJob[src] = { job = jobId, at = os.time() } end
end
local OTHER = { fishing = '낚시', construction = '노가다', trucking = '트럭 운송' }
local function jobLabel(id) return OTHER[id] or (Config.Jobs[id] and Config.Jobs[id].label) or '다른 일' end
-- 다른 일을 하는 중이면 그 이유 (한 번에 한 가지 시민 업무만)
function WorkConflictMsg(src, jobId)
    if not jobId then return nil end
    local r = Routes[src]
    if r and r.job ~= jobId then
        return ('%s 일을 하는 중이에요. 그 일을 끝내거나 그만둔(F5) 뒤에 다른 일을 할 수 있어요.'):format(jobLabel(r.job))
    end
    if jobId ~= 'trucking' and GetResourceState('bnd_trucking') == 'started' then
        local busy = false
        pcall(function() busy = exports.bnd_trucking:IsWorking(src) == true end)
        if busy then return '트럭 운송을 하는 중이에요. 운송을 끝낸 뒤에 다른 일을 할 수 있어요.' end
    end
    if jobId ~= 'salvage' and GetResourceState('bnd_salvage') == 'started' then
        local busy = false
        pcall(function() busy = exports.bnd_salvage:IsWorking(src) == true end)
        if busy then return '폐차 수리를 하는 중이에요. 끝내거나 그만둔(F5) 뒤에 다른 일을 할 수 있어요.' end
    end
    if jobId ~= 'construction' and ConstructionActive and ConstructionActive(src) then
        return '노가다를 하는 중이에요. 노가다를 끝낸(F5) 뒤에 다른 일을 할 수 있어요.'
    end
    local l = LastJob[src]
    if l and l.job ~= jobId and os.time() - l.at < 120 then
        return ('방금까지 %s 일을 했어요. F5 로 그 일을 그만두거나 2분 뒤에 다른 일을 할 수 있어요.'):format(jobLabel(l.job))
    end
    return nil
end
-- F5: 하던 일 기록 지우기 (바로 다른 일을 할 수 있게)
RegisterNetEvent('bnd_work:server:clearLast', function() LastJob[source] = nil end)
local function stressOf(P) return tonumber(P and P.PlayerData.metadata.stress) or 0 end
-- 직장이 있고 출근 중이면 막는 이유 (아니면 nil)
local DB = Config.DutyBlock or {}
function WorkDutyMsg(src)
    if DB.Enabled == false then return nil end
    local P = QBCore.Functions.GetPlayer(src)
    local job = P and P.PlayerData.job
    if not job or not job.name or job.name == 'unemployed' or (DB.Except or {})[job.name] then return nil end
    if job.onduty ~= true then return nil end
    return ('%s 출근 중에는 시민 업무를 할 수 없어요. 퇴근한 다음 해 주세요.'):format(job.label or '직장')
end
-- 일을 못 하면 true, 이유 (+ 알림). 출근 중 · 너무 지침
function WorkTired(src, quiet, jobId)
    local why = WorkDutyMsg(src) or WorkConflictMsg(src, jobId)
    if not why and WS.Enabled ~= false then
        local P = QBCore.Functions.GetPlayer(src)
        if P and stressOf(P) >= (WS.Block or 100) then
            why = '너무 지쳤어요. 15분쯤 쉬고 오세요. (가만히 서 있거나 앉아 있으면 스트레스가 풀려요)'
        end
    end
    if not why then return false end
    if not quiet then TriggerClientEvent('QBCore:Notify', src, why, 'error', 7000) end
    return true, why
end
exports('MarkWorking', function(src) WorkMark(src) end)
-- 시민 업무 중인지 (경로 일 하는 중 · 최근 2분 안에 일함) · 범죄(bnd_crime) 막기에 써요
exports('IsWorking', function(src)
    src = tonumber(src)
    if Routes[src] then return true end
    return Working[src] ~= nil and os.time() - Working[src] < 120
end)
exports('IsTired', function(src, quiet) return WorkTired(tonumber(src), quiet) end)
-- 시민 업무를 못 하는 이유 (출근 중 · 너무 지침) · 할 수 있으면 nil
exports('BlockReason', function(src, jobId) local _, why = WorkTired(tonumber(src), true, jobId) return why end)
CreateThread(function()
    local step = 30
    while true do
        Wait(step * 1000)
        if WS.Enabled ~= false then
            local per = 100 / ((WS.FullMinutes or 30) * 60 / step)   -- 30초마다 오르는 양
            local now = os.time()
            for src, P in pairs(QBCore.Functions.GetQBPlayers()) do
                local active = Routes[src] ~= nil or (Working[src] and now - Working[src] <= (WS.ActiveSeconds or 120))
                if active then
                    local cur = stressOf(P)
                    local new = math.min(100, cur + per)
                    if new ~= cur then
                        P.Functions.SetMetaData('stress', new)
                        TriggerClientEvent('hud:client:UpdateStress', src, new)
                        if cur < 70 and new >= 70 then TriggerClientEvent('QBCore:Notify', src, '슬슬 피곤해요. 곧 쉬어야 해요.', 'primary', 5000) end
                        if cur < 100 and new >= 100 then TriggerClientEvent('QBCore:Notify', src, '너무 지쳤어요! 15분쯤 쉬어야 다시 일할 수 있어요.', 'error', 8000) end
                    end
                end
            end
        end
    end
end)
AddEventHandler('playerDropped', function() Working[source] = nil end)

--------------------------------------------------------------------------------
-- 도우미
--------------------------------------------------------------------------------
local function notify(src, msg, nType, length)
    msg = commas(msg)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', length or 5000)
end

local function rand(range) return math.random(range[1], range[2]) end

local function validCoords(c)
    return type(c) == 'table' and type(c.x) == 'number' and type(c.y) == 'number' and type(c.z) == 'number'
end

local function dist(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, (a.z or 0) - (b.z or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function dist2d(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

local function playerPos(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

local function near(src, c, maxDist)
    local p = playerPos(src)
    return p ~= nil and validCoords(c) and dist(p, c) <= maxDist
end

local function stockOf(P)
    local s = P.PlayerData.metadata.bnd_work
    return type(s) == 'table' and s or {}
end

-- 종류 확률로 고르기 (chance 합이 100 이 아니어도 비율대로)
local function pickOre(job)
    local total = 0
    for _, o in ipairs(job.ores) do total = total + (o.chance or 0) end
    local r, sum = math.random() * math.max(1, total), 0
    for _, o in ipairs(job.ores) do
        sum = sum + (o.chance or 0)
        if r <= sum then return o end
    end
    return job.ores[1]
end

local function hasItem(src, item)
    if not item then return true end
    local ok, has = pcall(function() return exports['qb-inventory']:HasItem(src, item, 1) end)
    return ok and has and true or false
end

-- 아이템 주기 · 세기 · 빼기 (qb-inventory)
local giveItem
local function itemBox(src, item, kind, amount)
    local data = QBCore.Shared.Items and QBCore.Shared.Items[item]
    if data then TriggerClientEvent('qb-inventory:client:ItemBox', src, data, kind, amount) end
end

giveItem = function(src, item, amount, reason)
    if not (QBCore.Shared.Items and QBCore.Shared.Items[item]) then
        print('[bnd_work] items.lua 에 없는 아이템이에요: ' .. tostring(item))
        return false
    end
    local ok, added = pcall(function() return exports['qb-inventory']:AddItem(src, item, amount, false, nil, reason) end)
    if not ok or not added then return false end
    itemBox(src, item, 'add', amount)
    return true
end

local function countItem(src, item)
    local ok, n = pcall(function() return exports['qb-inventory']:GetItemCount(src, item) end)
    return ok and tonumber(n) or 0
end

local function takeItem(src, item, amount, reason)
    local ok, removed = pcall(function() return exports['qb-inventory']:RemoveItem(src, item, amount, false, reason) end)
    if ok and removed then itemBox(src, item, 'remove', amount) end
    return ok and removed
end

local function pay(P, amount, reason)
    if amount <= 0 then return true end
    reason = reason or 'bnd-work'
    return P.Functions.RemoveMoney('cash', amount, reason) or P.Functions.RemoveMoney('bank', amount, reason)
end

--------------------------------------------------------------------------------
-- 위치 (관리자가 옮긴 위치는 저장)
--------------------------------------------------------------------------------
do
    local raw = GetResourceKvpString('places')
    local ok, data = pcall(json.decode, raw or '')
    if ok and type(data) == 'table' then WorkOverrides = data end
end

local function savePlaces()
    SetResourceKvp('places', json.encode(WorkOverrides))
    TriggerClientEvent('bnd_work:client:places', -1, WorkOverrides)
end

QBCore.Functions.CreateCallback('bnd_work:server:places', function(_, cb) cb(WorkOverrides) end)

QBCore.Functions.CreateCallback('bnd_work:server:stock', function(source, cb)
    local P = QBCore.Functions.GetPlayer(source)
    cb(P and stockOf(P) or {})
end)

local function setPlace(src, args, field)
    local jobId = WorkFindJob(args[1])
    if not jobId then return notify(src, '직업 이름을 확인해 주세요. (예: 채광, 운송)', 'error') end
    
    local ped = GetPlayerPed(src)
    local veh = GetVehiclePedIsIn(ped, false)
    local ent = (field == 'car' and veh ~= 0) and veh or ped -- 차에 타면 차의 방향/위치, 내리면 사람의 방향/위치
    local c = GetEntityCoords(ent)
    
    WorkOverrides[jobId] = WorkOverrides[jobId] or {}
    WorkOverrides[jobId][field] = { x = c.x, y = c.y, z = c.z, h = GetEntityHeading(ent) }
    savePlaces()
    
    local names = { hub = '판매소/회사', center = '일터', car = '일 차 나오는 곳' }
    notify(src, ('%s %s 위치를 지금 자리로 옮겼어요.'):format(Config.Jobs[jobId].label, names[field] or field), 'success')
end

QBCore.Commands.Add('worksethub', '직업 판매소/회사 위치 설정', { { name = '직업', help = '예: 채광' } }, true, function(source, args)
    setPlace(source, args, 'hub')
end, 'admin')

QBCore.Commands.Add('worksetzone', '일터 위치 설정', { { name = '직업', help = '예: 채광' } }, true, function(source, args)
    setPlace(source, args, 'center')
end, 'admin')

QBCore.Commands.Add('worksetcar', '일 차 나오는 곳 설정', { { name = '직업', help = '예: 환경미화' } }, true, function(source, args)
    setPlace(source, args, 'car')
end, 'admin')

-- 작업 자리 찍기 (벌목 나무 · 채광 바위): 서 있는 자리에 하나씩
--   /workspot 벌목 add   /workspot 벌목 del (가장 가까운 것)   /workspot 벌목 list   /workspot 벌목 clear (무작위로 되돌림)
QBCore.Commands.Add('workspot', '작업 자리 찍기 (예: /workspot 벌목 add · del · list · clear)', { { name = '직업', help = '예: 벌목' }, { name = '할 일', help = 'add · del · list · clear' } }, true, function(src, args)
    local jobId = WorkFindJob(args[1])
    local job = jobId and Config.Jobs[jobId]
    if not job or not job.radius or job.stations or job.water then return notify(src, '자리를 찍을 수 있는 일은 벌목 · 채광이에요. (예: /workspot 벌목 add)', 'error') end
    local what = tostring(args[2] or 'add'):lower()
    WorkOverrides[jobId] = WorkOverrides[jobId] or {}
    local o = WorkOverrides[jobId]
    o.spots = type(o.spots) == 'table' and o.spots or {}
    local c = GetEntityCoords(GetPlayerPed(src))
    if what == 'add' then
        for _, s in ipairs(o.spots) do
            if dist2d(s, c) < 3.0 then return notify(src, '바로 옆에 이미 자리가 있어요. (3m 이상 떨어뜨려 주세요)', 'error') end
        end
        o.spots[#o.spots + 1] = { x = c.x, y = c.y, z = c.z }
        savePlaces()
        notify(src, ('%s 자리 %d번을 찍었어요. (모두 %d곳)'):format(job.label, #o.spots, #o.spots), 'success')
    elseif what == 'del' then
        local bi, bd = nil, 8.0
        for i, s in ipairs(o.spots) do local d = dist2d(s, c) if d < bd then bi, bd = i, d end end
        if not bi then return notify(src, '8m 안에 찍은 자리가 없어요.', 'error') end
        table.remove(o.spots, bi)
        savePlaces()
        notify(src, ('가장 가까운 자리를 지웠어요. (남은 %d곳)'):format(#o.spots), 'success')
    elseif what == 'clear' then
        o.spots = nil
        savePlaces()
        notify(src, ('%s 찍은 자리를 모두 지웠어요. 이제 일터 둘레에 무작위로 생겨요.'):format(job.label), 'success')
    else
        notify(src, ('%s 찍은 자리 %d곳 · 지도에 잠깐 표시할게요.'):format(job.label, #o.spots), 'primary')
        TriggerClientEvent('bnd_work:client:showSpots', src, o.spots)
    end
end, 'admin')

QBCore.Commands.Add('workreset', '옮긴 직업 위치를 처음 위치로 되돌리기 (관리자)', { { name = '직업', help = '예: 채광' } }, true, function(source, args)
    local jobId = WorkFindJob(args[1])
    if not jobId then return notify(source, '직업 이름을 확인해 주세요.', 'error') end
    WorkOverrides[jobId] = nil
    savePlaces()
    notify(source, ('%s 위치를 처음대로 되돌렸어요.'):format(Config.Jobs[jobId].label), 'success')
end, 'admin')

--------------------------------------------------------------------------------
-- 채취 / 작업 (gather, task)
--------------------------------------------------------------------------------
local function inWorkArea(jobId, job, coords)
    -- 낚시: 물 확인은 서버에서 못 해서(물 높이 함수가 클라이언트 전용) 미니게임 시작 기록 · 시간 · 낚싯대로 확인해요
    if job.water then return true end
    local place = WorkPlace(jobId)
    if place.spots then
        for _, s in ipairs(place.spots) do if dist2d(s, coords) <= 6.0 then return true end end
        return false
    end
    if job.stations then
        return place.hub ~= nil and dist2d(place.hub, coords) <= 12.0
    end
    return place.center ~= nil and dist2d(place.center, coords) <= (job.radius or 30.0) + 15.0
end

RegisterNetEvent('bnd_work:server:done', function(jobId, coords)
    local src = source
    local job = Config.Jobs[jobId]
    local P = QBCore.Functions.GetPlayer(src)
    if not job or job.type == 'route' or not P then return end
    if not near(src, coords, 4.0) or not inWorkArea(jobId, job, coords) then return end

    if WorkTired(src, false, jobId) then return end
    WorkMark(src, jobId)
    local cid = P.PlayerData.citizenid
    Last[cid] = Last[cid] or {}
    -- 너무 빠른 반복 막기 (미니게임 직업은 action.gap 초, 아니면 진행바 시간)
    if os.time() - (Last[cid][jobId] or 0) < (job.action.gap or job.action.seconds) - 1 then return end
    Last[cid][jobId] = os.time()

    -- 아이템으로 받는 일 (채광: 광석 · 벌목: 목재). 위에서 거리 · 일터 · 너무 빠른 반복을 확인한 뒤에 줘요
    if job.ores or job.item then
        local pick = job.ores and pickOre(job) or { name = job.unit, item = job.item }
        local amount = rand(job.gain)
        if not giveItem(src, pick.item, amount, 'bnd-work-' .. jobId) then
            return notify(src, '가방이 가득 찼어요. 판매소에 팔고 오세요.', 'error', 3000)
        end
        notify(src, ('%s +%d'):format(pick.name, amount), 'success', 3000)
        -- 덤 (벌목: 사과 · 벌집 · 벌이 든 벌집) · 한 번 굴려서 하나만
        if job.extras then
            local roll, acc = math.random() * 100, 0
            for _, e in ipairs(job.extras) do
                acc = acc + (e.chance or 0)
                if roll < acc then
                    if giveItem(src, e.item, 1, 'bnd-work-' .. jobId .. '-extra') then
                        if e.sting then
                            notify(src, '벌집에 벌이 들어있었다...앗 따가워!', 'error', 6000)
                            TriggerClientEvent('bnd_work:client:sting', src)
                        else
                            notify(src, ('%s 도 나왔어요! +1'):format(e.name), 'success', 3500)
                        end
                    end
                    break
                end
            end
        end
        return
    end

    if job.type == 'task' then
        local amount = rand(job.pay)
        P.Functions.AddMoney('cash', amount, 'bnd-work-' .. jobId)
        return notify(src, ('%s 일당 %d원'):format(job.label, amount), 'success', 3000)
    end

    local stock = stockOf(P)
    local have = tonumber(stock[jobId]) or 0
    if have >= job.capacity then
        return notify(src, ('%s 가득 찼어요 (%d/%d). %s에 팔고 오세요.'):format(WorkJosa(job.unit, '이', '가'), have, job.capacity, job.hubLabel), 'error')
    end
    if (job.cost or 0) > 0 and not pay(P, job.cost) then
        return notify(src, ('재료값 %d원이 모자라요.'):format(job.cost), 'error')
    end
    if job.emptyChance and math.random(100) <= job.emptyChance then
        return notify(src, '허탕이에요. 다시 해 보세요.', 'primary', 3000)
    end
    local gained = math.min(rand(job.gain), job.capacity - have)
    stock[jobId] = have + gained

    -- 종류가 나뉘는 일 (채광: 돌멩이 · 구리 · 철 · 금): 확률로 종류를 정해 따로 쌓아요
    if job.ores then
        local pick = pickOre(job)
        local kinds = type(stock[jobId .. '_kinds']) == 'table' and stock[jobId .. '_kinds'] or {}
        kinds[pick.name] = (tonumber(kinds[pick.name]) or 0) + gained
        stock[jobId .. '_kinds'] = kinds
        P.Functions.SetMetaData('bnd_work', stock)
        return notify(src, ('%s +%d (%d/%d)'):format(pick.name, gained, have + gained, job.capacity), 'success', 3000)
    end

    P.Functions.SetMetaData('bnd_work', stock)
    if job.skill and (job.xp or 0) > 0 and GetResourceState('bnd_skill') == 'started' then
        pcall(function() exports['bnd_skill']:Add(src, job.skill, job.xp) end)
    end
    notify(src, ('%s +%d (%d/%d)'):format(job.unit, gained, have + gained, job.capacity), 'success', 3000)
end)


-- 낚싯대 사기 (수산 시장 NPC)
RegisterNetEvent('bnd_work:server:buyRod', function(jobId)
    local src = source
    local job = Config.Jobs[jobId]
    local P = QBCore.Functions.GetPlayer(src)
    if not job or not job.rod or not P then return end
    if not near(src, WorkPlace(jobId).hub, 5.0) then return end
    if hasItem(src, job.rod.item) then return notify(src, '낚싯대가 이미 있어요.', 'error') end
    if not pay(P, job.rod.price, 'bnd-work-rod') then return notify(src, ('낚싯대 값 %d원이 모자라요.'):format(job.rod.price), 'error') end
    local ok, added = pcall(function() return exports['qb-inventory']:AddItem(src, job.rod.item, 1, false, nil, 'bnd-work-rod') end)
    if not ok or not added then
        P.Functions.AddMoney('cash', job.rod.price, 'bnd-work-rod-refund')
        return notify(src, '가방에 자리가 없어요. 돈은 돌려받았어요.', 'error')
    end
    if QBCore.Shared.Items and QBCore.Shared.Items[job.rod.item] then
        TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[job.rod.item], 'add')
    end
    notify(src, ('낚싯대를 %d원에 샀어요. 물을 보고 서서 낚시해요.'):format(job.rod.price), 'success', 6000)
end)

-- 판매소에서 팔기
--   채광 · 벌목: 가방의 광석 · 목재 아이템을 팔아요 (item 을 주면 그 종류만, mode 'one' 이면 1개만)
--   요리 등: 예전처럼 일하면서 쌓인 양(메타데이터)을 팔아요
RegisterNetEvent('bnd_work:server:sell', function(jobId, item, mode)
    local src = source
    local job = Config.Jobs[jobId]
    local P = QBCore.Functions.GetPlayer(src)
    if not job or job.type ~= 'gather' or not P then return end
    if not near(src, WorkPlace(jobId).hub, 5.0) then return end

    local total, parts = 0, {}

    -- 아이템으로 파는 일
    if job.ores or job.item then
        local kinds = job.ores or { { name = job.unit, item = job.item, price = job.price } }
        for _, o in ipairs(kinds) do
            if item == nil or item == o.item then
                local have = countItem(src, o.item)
                local n = (mode == 'one') and math.min(1, have) or have
                if n > 0 and takeItem(src, o.item, n, 'bnd-work-sell-' .. jobId) then
                    local sum = 0
                    for _ = 1, n do sum = sum + rand(o.price) end
                    total = total + sum
                    parts[#parts + 1] = ('%s %d개'):format(o.name, n)
                end
            end
        end
    end

    -- 예전 방식으로 쌓인 양 (요리 · 아이템으로 바뀌기 전에 캔 광석 · 목재)
    if item == nil then
        local stock = stockOf(P)
        local n = tonumber(stock[jobId]) or 0
        if n > 0 then
            if job.ores then
                local kinds = type(stock[jobId .. '_kinds']) == 'table' and stock[jobId .. '_kinds'] or {}
                local counted = 0
                for _, o in ipairs(job.ores) do
                    local k = math.min(tonumber(kinds[o.name]) or 0, n - counted)
                    if k > 0 then
                        for _ = 1, k do total = total + rand(o.price) end
                        counted = counted + k
                        parts[#parts + 1] = ('%s %d개'):format(o.name, k)
                    end
                end
                for _ = counted + 1, n do total = total + rand(job.ores[1].price) end
                if n > counted then parts[#parts + 1] = ('%s %d개'):format(job.ores[1].name, n - counted) end
                stock[jobId .. '_kinds'] = {}
            else
                for _ = 1, n do total = total + rand(job.price) end
                parts[#parts + 1] = ('%s %d개'):format(job.unit, n)
            end
            stock[jobId] = 0
            P.Functions.SetMetaData('bnd_work', stock)
        end
    end

    if total <= 0 then
        return notify(src, ('팔 %s 없어요.'):format(WorkJosa(job.unit, '이', '가')), 'error')
    end
    P.Functions.AddMoney('cash', total, 'bnd-work-sell-' .. jobId)
    notify(src, ('%s · 모두 %d원에 팔았어요.'):format(table.concat(parts, ', '), total), 'success', 7000)
end)

--------------------------------------------------------------------------------
-- 차량 운행 (route): 운송, 환경미화
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_work:server:routeStart', function(jobId)
    local src = source
    local job = Config.Jobs[jobId]
    local P = QBCore.Functions.GetPlayer(src)
    if not job or job.type ~= 'route' or not P then return end
    if Routes[src] then return notify(src, '이미 일하는 중이에요. 회사에 와서 일을 끝내세요.', 'error') end
    if WorkTired(src, false, jobId) then return end
    local place = WorkPlace(jobId)
    if not near(src, place.hub, 6.0) then return end
    if not pay(P, job.deposit) then
        return notify(src, ('차 보증금 %d원이 모자라요.'):format(job.deposit), 'error')
    end
    Routes[src] = { job = jobId, stops = 0, earned = 0, last = { x = place.hub.x, y = place.hub.y }, lastAt = os.time() }
    TriggerClientEvent('bnd_work:client:routeBegin', src, jobId)
    notify(src, '수거한 건수는 왼쪽 일 화면에 쌓여요. 일 차를 센터에 반납하면 한꺼번에 정산해 드려요.', 'primary', 7000)
    if job.deposit > 0 then notify(src, ('보증금 %d원을 냈어요. 차를 반납하면 돌려받아요.'):format(job.deposit), 'primary', 7000) end
end)

-- 일 차 열쇠: 손님은 "차 번호(netId) + 번호판" 만 보내고, 서버가 확인한 뒤 번호판으로 열쇠를 줘요
--   (경찰 · EMS 차와 같은 방식 · 서버가 시작한 일이라 7.5m 거리 제한 없음)
--   확인: 지금 운행 중 · 아직 차를 안 받음 · 번호판이 WORK0000 모양 · 차 모델이 이 직업 차
--         · 서버가 본 번호판이 같거나, 그 차를 이 손님이 만들었음 (번호판이 늦게 맞춰질 때)
local function trimPlate(p) return (tostring(p or ''):gsub('^%s+', ''):gsub('%s+$', '')) end

RegisterNetEvent('bnd_work:server:routeVehicle', function(netId, plate)
    local src = source
    local r = Routes[src]
    if not r or r.netId then return end
    plate = trimPlate(plate)
    if not plate:match('^WORK%d%d%d%d$') then return end
    netId = tonumber(netId)
    if not netId then return end
    local job = Config.Jobs[r.job]
    r.netId, r.plate = netId, plate   -- 한 번만 받아요 (두 번째 요청은 무시)

    CreateThread(function()
        -- 막 만든 차는 서버가 조금 늦게 알 수 있어서 최대 3초 기다려요
        local veh, t = 0, GetGameTimer() + 3000
        repeat
            veh = NetworkGetEntityFromNetworkId(netId)
            if veh ~= 0 and DoesEntityExist(veh) and trimPlate(GetVehicleNumberPlateText(veh)) == plate then break end
            Wait(100)
        until GetGameTimer() > t
        if Routes[src] ~= r then return end   -- 그사이 일을 끝냈어요
        if veh == 0 or not DoesEntityExist(veh) or GetEntityModel(veh) ~= GetHashKey(job.vehicle) then
            r.netId, r.plate = nil, nil
            return notify(src, '일 차를 찾지 못해서 열쇠를 못 줬어요. 회사에 와서 다시 시작해 주세요.', 'error', 8000)
        end
        local samePlate = trimPlate(GetVehicleNumberPlateText(veh)) == plate
        if not samePlate and NetworkGetEntityOwner(veh) ~= src then
            r.netId, r.plate = nil, nil
            return
        end
        local ok = GetResourceState('qb-vehiclekeys') == 'started' and pcall(function() exports['qb-vehiclekeys']:GiveKeys(src, plate) end)
        if not ok then notify(src, '열쇠를 주지 못했어요. (qb-vehiclekeys 확인)', 'error') end
    end)
end)

-- 일이 끝나면 열쇠 회수
local function takeKeys(src, r)
    if r.plate and GetResourceState('qb-vehiclekeys') == 'started' then
        pcall(function() exports['qb-vehiclekeys']:RemoveKeys(src, r.plate) end)
    end
end

-- 지울 차: 서버가 기억한 일 차 (없으면 손님이 보낸 번호, 그 직업 차일 때만)
local function routeVeh(r, netId)
    local veh = NetworkGetEntityFromNetworkId(tonumber(r.netId or netId) or -1)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    if GetEntityModel(veh) ~= GetHashKey(Config.Jobs[r.job].vehicle) then return nil end
    return veh
end

RegisterNetEvent('bnd_work:server:routeStop', function(coords)
    local src = source
    local r = Routes[src]
    local P = QBCore.Functions.GetPlayer(src)
    if not r or not P or not validCoords(coords) then return end
    local job = Config.Jobs[r.job]
    if not near(src, coords, 12.0) then return end
    local moved = dist2d(r.last, coords)
    if moved < job.minDist * 0.5 or os.time() - r.lastAt < 20 then return end
    if WorkTired(src, false) then return end   -- 너무 지치면 이번 건은 안 쳐 줘요 (쉬고 다시)
    local amount = rand(job.pay) + math.floor(moved * (job.distanceBonus or 0))
    -- 바로 주지 않고 쌓아 뒀다가 일 차를 회사에 반납하면 한꺼번에 줘요 (그만두거나 차를 잃으면 못 받아요)
    r.stops = r.stops + 1
    r.earned = r.earned + amount
    r.last = { x = coords.x, y = coords.y }
    r.lastAt = os.time()
    notify(src, ('%s %d건째 완료! 센터에 차를 반납하면 정산해 드려요.'):format(job.label, r.stops), 'success', 5000)
    TriggerClientEvent('bnd_work:client:routeStats', src, r.stops, 0, 0)   -- 일 화면엔 건수만 (돈은 반납할 때)
    TriggerClientEvent('bnd_work:client:routeNext', src)
end)

RegisterNetEvent('bnd_work:server:routeEnd', function(netId)
    local src = source
    local r = Routes[src]
    if not r then return end
    local job = Config.Jobs[r.job]
    local place = WorkPlace(r.job)
    if not near(src, place.hub, 15.0) then return notify(src, '회사 앞에서 일을 끝낼 수 있어요.', 'error') end
    Routes[src] = nil

    local refund = false
    local veh = routeVeh(r, netId)
    if veh then
        if dist(GetEntityCoords(veh), place.hub) <= 40.0 then refund = true end
        DeleteEntity(veh)
    end
    takeKeys(src, r)
    local P = QBCore.Functions.GetPlayer(src)
    -- refund = 일 차를 회사 앞(40m)에 가져왔음 → 쌓인 돈 + 보증금
    if refund and P then
        if r.earned > 0 then P.Functions.AddMoney('cash', r.earned, 'bnd-work-' .. r.job) end
        if job.deposit > 0 then P.Functions.AddMoney('cash', job.deposit, 'bnd-work-deposit') end
        notify(src, ('차를 반납했어요. %d건 정산: %d원 받았어요.%s'):format(r.stops, r.earned, job.deposit > 0 and (' 보증금 %d원도 돌려받았어요.'):format(job.deposit) or ''), 'success', 9000)
    else
        notify(src, ('일 차를 센터 앞에 가져오지 않아서 %d건을 정산받지 못했어요.%s'):format(r.stops, job.deposit > 0 and ' (보증금도 못 돌려받아요)' or ''), 'error', 9000)
    end
    LastJob[src] = nil
    TriggerClientEvent('bnd_work:client:routeClear', src)
end)

-- 어디서든 그만두기 (F5): 보증금은 못 돌려받아요
RegisterNetEvent('bnd_work:server:routeQuit', function(netId)
    local src = source
    local r = Routes[src]
    if not r then return end
    Routes[src] = nil
    local veh = routeVeh(r, netId)
    if veh then DeleteEntity(veh) end
    takeKeys(src, r)
    notify(src, ('일을 그만뒀어요. 차를 반납하지 않아서 %d건은 정산되지 않아요.%s'):format(r.stops, Config.Jobs[r.job].deposit > 0 and ' (보증금도 못 돌려받아요)' or ''), 'error', 9000)
    LastJob[src] = nil
    TriggerClientEvent('bnd_work:client:routeClear', src)
end)

AddEventHandler('playerDropped', function()
    local src = source
    if src then Routes[src] = nil LastJob[src] = nil end
end)
