local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local Cars = {}   -- [citizenid] = { src, plate, net }
local Tows = {}

local function notify(src, m, t) TriggerClientEvent('QBCore:Notify', src, m, t or 'primary', 5000) end

local function won(n)
    local s = tostring(math.floor(n or 0))
    local r = s:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
    return r .. '원'
end

local function isMechanic(P, needDuty)
    local j = P and P.PlayerData.job
    if not j or j.name ~= Config.Job then return false end
    if (j.grade.level or 0) < Config.MinGrade then return false end
    if needDuty and not j.onduty then return false end
    return true
end

local function plateFor(cid)
    local n = 0
    for i = 1, #cid do n = (n * 31 + cid:byte(i)) % 100000 end
    return (Config.PlatePrefix .. ('%05d'):format(n)):sub(1, 8)
end

local function removeCar(cid, why)
    local c = Cars[cid]
    if not c then return end
    Cars[cid] = nil
    if c.src then Tows[c.src] = nil end
    if c.net then
        local e = NetworkGetEntityFromNetworkId(c.net)
        if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
    end
    if why and c.src and GetPlayerName(c.src) then notify(c.src, why, 'error') end
    if c.src then TriggerClientEvent('bnd_mechanic:client:myCar', c.src, nil) end
end

--------------------------------------------------------------------------------
-- 렉카 (한 사람에 한 대)
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_mechanic:server:take', function(src, cb, mi)
    local P = QBCore.Functions.GetPlayer(src)
    if not isMechanic(P, Config.NeedDuty) then
        return cb(false, '출근한 교통정비공사 직원만 렉카를 꺼낼 수 있어요.')
    end
    local ped = GetPlayerPed(src)
    if ped == 0 or #(GetEntityCoords(ped) - Config.Garage) > 12.0 then
        return cb(false, '렉카 차고에서만 꺼낼 수 있어요.')
    end
    local m = Config.Models[tonumber(mi) or 1] or Config.Models[1]
    if not m then return cb(false, '꺼낼 수 있는 작업차가 없어요. (config.lua)') end
    local cid = P.PlayerData.citizenid
    if Cars[cid] then removeCar(cid) end
    local plate = plateFor(cid)
    Cars[cid] = { src = src, plate = plate }
    cb(true, plate, m.model)
end)

RegisterNetEvent('bnd_mechanic:server:spawned', function(net)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local cid = P and P.PlayerData.citizenid
    local c = cid and Cars[cid]
    if not c or c.src ~= src or type(net) ~= 'number' then return end
    c.net = net
    CreateThread(function()
        local t = GetGameTimer() + 5000
        local e = NetworkGetEntityFromNetworkId(net)
        while (not e or e == 0 or not DoesEntityExist(e)) and GetGameTimer() < t do
            Wait(100)
            e = NetworkGetEntityFromNetworkId(net)
        end
        if e and e ~= 0 and DoesEntityExist(e) then
            if GetResourceState('qb-vehiclekeys') == 'started' then
                pcall(function() exports['qb-vehiclekeys']:GiveKeys(src, c.plate) end)
            end
            Entity(e).state:set('mechanicOwner', cid, true)
            Entity(e).state:set('mechanicPlate', c.plate, true)
        end
    end)
    TriggerClientEvent('bnd_mechanic:client:myCar', src, net)
end)

RegisterNetEvent('bnd_mechanic:server:return', function()
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local cid = P and P.PlayerData.citizenid
    if cid and Cars[cid] then
        removeCar(cid)
        notify(src, '렉카를 반납했어요.', 'success')
    end
end)

-- 퇴근하거나 직업이 바뀌면 렉카가 사라져요
local function check(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local cid = P.PlayerData.citizenid
    if Cars[cid] and not isMechanic(P, Config.NeedDuty) then
        removeCar(cid, '근무가 끝나서 렉카를 차고에 반납했어요.')
    end
end
AddEventHandler('QBCore:Server:SetDuty', function(src) check(src) end)
AddEventHandler('QBCore:Server:OnJobUpdate', function(src) check(src) end)

AddEventHandler('playerDropped', function()
    local src = source
    for cid, c in pairs(Cars) do
        if c.src == src then removeCar(cid) end
    end
end)

--------------------------------------------------------------------------------
-- 수리  ·  수리비 계산은 price.lua 의 BndMechanicCost, 금액은 config.lua 의 Config.Cost
--------------------------------------------------------------------------------
-- 현금 먼저, 부족하면 통장에서 (bnd_taxi · bnd_metro 와 같은 방식)
local function charge(P, amount)
    if (P.PlayerData.money.cash or 0) >= amount then
        return P.Functions.RemoveMoney('cash', amount, 'bnd_mechanic-repair')
    end
    if (P.PlayerData.money.bank or 0) >= amount then
        return P.Functions.RemoveMoney('bank', amount, 'bnd_mechanic-repair')
    end
    return false
end

-- 수리비 · 견인비를 낼 손님 (수리기사 본인 제외)
--   1) 그 차에 타 있는 사람 (운전석 먼저)  2) 차 주인 (내 차로 등록된 사람, 접속 중이면)
--   ※ 근처에 서 있기만 한 모르는 사람에게는 청구하지 않아요
local function ownerOf(ent)
    local plate = GetVehicleNumberPlateText(ent)
    if not plate then return nil end
    plate = plate:gsub('^%s+', ''):gsub('%s+$', '')
    local ok, cid = pcall(function() return MySQL.scalar.await('SELECT citizenid FROM player_vehicles WHERE plate = ? LIMIT 1', { plate }) end)
    if not ok or not cid then return nil end
    return QBCore.Functions.GetPlayerByCitizenId(cid)
end

local function findPayer(mechSrc, ent, range)
    local mp = GetPlayerPed(mechSrc)
    for seat = -1, 6 do
        local ped = GetPedInVehicleSeat(ent, seat)
        if ped and ped ~= 0 and ped ~= mp then
            for _, id in ipairs(GetPlayers()) do
                id = tonumber(id)
                if id ~= mechSrc and GetPlayerPed(id) == ped then return QBCore.Functions.GetPlayer(id) end
            end
        end
    end
    local owner = ownerOf(ent)
    if owner and owner.PlayerData.source ~= mechSrc then
        if not range or range <= 0 then return owner end
        local op = GetPlayerPed(owner.PlayerData.source)
        if op ~= 0 and #(GetEntityCoords(op) - GetEntityCoords(ent)) <= range then return owner end
    end
    return nil
end

QBCore.Functions.CreateCallback('bnd_mechanic:server:repair', function(src, cb, net, tires)
    local P = QBCore.Functions.GetPlayer(src)
    if not isMechanic(P, Config.NeedDuty) then
        return cb(false, '출근한 교통정비공사 직원만 수리할 수 있어요.')
    end
    local ent = type(net) == 'number' and NetworkGetEntityFromNetworkId(net) or 0
    if not ent or ent == 0 or not DoesEntityExist(ent) then
        return cb(false, '수리할 차를 찾지 못했어요.')
    end
    local mp = GetPlayerPed(src)
    if mp == 0 or #(GetEntityCoords(mp) - GetEntityCoords(ent)) > Config.RepairRange + 4.0 then
        return cb(false, '차에서 너무 멀어요.')
    end

    -- 엔진 · 차체 체력은 서버가 직접 읽어서 계산해요 (타이어 수만 클라이언트가 알려줘요)
    local cost = BndMechanicCost(GetVehicleEngineHealth(ent), GetVehicleBodyHealth(ent), tires)
    if cost <= 0 then return cb(false, '고칠 곳이 없는 차예요.') end

    local payer = findPayer(src, ent)
    if not payer then
        if not Config.FreeIfNoPayer then return cb(false, '수리비를 낼 손님이 차 근처에 없어요.') end
        return cb(true, 0, 0)    -- 손님이 없으면 무료 수리
    end

    local psrc = payer.PlayerData.source
    if not charge(payer, cost) then
        notify(psrc, ('수리비 %s이 부족해요.'):format(won(cost)), 'error')
        return cb(false, ('손님이 수리비 %s을 낼 수 없어요.'):format(won(cost)))
    end
    notify(psrc, ('차량 수리비 %s을 냈어요.'):format(won(cost)), 'success')

    local pay = math.floor(cost * Config.MechanicShare)
    if pay > 0 then P.Functions.AddMoney('cash', pay, 'bnd_mechanic-repair') end
    cb(true, cost, pay)
end)

--------------------------------------------------------------------------------
-- 견인  ·  견인비 계산은 price.lua 의 BndTowCost, 금액은 config.lua 의 Config.TowFee
--------------------------------------------------------------------------------
local function blockedTow(ent)
    local st = Entity(ent).state
    for _, k in ipairs(Config.TowBlockStates) do
        if st[k] ~= nil then return true end
    end
    return false
end

QBCore.Functions.CreateCallback('bnd_mechanic:server:towStart', function(src, cb, net)
    local P = QBCore.Functions.GetPlayer(src)
    if not isMechanic(P, Config.NeedDuty) then
        return cb(false, '출근한 교통정비공사 직원만 견인할 수 있어요.')
    end
    local car = Cars[P.PlayerData.citizenid]
    local truck = car and car.net and NetworkGetEntityFromNetworkId(car.net) or 0
    if not truck or truck == 0 or not DoesEntityExist(truck) then
        return cb(false, '내 렉카로만 견인할 수 있어요.')
    end
    local ent = type(net) == 'number' and NetworkGetEntityFromNetworkId(net) or 0
    if not ent or ent == 0 or not DoesEntityExist(ent) then
        return cb(false, '견인할 차를 찾지 못했어요.')
    end
    if #(GetEntityCoords(truck) - GetEntityCoords(ent)) > Config.TowBehind + Config.TowRange + 6.0 then
        return cb(false, '차가 렉카에서 너무 멀어요.')
    end
    if GetPedInVehicleSeat(ent, -1) ~= 0 then
        return cb(false, '사람이 타고 있는 차는 견인할 수 없어요.')
    end
    if blockedTow(ent) then
        return cb(false, '직원 작업차는 견인할 수 없어요.')
    end
    Tows[src] = { net = net, t = os.time() }
    cb(true)
end)

-- 견인이 취소됐을 때 (걸기에 실패했거나 렉카가 사라짐): 정산 없이 정리
RegisterNetEvent('bnd_mechanic:server:towCancel', function()
    Tows[source] = nil
end)

-- 견인을 풀 때: 옮긴 거리로 견인비 정산
RegisterNetEvent('bnd_mechanic:server:towEnd', function(net, meters)
    local src = source
    local t = Tows[src]
    Tows[src] = nil
    if not t or t.net ~= net then return end

    local P = QBCore.Functions.GetPlayer(src)
    if not isMechanic(P, false) then return end
    local ent = NetworkGetEntityFromNetworkId(net)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return end

    -- 거리 검증: 걸어 둔 시간 동안 갈 수 있는 거리보다 많으면 잘라내요
    local elapsed = math.max(os.time() - t.t, 1)
    meters = math.max(0, math.min(tonumber(meters) or 0, elapsed * Config.MaxTowSpeed))
    local fee = BndTowCost(meters)

    local payer = findPayer(src, ent, Config.TowPayerRange)
    if not payer then
        return notify(src, ('견인을 마쳤지만 견인비를 낼 손님이 근처에 없어요. (견인비 %s)'):format(won(fee)), 'primary')
    end

    local psrc = payer.PlayerData.source
    if not charge(payer, fee) then
        notify(psrc, ('견인비 %s이 부족해요.'):format(won(fee)), 'error')
        return notify(src, ('손님이 견인비 %s을 낼 수 없어요.'):format(won(fee)), 'error')
    end
    notify(psrc, ('차량 견인비 %s을 냈어요.'):format(won(fee)), 'success')

    local pay = math.floor(fee * Config.MechanicShare)
    if pay > 0 then P.Functions.AddMoney('cash', pay, 'bnd_mechanic-tow') end
    notify(src, ('견인을 마쳤어요. 받은 견인비 %s (%.1fkm)'):format(won(pay), meters / 1000.0), 'success')
end)

AddEventHandler('playerDropped', function() Tows[source] = nil end)