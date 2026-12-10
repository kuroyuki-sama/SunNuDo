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
local Rentals = {}   -- [citizenid] = { src, netId, model, deposit }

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
-- 빌리기 / 반납
--------------------------------------------------------------------------------
local function bikeExists(r)
    if not r or not r.netId then return false end
    local veh = NetworkGetEntityFromNetworkId(r.netId)
    return veh ~= nil and veh ~= 0 and DoesEntityExist(veh), veh
end

RegisterNetEvent('bnd_bike:server:rent', function(bikeIndex)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local bike = Config.Bikes[tonumber(bikeIndex) or 0]
    if not P or not bike then return end
    local station = nearestStation(playerPos(src), 4.0)
    if not station then return end

    local cid = P.PlayerData.citizenid
    local old = Rentals[cid]
    if old then
        if bikeExists(old) then
            return notify(src, '이미 빌린 자전거가 있어요. 먼저 반납해 주세요.', 'error')
        end
        Rentals[cid] = nil
        notify(src, '전에 빌린 자전거를 잃어버려서 그 보증금은 못 돌려받아요.', 'error', 7000)
    end

    local total = bike.fee + Config.Deposit
    if not P.Functions.RemoveMoney('cash', total, 'bnd-bike-rent') and not P.Functions.RemoveMoney('bank', total, 'bnd-bike-rent') then
        return notify(src, ('%d원 (이용료 %d원 + 보증금 %d원)이 필요해요.'):format(total, bike.fee, Config.Deposit), 'error')
    end
    Rentals[cid] = { src = src, model = bike.model, deposit = Config.Deposit }
    TriggerClientEvent('bnd_bike:client:spawn', src, bike.model, Stations[station])
    notify(src, ('%s 대여! 이용료 %d원 · 보증금 %d원 (아무 대여소에 반납하면 돌려받아요)'):format(bike.label, bike.fee, Config.Deposit), 'success', 8000)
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
    if not r then return notify(src, '빌린 자전거가 없어요.', 'error') end
    local pos = playerPos(src)
    if not nearestStation(pos, 8.0) then return notify(src, '대여소 앞에서 반납할 수 있어요.', 'error') end
    local exists, veh = bikeExists(r)
    if not exists or dist(GetEntityCoords(veh), pos) > 8.0 or GetEntityModel(veh) ~= GetHashKey(r.model) then
        return notify(src, '빌린 자전거를 가지고 와야 반납할 수 있어요.', 'error')
    end
    DeleteEntity(veh)
    Rentals[cid] = nil
    P.Functions.AddMoney('cash', r.deposit, 'bnd-bike-deposit')
    notify(src, ('반납 완료! 보증금 %d원을 돌려받았어요.'):format(r.deposit), 'success')
end)

AddEventHandler('playerDropped', function()
    local src = source
    for cid, r in pairs(Rentals) do
        if r.src == src then
            local exists, veh = bikeExists(r)
            if exists then DeleteEntity(veh) end
            Rentals[cid] = nil
        end
    end
end)
