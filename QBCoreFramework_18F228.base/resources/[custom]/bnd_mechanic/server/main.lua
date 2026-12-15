local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)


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

-- 수리비를 낼 손님 (수리기사 본인 제외)
--   0) 나에게 배정된 '차량 수리' 호출을 한 사람  1) 그 차에 타 있는 사람 (운전석 먼저)  2) 차 주인 (접속 중, 근처에 있으면)
--   ※ 근처에 서 있기만 한 모르는 사람에게는 청구하지 않아요
local function ownerOf(ent)
    local plate = GetVehicleNumberPlateText(ent)
    if not plate then return nil end
    plate = plate:gsub('^%s+', ''):gsub('%s+$', '')
    local ok, cid = pcall(function() return MySQL.scalar.await('SELECT citizenid FROM player_vehicles WHERE plate = ? LIMIT 1', { plate }) end)
    if not ok or not cid then return nil end
    return QBCore.Functions.GetPlayerByCitizenId(cid)
end

-- 휴대폰 서비스 앱에서 나에게 배정된 수리 호출 (호출한 사람 · 호출 번호)
local function assignedCall(mechSrc)
    if GetResourceState('bnd_phone') ~= 'started' then return nil end
    local ok, r = pcall(function() return exports.bnd_phone:GetAssignedRequest(mechSrc, Config.ServiceId, Config.ServiceReason) end)
    if ok and type(r) == 'table' and r.src then return r end
    return nil
end

local function findPayer(mechSrc, ent, range)
    -- 0) 나를 부른 손님이 차 근처(20m)에 있으면 그 손님이 내요
    local call = assignedCall(mechSrc)
    if call then
        local cp = GetPlayerPed(call.src)
        if cp ~= 0 and #(GetEntityCoords(cp) - GetEntityCoords(ent)) <= (Config.CallerRange or 20.0) then
            return QBCore.Functions.GetPlayer(call.src), call
        end
    end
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
    local cost = BndMechanicCost(GetVehicleEngineHealth(ent), GetVehicleBodyHealth(ent), tires, GetEntityModel(ent))
    if cost <= 0 then return cb(false, '고칠 곳이 없는 차예요.') end

    local payer, call = findPayer(src, ent)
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
    -- 교통정비공사 MDT 업무 기록 (수리 · 타이어 · 수익)
    if GetResourceState('bnd_phone') == 'started' then
        pcall(function()
            exports.bnd_phone:TrafficStat(src, 'repair', 1)
            if (tonumber(tires) or 0) > 0 then exports.bnd_phone:TrafficStat(src, 'tires', math.min(4, math.floor(tonumber(tires)))) end
            if pay > 0 then exports.bnd_phone:TrafficStat(src, 'income', pay) end
        end)
    end
    -- 서비스 호출로 온 수리면 호출을 완료로
    if call and GetResourceState('bnd_phone') == 'started' then
        pcall(function() exports.bnd_phone:FinishRequest(call.id, '차량 수리가 끝났어요. 이용해 주셔서 고마워요.') end)
    end
    cb(true, cost, pay)
end)

