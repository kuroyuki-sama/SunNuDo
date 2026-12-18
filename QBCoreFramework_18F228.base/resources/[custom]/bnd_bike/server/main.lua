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

local Stations = {}  -- { label, x, y, z, h }
local Rentals = {}   -- [citizenid] = { src, netId, model, label, rate, at (빌린 시각) }

local function notify(src, msg, nType, length)
    msg = commas(msg)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', length or 5000)
end

local function dist(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, (a.z or 0) - (b.z or 0)
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function playerPos(src)
    return GetEntityCoords(GetPlayerPed(src))
end

local function nearestStation(pos, maxDist)
    local best, bestDist = nil, maxDist
    for i, s in ipairs(Stations) do
        local d = dist(pos, s)
        if d <= bestDist then best, bestDist = i, d end
    end
    return best
end

--------------------------------------------------------------------------------
-- 대여소 목록 (처음엔 config, 관리자가 바꾸면 저장)
--------------------------------------------------------------------------------
do
    local ok, data = pcall(json.decode, GetResourceKvpString('stations') or '')
    if ok and type(data) == 'table' and #data > 0 then
        Stations = data
    else
        for i, s in ipairs(Config.Stations) do
            Stations[i] = { label = s.label, x = s.coords.x, y = s.coords.y, z = s.coords.z, h = s.coords.w }
        end
    end
end

local function saveStations()
    SetResourceKvp('stations', json.encode(Stations))
    TriggerClientEvent('bnd_bike:client:stations', -1, Stations)
end

QBCore.Functions.CreateCallback('bnd_bike:server:stations', function(_, cb) cb(Stations) end)

QBCore.Commands.Add('bikeadd', '지금 자리에 자전거 대여소 추가 (관리자)', { { name = '이름', help = '예: 시청 앞' } }, false, function(source, args)
    local ped = GetPlayerPed(source)
    local c = GetEntityCoords(ped)
    local label = table.concat(args, ' ')
    if label == '' then label = ('대여소 %d'):format(#Stations + 1) end
    Stations[#Stations + 1] = { label = label, x = c.x, y = c.y, z = c.z, h = GetEntityHeading(ped) }
    saveStations()
    notify(source, ('자전거 대여소 "%s"를 추가했어요.'):format(label), 'success')
end, 'admin')

QBCore.Commands.Add('bikedel', '가장 가까운 자전거 대여소 지우기 (관리자, 10m 안)', {}, false, function(source)
    local i = nearestStation(playerPos(source), 10.0)
    if not i then return notify(source, '10m 안에 대여소가 없어요.', 'error') end
    local label = Stations[i].label
    table.remove(Stations, i)
    saveStations()
    notify(source, ('자전거 대여소 "%s"를 지웠어요.'):format(label), 'success')
end, 'admin')

--------------------------------------------------------------------------------
-- 빌리기 / 반납 (따릉이처럼 탄 시간만큼 반납할 때 계좌에서)
--------------------------------------------------------------------------------
-- 요금: 처음 Unit 분도 한 번 · MaxMinutes 까지만
function BikeCost(rate, seconds)
    local minutes = math.max(1, math.ceil((tonumber(seconds) or 0) / 60))
    local billed = math.min(minutes, Config.MaxMinutes or 240)
    return math.ceil(billed / (Config.Unit or 10)) * (tonumber(rate) or 0), minutes
end

local function bikeExists(r)
    if not r or not r.netId then return false end
    local veh = NetworkGetEntityFromNetworkId(r.netId)
    return veh ~= nil and veh ~= 0 and DoesEntityExist(veh), veh
end

-- 계좌에서 빼요 (마이너스 가능). 접속이 끊겼으면 다음 접속 때
local function charge(P, cid, amount, why)
    if amount <= 0 then return end
    if P then
        P.Functions.RemoveMoney('bank', amount, why)
    else
        SetResourceKvpInt('owed:' .. cid, (GetResourceKvpInt('owed:' .. cid) or 0) + amount)
    end
end

-- 대여 끝내기: lost = true 면 분실 요금까지. 돌려줘요: 낸 돈, 탄 분
local function finish(cid, P, lost)
    local r = Rentals[cid]
    if not r then return 0, 0 end
    Rentals[cid] = nil
    local exists, veh = bikeExists(r)
    if exists then DeleteEntity(veh) end
    local fee, minutes = BikeCost(r.rate, os.time() - r.at)
    if lost then fee = fee + (Config.LostFee or 0) end
    charge(P, cid, fee, lost and 'bnd-bike-lost' or 'bnd-bike-ride')
    return fee, minutes
end

local function rent(src, bikeIndex)
    local P = QBCore.Functions.GetPlayer(src)
    local bike = Config.Bikes[tonumber(bikeIndex) or 0]
    if not P or not bike then return false end
    local station = nearestStation(playerPos(src), 4.0)
    if not station then return false, '자전거 대여소 앞에서 빌릴 수 있어요.' end
    local cid = P.PlayerData.citizenid
    local old = Rentals[cid]
    if old then
        if bikeExists(old) then return false, '이미 빌린 자전거가 있어요. 먼저 반납해 주세요.' end
        local fee = finish(cid, P, true)
        notify(src, ('전에 빌린 자전거를 잃어버려서 이용 요금 + 분실 요금 %d원이 계좌에서 빠졌어요.'):format(fee), 'error', 8000)
    end
    Rentals[cid] = { src = src, model = bike.model, label = bike.label, rate = bike.rate, at = os.time() }
    TriggerClientEvent('bnd_bike:client:spawn', src, bike.model, Stations[station])
    return true, ('%s 대여! %d분마다 %d원, 아무 대여소에 반납하면 탄 시간만큼 계좌에서 빠져요.'):format(bike.label, Config.Unit or 10, bike.rate)
end

RegisterNetEvent('bnd_bike:server:rent', function(bikeIndex)
    local src = source
    local ok, msg = rent(src, bikeIndex)
    if msg then notify(src, msg, ok and 'success' or 'error', 8000) end
end)

RegisterNetEvent('bnd_bike:server:spawned', function(netId)
    local P = QBCore.Functions.GetPlayer(source)
    local r = P and Rentals[P.PlayerData.citizenid]
    if r and not r.netId then r.netId = tonumber(netId) end
end)

RegisterNetEvent('bnd_bike:server:return', function()
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local cid = P.PlayerData.citizenid
    local r = Rentals[cid]
    if not r then
        TriggerClientEvent('bnd_bike:client:returned', src)
        return notify(src, '빌린 자전거가 없어요.', 'error')
    end
    local pos = playerPos(src)
    if not nearestStation(pos, 8.0) then return notify(src, '대여소 앞에서 반납할 수 있어요.', 'error') end
    -- 자전거를 안 가지고 와도 아무 대여소에서 반납돼요 (어디 있든 자전거는 회수 · 분실 요금 없음)
    local fee, minutes = finish(cid, P, false)
    TriggerClientEvent('bnd_bike:client:returned', src)
    notify(src, ('반납 완료! %d분 탔어요 · 이용 요금 %d원이 계좌에서 빠졌어요.'):format(minutes, fee), 'success', 8000)
end)

-- 나가면 자전거는 치우고, 그때까지 탄 요금은 다음 접속 때 빠져요
AddEventHandler('playerDropped', function()
    local src = source
    for cid, r in pairs(Rentals) do
        if r.src == src then finish(cid, nil, false) end
    end
end)

AddEventHandler('QBCore:Server:PlayerLoaded', function(P)
    local cid = P and P.PlayerData.citizenid
    local owed = cid and GetResourceKvpInt('owed:' .. cid) or 0
    if owed > 0 then
        DeleteResourceKvp('owed:' .. cid)
        P.Functions.RemoveMoney('bank', owed, 'bnd-bike-ride')
        notify(P.PlayerData.source, ('지난번 자전거 이용 요금 %d원이 계좌에서 빠졌어요.'):format(owed), 'primary', 8000)
    end
end)

--------------------------------------------------------------------------------
-- 휴대폰 자전거 앱 (bnd_phone 'bike.*')
--------------------------------------------------------------------------------
exports('PhoneStatus', function(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return { ok = false, error = '플레이어를 찾을 수 없어요.' } end
    local pos = playerPos(src)
    local list = {}
    for _, st in ipairs(Stations) do list[#list + 1] = { label = st.label, x = st.x, y = st.y, dist = math.floor(dist(pos, st)) } end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    local bikes = {}
    for i, b in ipairs(Config.Bikes) do bikes[i] = { label = b.label, rate = b.rate } end
    local r = Rentals[P.PlayerData.citizenid]
    local renting = nil
    if r then
        local fee, minutes = BikeCost(r.rate, os.time() - r.at)
        renting = { label = r.label, rate = r.rate, at = r.at, now = os.time(), minutes = minutes, fee = fee, here = (bikeExists(r)) }
    end
    return { ok = true, renting = renting, stations = list, bikes = bikes, unit = Config.Unit or 10, maxMinutes = Config.MaxMinutes or 240,
        lostFee = Config.LostFee or 0, atStation = list[1] and list[1].dist <= 4 and list[1].label or nil }
end)

exports('PhoneRent', function(src, idx)
    local ok, msg = rent(src, idx)
    return { ok = ok, message = ok and msg or nil, error = (not ok) and (msg or '빌리지 못했어요.') or nil }
end)

exports('PhoneLost', function(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P or not Rentals[P.PlayerData.citizenid] then return { ok = false, error = '빌린 자전거가 없어요.' } end
    local fee = finish(P.PlayerData.citizenid, P, true)
    TriggerClientEvent('bnd_bike:client:returned', src)
    return { ok = true, message = ('분실 신고로 대여를 끝냈어요. %d원(분실 요금 포함)이 계좌에서 빠졌어요.'):format(fee) }
end)
