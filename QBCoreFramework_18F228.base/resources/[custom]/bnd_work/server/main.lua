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
local FishStart = {} -- [플레이어] = { job, at } 낚시 미니게임을 시작한 시각 (서버 기록)
local Routes = {}  -- [플레이어] = { job, stops, earned, last = {x,y}, lastAt }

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
-- 가장 가까운 낚시터 번호 (spotRadius + 3m 안)
local function nearSpot(job, coords)
    for i, sp in ipairs(job.spots or {}) do
        local p = sp.pos
        if p and dist2d(p, coords) <= (job.spotRadius or 12.0) + 3.0 then return i end
    end
    return nil
end

local function inWorkArea(jobId, job, coords)
    if job.spots then return nearSpot(job, coords) ~= nil end
    local place = WorkPlace(jobId)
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

    -- 낚시: 서버가 기록한 미니게임 시작이 있어야 하고, 입질까지 최소 시간이 지나야 해요
    if job.spots then
        local f = FishStart[src]
        FishStart[src] = nil
        local mg = job.action.minigame or {}
        local minWait = (mg.wait and mg.wait[1]) or 3
        if not f or f.job ~= jobId or os.time() - f.at < minWait or os.time() - f.at > 60 then return end
        if not hasItem(src, job.rod and job.rod.item) then return notify(src, '낚싯대가 없어요.', 'error') end
    end

    local cid = P.PlayerData.citizenid
    Last[cid] = Last[cid] or {}
    -- 너무 빠른 반복 막기 (미니게임 직업은 action.gap 초, 아니면 진행바 시간)
    if os.time() - (Last[cid][jobId] or 0) < (job.action.gap or job.action.seconds) - 1 then return end
    Last[cid][jobId] = os.time()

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
    notify(src, ('%s +%d (%d/%d)'):format(job.unit, gained, have + gained, job.capacity), 'success', 3000)
end)

--------------------------------------------------------------------------------
-- 낚시: 미니게임 시작 (서버가 낚시터 · 낚싯대 · 가방 · 간격을 확인하고 시작 시각을 기록해요)
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_work:server:fishStart', function(source, cb, jobId)
    local src = source
    local job = Config.Jobs[jobId]
    local P = QBCore.Functions.GetPlayer(src)
    if not job or not job.spots or not P then return cb(false) end
    local pos = playerPos(src)
    if not nearSpot(job, pos) then return cb(false, '낚시터에서만 낚시할 수 있어요.') end
    if not hasItem(src, job.rod and job.rod.item) then
        return cb(false, ('낚싯대가 필요해요. %s에서 살 수 있어요.'):format(job.hubLabel))
    end
    local stock = stockOf(P)
    local have = tonumber(stock[jobId]) or 0
    if have >= job.capacity then
        return cb(false, ('%s 가득 찼어요 (%d/%d). %s에 팔고 오세요.'):format(WorkJosa(job.unit, '이', '가'), have, job.capacity, job.hubLabel))
    end
    local cid = P.PlayerData.citizenid
    if os.time() - ((Last[cid] or {})[jobId] or 0) < (job.action.gap or 6) - 1 then return cb(false, '조금 쉬었다가 다시 던져요.') end
    FishStart[src] = { job = jobId, at = os.time() }
    cb(true)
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
    notify(src, ('낚싯대를 %d원에 샀어요. 지도의 낚시터에서 낚시해요.'):format(job.rod.price), 'success', 6000)
end)

-- 관리자: 낚시터 자리 저장  /fishpoint 번호  (물을 보고 서서)
QBCore.Commands.Add('fishpoint', '낚시터 자리를 지금 자리 · 방향으로 (관리자, 물을 보고 서서)', { { name = '번호', help = '낚시터 번호 (번호 없이 쓰면 목록)' } }, false, function(src, args)
    local job = Config.Jobs.fishing
    local i = tonumber(args[1])
    local sp = job and i and job.spots and job.spots[i]
    if not sp then
        for n, v in ipairs((job and job.spots) or {}) do notify(src, ('%d · %s'):format(n, v.label or '낚시터'), 'primary', 10000) end
        return notify(src, '예: /fishpoint 3 (물 쪽을 보고 서서)', 'primary', 10000)
    end
    local ped = GetPlayerPed(src)
    local c, w = GetEntityCoords(ped), GetEntityHeading(ped)
    local val = { x = c.x, y = c.y, z = c.z, w = w }
    local path = ('Jobs.fishing.spots.%d.pos'):format(i)
    local ok = GetResourceState('bnd_dev') == 'started' and pcall(function() return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), path, val) end)
    if not ok then
        sp.pos = vector4(val.x, val.y, val.z, val.w)
        TriggerClientEvent('bnd_cfg:set', -1, GetCurrentResourceName(), path, val)
        notify(src, '저장은 안 되고 서버를 끌 때까지만 바뀌어요. (bnd_dev 를 켜 주세요)', 'error')
    end
    notify(src, ('%s 자리를 지금 자리로 바꿨어요.'):format(sp.label or ('낚시터 ' .. i)), 'success')
end, 'admin')

RegisterNetEvent('bnd_work:server:sell', function(jobId)
    local src = source
    local job = Config.Jobs[jobId]
    local P = QBCore.Functions.GetPlayer(src)
    if not job or job.type ~= 'gather' or not P then return end
    local place = WorkPlace(jobId)
    if not near(src, place.hub, 5.0) then return end
    local stock = stockOf(P)
    local n = tonumber(stock[jobId]) or 0
    if n <= 0 then return notify(src, ('팔 %s 없어요.'):format(WorkJosa(job.unit, '이', '가')), 'error') end
    local total, parts = 0, {}
    if job.ores then
        -- 종류별 값으로 팔아요 (예전에 종류 없이 캔 건 첫 종류 값으로)
        local kinds = type(stock[jobId .. '_kinds']) == 'table' and stock[jobId .. '_kinds'] or {}
        local counted = 0
        for _, o in ipairs(job.ores) do
            local k = math.min(tonumber(kinds[o.name]) or 0, n - counted)
            if k > 0 then
                local sum = 0
                for _ = 1, k do sum = sum + rand(o.price) end
                total = total + sum
                counted = counted + k
                parts[#parts + 1] = ('%s %d개'):format(o.name, k)
            end
        end
        for _ = counted + 1, n do total = total + rand(job.ores[1].price) end
        if n > counted then parts[#parts + 1] = ('%s %d개'):format(job.ores[1].name, n - counted) end
        stock[jobId .. '_kinds'] = {}
    else
        for _ = 1, n do total = total + rand(job.price) end
    end
    stock[jobId] = 0
    P.Functions.SetMetaData('bnd_work', stock)
    P.Functions.AddMoney('cash', total, 'bnd-work-sell-' .. jobId)
    if #parts > 0 then
        notify(src, ('%s · 모두 %d원에 팔았어요.'):format(table.concat(parts, ', '), total), 'success', 7000)
    else
        notify(src, ('%s %d개를 %d원에 팔았어요.'):format(job.unit, n, total), 'success', 6000)
    end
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
    local place = WorkPlace(jobId)
    if not near(src, place.hub, 6.0) then return end
    if not pay(P, job.deposit) then
        return notify(src, ('차 보증금 %d원이 모자라요.'):format(job.deposit), 'error')
    end
    Routes[src] = { job = jobId, stops = 0, earned = 0, last = { x = place.hub.x, y = place.hub.y }, lastAt = os.time() }
    TriggerClientEvent('bnd_work:client:routeBegin', src, jobId)
    notify(src, ('보증금 %d원을 냈어요. 차를 반납하면 돌려받아요.'):format(job.deposit), 'primary', 7000)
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
    local amount = rand(job.pay) + math.floor(moved * (job.distanceBonus or 0))
    P.Functions.AddMoney('cash', amount, 'bnd-work-' .. r.job)
    r.stops = r.stops + 1
    r.earned = r.earned + amount
    r.last = { x = coords.x, y = coords.y }
    r.lastAt = os.time()
    notify(src, ('%s %d건째 완료 · %d원 (오늘 %d원)'):format(job.label, r.stops, amount, r.earned), 'success', 5000)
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
    if refund and P then
        P.Functions.AddMoney('cash', job.deposit, 'bnd-work-deposit')
        notify(src, ('수고했어요! %d건 · %d원 벌었어요. 보증금 %d원 돌려받았어요.'):format(r.stops, r.earned, job.deposit), 'success', 9000)
    else
        notify(src, ('수고했어요! %d건 · %d원 벌었어요. 차를 회사 앞에 가져오지 않아서 보증금은 못 돌려받았어요.'):format(r.stops, r.earned), 'error', 9000)
    end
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
    notify(src, ('일을 그만뒀어요. %d건 · %d원 벌었어요. (회사 앞에서 끝내지 않아 보증금은 못 돌려받아요)'):format(r.stops, r.earned), 'primary', 9000)
    TriggerClientEvent('bnd_work:client:routeClear', src)
end)

AddEventHandler('playerDropped', function()
    local src = source
    if src then Routes[src] = nil FishStart[src] = nil end
end)
