-- 선누도 튜닝샵 (서버): 내 차인지 · 운전석인지 · 자리 근처인지 확인하고 값을 다시 계산해서 결제
local QBCore = exports['qb-core']:GetCoreObject()

local function notify(src, msg, kind) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', 6000) end
local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end
local function trim(p) return (tostring(p or ''):gsub('^%s+', ''):gsub('%s+$', '')) end

-- 차 옆에 있는 튜닝샵 사업체 직원 (손님 말고 다른 직원을 먼저) → src, 손님 본인이 직원이면 그다음
local function bizOf(s)
    if GetResourceState('bnd_group') ~= 'started' then return nil end
    local ok, id = pcall(function() return exports.bnd_group:BusinessOf(s) end)
    return ok and id or nil
end
local function staffNear(src, veh)
    local at, self = GetEntityCoords(veh), nil
    for _, s in ipairs(GetPlayers()) do
        s = tonumber(s)
        local ped = GetPlayerPed(s)
        if ped ~= 0 and #(GetEntityCoords(ped) - at) <= Config.StaffRange and bizOf(s) == Config.Business then
            if s ~= src then return s end
            self = s
        end
    end
    return self
end

-- 튜닝할 수 있는 차면 { veh, plate, model, price, P, staff }
local function myCar(src, net)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return nil end
    local ped = GetPlayerPed(src)
    local veh = NetworkGetEntityFromNetworkId(tonumber(net) or -1)
    if not veh or veh == 0 or not DoesEntityExist(veh) or GetPedInVehicleSeat(veh, -1) ~= ped then return nil, '내 차 운전석에서 할 수 있어요.' end
    local at, ok = GetEntityCoords(veh), false
    for _, s in ipairs(Config.Shops) do
        if #(at - vector3(s.pos.x, s.pos.y, s.pos.z)) <= Config.Range + 5.0 then ok = true break end
    end
    if not ok then return nil, '튜닝샵 자리에서 할 수 있어요.' end
    local plate = trim(GetVehicleNumberPlateText(veh))
    local row = MySQL.single.await('SELECT vehicle FROM player_vehicles WHERE plate = ? AND citizenid = ? LIMIT 1', { plate, P.PlayerData.citizenid })
    if not row then return nil, '내 이름으로 된 차만 튜닝할 수 있어요.' end
    local staff = staffNear(src, veh)
    if not staff then return nil, '튜닝샵 직원이 차 옆에 있어야 튜닝할 수 있어요.' end
    local info = QBCore.Shared.Vehicles[row.vehicle] or {}
    return { veh = veh, plate = plate, model = row.vehicle, price = tonumber(info.price) or 0, P = P, staff = staff }
end

-- 다른 모드용: 번호판으로 차 가치 { base = 차 값, tuning = 튜닝 가치, total = 합계 } (수리비 · 딜러 판매 · 주차장 요금)
--   튜닝은 차고에 저장된 모양(player_vehicles.mods) 기준 · 주인 없는 차면 nil
local function vehicleValue(plate)
    plate = trim(plate)
    if plate == '' then return nil end
    local row = MySQL.single.await('SELECT vehicle, mods FROM player_vehicles WHERE plate = ? LIMIT 1', { plate })
    if not row then return nil end
    local base = tonumber((QBCore.Shared.Vehicles[row.vehicle] or {}).price) or 0
    local ok, props = pcall(json.decode, row.mods or '')
    local tuning = BndTuningValue(base, ok and props or nil)
    return { base = base, tuning = tuning, total = base + tuning }
end
exports('VehicleValue', vehicleValue)
exports('Shops', function() return Config.Shops end)   -- 폐차 수리 (bnd_salvage) 자리

-- 열기: 차 값을 알려 줘요 (화면 값 계산용)
QBCore.Functions.CreateCallback('bnd_tuning:server:open', function(src, cb, net)
    local c, why = myCar(src, net)
    if not c then return cb({ ok = false, error = why }) end
    cb({ ok = true, price = c.price, plate = c.plate })
end)

-- 결제: 값은 서버가 다시 계산해요 (은행 → 모자라면 현금)
local Busy = {}
QBCore.Functions.CreateCallback('bnd_tuning:server:pay', function(src, cb, net, cart)
    if Busy[src] then return cb({ ok = false }) end
    Busy[src] = true
    local ok, res = pcall(function()
        local c, why = myCar(src, net)
        if not c then return { ok = false, error = why } end
        local cost = BndTuningCost(c.price, cart)
        if not cost then return { ok = false, error = '고른 튜닝을 다시 확인해 주세요.' } end
        if cost > 0 then
            local m = c.P.PlayerData.money
            local t = (m.bank or 0) >= cost and 'bank' or (m.cash or 0) >= cost and 'cash' or nil
            if not t or not c.P.Functions.RemoveMoney(t, cost, 'bnd-tuning-' .. c.plate) then
                return { ok = false, error = ('돈이 모자라요. (%s 필요)'):format(won(cost)) }
            end
        end
        -- 사업체 몫: 공용 계좌 → 꺼져 있으면 옆 직원 (손님 본인 차를 직원이 혼자 튜닝하면 몫 없음)
        local share = math.floor(cost * (Config.StaffShare or 0))
        if share > 0 then
            local ok2, put = pcall(function() return exports.bnd_group:BusinessDeposit(Config.Business, share, GetPlayerName(src), '튜닝 ' .. c.plate) end)
            if not (ok2 and put) and c.staff ~= src then
                local S = QBCore.Functions.GetPlayer(c.staff)
                if S then
                    S.Functions.AddMoney('bank', share, 'bnd-business-tuning')
                    notify(c.staff, ('튜닝 매출 %s이 들어왔어요.'):format(won(share)), 'success')
                end
            end
        end
        print(('[bnd_tuning] %s(%s) %s %s 튜닝 %s'):format(GetPlayerName(src) or src, c.P.PlayerData.citizenid, c.model, c.plate, won(cost)))
        return { ok = true, cost = cost, plate = c.plate }
    end)
    Busy[src] = nil
    if not ok then print('^1[bnd_tuning] ' .. tostring(res) .. '^7') return cb({ ok = false, error = '오류가 났어요. 다시 해 주세요.' }) end
    if res.ok then notify(src, ('튜닝 완료! %s을 냈어요.'):format(won(res.cost)), 'success') end
    cb(res)
end)

-- 관리자: 자리 저장  /tuningpoint 번호
QBCore.Commands.Add('tuningpoint', '튜닝샵 자리를 내 위치로 저장 (관리자)', {
    { name = '번호', help = ('1~%d (자리를 더 만들려면 config.lua 의 Config.Shops 에 추가)'):format(#Config.Shops) },
}, true, function(src, args)
    local n = tonumber(args[1])
    if not n or not Config.Shops[n] then return notify(src, ('번호는 1~%d 예요.'):format(#Config.Shops), 'error') end
    local ped = GetPlayerPed(src)
    local p, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local val = { x = p.x, y = p.y, z = p.z, w = h }
    local saved = GetResourceState('bnd_dev') == 'started' and pcall(function() return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), ('Shops.%d.pos'):format(n), val) end)
    if not saved then
        Config.Shops[n].pos = vector4(p.x, p.y, p.z, h)
        TriggerClientEvent('bnd_tuning:client:moved', -1, n, Config.Shops[n].pos)
        return notify(src, '자리를 바꿨어요. (bnd_dev 가 꺼져 있어서 재시작하면 돌아가요)', 'primary')
    end
    notify(src, ('%s 자리를 저장했어요.'):format(Config.Shops[n].name), 'success')
end, 'admin')

AddEventHandler('playerDropped', function() Busy[source] = nil end)
