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

-- 견적서: [Net ID] = { mech = 기사 src, total, payer = 손님 src, at }
local Quotes = {}
local function phoneOf(P) local ci = P and P.PlayerData.charinfo or {} return tostring(ci.phone or ''):gsub('%D', '') end
local function nameOf(P) local ci = P and P.PlayerData.charinfo or {} return (ci.lastname or '') .. (ci.firstname or '') end
local function fmtPhone(n) n = tostring(n or '') if #n == 10 then return n:sub(1, 3) .. '-' .. n:sub(4, 6) .. '-' .. n:sub(7) end if #n == 11 then return n:sub(1, 3) .. '-' .. n:sub(4, 7) .. '-' .. n:sub(8) end return n end

local function nearCar(src, net)
    local ent = type(net) == 'number' and NetworkGetEntityFromNetworkId(net) or 0
    if not ent or ent == 0 or not DoesEntityExist(ent) then return nil, '수리할 차를 찾지 못했어요.' end
    local mp = GetPlayerPed(src)
    if mp == 0 or #(GetEntityCoords(mp) - GetEntityCoords(ent)) > Config.RepairRange + 4.0 then return nil, '차에서 너무 멀어요.' end
    return ent
end

-- 1) 견적 내기 (손님에게도 문자로 보내요)
QBCore.Functions.CreateCallback('bnd_mechanic:server:quote', function(src, cb, net, tires)
    local P = QBCore.Functions.GetPlayer(src)
    if not isMechanic(P, Config.NeedDuty) then return cb(false, '출근한 교통정비공사 직원만 견적을 낼 수 있어요.') end
    local ent, err = nearCar(src, net)
    if not ent then return cb(false, err) end
    local q = BndMechanicQuote(GetVehicleEngineHealth(ent), GetVehicleBodyHealth(ent), tires, GetEntityModel(ent))
    if not q then return cb(false, '고칠 곳이 없는 차예요.') end
    local payer = findPayer(src, ent, Config.PayerRange)
    local plate = (GetVehicleNumberPlateText(ent) or ''):gsub('^%s+', ''):gsub('%s+$', '')
    Quotes[net] = { mech = src, total = q.total, payer = payer and payer.PlayerData.source or nil, at = os.time(), plate = plate }
    if payer then
        q.customer = nameOf(payer)
        local psrc = payer.PlayerData.source
        local body = ('[수리 견적서] 차량 %s\n엔진 %s · 차체 %s · 타이어 %d개 %s · 출장비 %s\n합계 %s\n담당 기사 %s (%s)\n수리가 끝나면 기사에게 송금해 주세요.'):format(
            plate, won(q.engine), won(q.body), q.tires, won(q.tire), won(q.base), won(q.total), nameOf(P), fmtPhone(phoneOf(P)))
        local num = phoneOf(payer)
        if num ~= '' and GetResourceState('bnd_phone') == 'started' then pcall(function() exports.bnd_phone:SendMessage('교통정비공사', num, body) end) end
        notify(psrc, ('수리 견적 %s이 나왔어요. (문자로 견적서를 보냈어요)'):format(won(q.total)), 'primary')
    end
    cb(true, q)
end)

-- 2) 견적대로 수리 (돈은 자동으로 안 빠져요 · 손님이 기사에게 송금)
QBCore.Functions.CreateCallback('bnd_mechanic:server:repair', function(src, cb, net, tires)
    local P = QBCore.Functions.GetPlayer(src)
    if not isMechanic(P, Config.NeedDuty) then
        return cb(false, '출근한 교통정비공사 직원만 수리할 수 있어요.')
    end
    local ent, err = nearCar(src, net)
    if not ent then return cb(false, err) end
    local q = Quotes[net]
    if not q or q.mech ~= src or os.time() - q.at > (Config.QuoteMinutes or 15) * 60 then
        return cb(false, '먼저 견적을 내 주세요. (차 옆에서 E)')
    end
    Quotes[net] = nil
    local total = q.total
    local payer = q.payer and QBCore.Functions.GetPlayer(q.payer)
    if payer then
        local body = ('[수리 완료] 차량 %s 수리가 끝났어요.\n견적 금액 %s 을 담당 기사 %s 에게 송금해 주세요.\n휴대폰 은행 › 송금 › %s'):format(q.plate, won(total), nameOf(P), fmtPhone(phoneOf(P)))
        local num = phoneOf(payer)
        if num ~= '' and GetResourceState('bnd_phone') == 'started' then pcall(function() exports.bnd_phone:SendMessage('교통정비공사', num, body) end) end
        notify(q.payer, ('수리가 끝났어요. 기사 %s 님에게 %s을 송금해 주세요. (%s)'):format(nameOf(P), won(total), fmtPhone(phoneOf(P))), 'primary', 10000)
    end
    -- 교통정비공사 MDT 업무 기록 (수리 · 타이어 · 수익 = 견적 금액)
    if GetResourceState('bnd_phone') == 'started' then
        pcall(function()
            exports.bnd_phone:TrafficStat(src, 'repair', 1)
            if (tonumber(tires) or 0) > 0 then exports.bnd_phone:TrafficStat(src, 'tires', math.min(4, math.floor(tonumber(tires)))) end
            if payer then exports.bnd_phone:TrafficStat(src, 'income', total) end
        end)
    end
    -- 서비스 호출로 온 수리면 호출을 완료로
    local call = assignedCall(src)
    if call and GetResourceState('bnd_phone') == 'started' then
        pcall(function() exports.bnd_phone:FinishRequest(call.id, '차량 수리가 끝났어요. 견적 금액을 기사에게 송금해 주세요.') end)
    end
    cb(true, total, payer and nameOf(payer) or nil)
end)

AddEventHandler('playerDropped', function()
    local src = source
    for net, q in pairs(Quotes) do if q.mech == src then Quotes[net] = nil end end
end)
