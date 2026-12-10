local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local Cars = {}       -- [citizenid] = { src, plate, net }
local LastTp = {}     -- [src] = 마지막 이동 시각

local function notify(src, m, t) TriggerClientEvent('QBCore:Notify', src, m, t or 'primary', 5000) end

local function isStaff(P, needDuty)
    local j = P and P.PlayerData.job
    if not j or j.name ~= Config.Job then return false end
    if needDuty and not j.onduty then return false end
    return true
end

local function station(i) return Config.Stations[tonumber(i) or 0] end
local function v3(p) return vector3(p.x, p.y, p.z) end
local function near(src, p, r)
    local ped = GetPlayerPed(src)
    if ped == 0 then return false end
    return #(GetEntityCoords(ped) - v3(p)) < r
end

local function plateFor(cid)
    local n = 0
    for i = 1, #cid do n = (n * 31 + cid:byte(i)) % 100000 end
    return (Config.PlatePrefix .. ('%05d'):format(n)):sub(1, 8)
end

-- 작업차 치우기
local function removeCar(cid, why)
    local c = Cars[cid]
    if not c then return end
    Cars[cid] = nil
    if c.net then
        local e = NetworkGetEntityFromNetworkId(c.net)
        if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
    end
    if why and c.src and GetPlayerName(c.src) then notify(c.src, why, 'error') end
    if c.src then TriggerClientEvent('bnd_traffic:client:myCar', c.src, nil) end
end

local function cidOf(src) local P = QBCore.Functions.GetPlayer(src) return P and P.PlayerData.citizenid end

--------------------------------------------------------------------------------
-- 기지 사이 이동
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_traffic:server:teleport', function(src, cb, from, to)
    local P = QBCore.Functions.GetPlayer(src)
    if not isStaff(P, Config.TeleportNeedDuty) then
        return cb(false, Config.TeleportNeedDuty and '출근한 교통정비공사 직원만 이동할 수 있어요.' or '교통정비공사 직원만 이동할 수 있어요.')
    end
    local a, b = station(from), station(to)
    if not a or not b or from == to then return cb(false, '갈 수 없는 기지이에요.') end
    if not near(src, a.desk, 8.0) then return cb(false, '기지 기지 데스크에서만 이동할 수 있어요.') end
    if P.PlayerData.metadata.isdead then return cb(false, '기절한 상태에서는 이동할 수 없어요.') end
    local left = (LastTp[src] or 0) + Config.TeleportCooldown - os.time()
    if left > 0 then return cb(false, ('%d초 뒤에 다시 이동할 수 있어요.'):format(left)) end
    LastTp[src] = os.time()
    print(('[bnd_traffic] %s 님이 %s → %s 이동'):format(GetPlayerName(src), a.name, b.name))
    cb(true)
end)

--------------------------------------------------------------------------------
-- 기지에서 출근 · 퇴근
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_traffic:server:duty', function(hid)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local h = station(hid)
    if not isStaff(P) or not h or not near(src, h.desk, 8.0) then return end
    local on = not P.PlayerData.job.onduty
    P.Functions.SetJobDuty(on)
    TriggerEvent('QBCore:Server:SetDuty', src, on)
    TriggerClientEvent('QBCore:Client:SetDuty', src, on)
    notify(src, on and ('%s 출근했어요. 호출을 받을 수 있어요.'):format(h.name) or '퇴근했어요.', on and 'success' or 'primary')
end)

--------------------------------------------------------------------------------
-- 작업차
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_traffic:server:take', function(src, cb, hid, mi)
    local P = QBCore.Functions.GetPlayer(src)
    local h = station(hid)
    if not isStaff(P) then return cb(false, '교통정비공사 직원만 작업차를 받을 수 있어요.') end
    if Config.VehicleNeedDuty and not P.PlayerData.job.onduty then return cb(false, '기지 기지 데스크에서 출근한 다음 꺼낼 수 있어요.') end
    if not h or not near(src, h.garage, 12.0) then return cb(false, '기지 주차장에서만 꺼낼 수 있어요.') end
    local cid = P.PlayerData.citizenid
    if Cars[cid] then removeCar(cid) end          -- 한 사람에 한 대: 예전 작업차는 치워요
    local list = h.vehicles or Config.VehicleModels or {}
    local m = list[tonumber(mi) or 1] or list[1]
    if not m then return cb(false, '고를 수 있는 작업차가 없어요. (config.lua)') end
    local plate = plateFor(cid)
    Cars[cid] = { src = src, plate = plate, model = m.model }
    cb(true, plate, m.model)
end)

RegisterNetEvent('bnd_traffic:server:spawned', function(net)
    local src = source
    local cid = cidOf(src)
    local c = cid and Cars[cid]
    if not c or c.src ~= src or type(net) ~= 'number' then return end
    c.net = net
    CreateThread(function()
        local t = GetGameTimer() + 5000
        local e = NetworkGetEntityFromNetworkId(net)
        while (not e or e == 0 or not DoesEntityExist(e)) and GetGameTimer() < t do Wait(100) e = NetworkGetEntityFromNetworkId(net) end
        if e and e ~= 0 and DoesEntityExist(e) then
            -- 차 키 (서버에서 바로 줘요: 거리 제한 없이 확실하게)
            if GetResourceState('qb-vehiclekeys') == 'started' then
                pcall(function() exports['qb-vehiclekeys']:GiveKeys(src, c.plate) end)
            end
            Entity(e).state:set('trafficOwner', cid, true)
            Entity(e).state:set('trafficPlate', c.plate, true)
        end
    end)
    TriggerClientEvent('bnd_traffic:client:myCar', src, net)
end)

RegisterNetEvent('bnd_traffic:server:return', function()
    local src = source
    local cid = cidOf(src)
    if cid and Cars[cid] then
        removeCar(cid)
        notify(src, '작업차를 반납했어요.', 'success')
    end
end)

-- 퇴근하거나 직업이 바뀌면 작업차가 사라져요
local function check(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local cid = P.PlayerData.citizenid
    if Cars[cid] and not isStaff(P, Config.VehicleNeedDuty) then
        removeCar(cid, '근무가 끝나서 작업차를 기지에 반납했어요.')
    end
end
--------------------------------------------------------------------------------
-- 출근 장비 (권총 · 테이저건 · 수갑)
--------------------------------------------------------------------------------
local function inv() return GetResourceState('qb-inventory') == 'started' end
local function itemInfo(name)
    local items = QBCore.Shared and QBCore.Shared.Items
    if not items then pcall(function() items = exports['qb-core']:GetShared('Items') end) end
    return items and items[name]
end
local function countOf(src, name)
    local ok, n = pcall(function() return exports['qb-inventory']:GetItemCount(src, name) end)
    return ok and tonumber(n) or 0
end

-- 교통정비공사 무전 채널에 자동으로 (무전기 아이템을 받은 다음)
function joinRadio(src)
    if (Config.RadioChannel or 0) <= 0 or GetResourceState('qb-radio') ~= 'started' then return end
    SetTimeout(1500, function() TriggerClientEvent('qb-radio:client:join', src, Config.RadioChannel) end)
end

local function giveMissing(src)
    local given = {}
    for _, it in ipairs(Config.DutyItems or {}) do
        local need = (it.amount or 1) - countOf(src, it.name)
        if need > 0 and itemInfo(it.name) then
            local info = Config.WeaponAmmo and Config.WeaponAmmo[it.name] and { ammo = Config.WeaponAmmo[it.name] } or nil
            local ok = pcall(function() exports['qb-inventory']:AddItem(src, it.name, need, false, info, 'bnd_traffic:duty') end)
            if ok then
                given[#given + 1] = itemInfo(it.name).label
                pcall(function() TriggerClientEvent('qb-inventory:client:ItemBox', src, itemInfo(it.name), 'add', need) end)
            end
        end
    end
    return given
end

local function giveKit(src, P)
    if not inv() then return end
    local given = giveMissing(src)
    P.Functions.SetMetaData('bnd_traffic_kit', true)
    joinRadio(src)
    if #given > 0 then notify(src, '근무 장비를 받았어요: ' .. table.concat(given, ', '), 'success') end
end

-- 기지 데스크에서 탄약 · 장비 다시 보급
local LastSupply = {}
RegisterNetEvent('bnd_traffic:server:resupply', function(hid)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local h = station(hid)
    if not isStaff(P, true) then return notify(src, '출근한 교통정비공사 직원만 보급받을 수 있어요.', 'error') end
    if not h or not near(src, h.desk, 8.0) then return notify(src, '기지 데스크에서만 보급받을 수 있어요.', 'error') end
    local left = (LastSupply[src] or 0) + (Config.ResupplyCooldown or 60) - os.time()
    if left > 0 then return notify(src, ('%d초 뒤에 다시 보급받을 수 있어요.'):format(left), 'error') end
    LastSupply[src] = os.time()
    local given = inv() and giveMissing(src) or {}
    -- 가방에 있는 교통정비공사 총의 탄을 가득 채워요
    local items = P.PlayerData.items or {}
    local filled = 0
    for _, it in pairs(items) do
        local max = it and Config.WeaponAmmo and Config.WeaponAmmo[it.name]
        if max then
            it.info = type(it.info) == 'table' and it.info or {}
            it.info.ammo = max
            filled = filled + 1
        end
    end
    if filled > 0 then P.Functions.SetPlayerData('items', items) end
    TriggerClientEvent('bnd_traffic:client:refill', src, Config.WeaponAmmo or {})
    local msg = filled > 0 and '장비를 채웠어요.' or '장비를 확인했어요.'
    if #given > 0 then msg = msg .. ' · 받은 장비: ' .. table.concat(given, ', ') end
    notify(src, msg, 'success')
end)
AddEventHandler('playerDropped', function() LastSupply[source] = nil end)

local function takeKit(src, P)
    if not inv() or not Config.TakeBackItems then return end
    for _, it in ipairs(Config.DutyItems or {}) do
        local tries = 0
        local n = countOf(src, it.name)
        while n > 0 and tries < 10 do
            pcall(function() exports['qb-inventory']:RemoveItem(src, it.name, n, false, 'bnd_traffic:offduty') end)
            tries = tries + 1
            n = countOf(src, it.name)
        end
    end
    P.Functions.SetMetaData('bnd_traffic_kit', false)
    TriggerClientEvent('qb-radio:client:leave', src)
    notify(src, '근무 장비를 반납했어요.', 'primary')
end

local function syncKit(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local on = isStaff(P, true)
    local had = P.PlayerData.metadata and P.PlayerData.metadata.bnd_traffic_kit
    if on and not had then giveKit(src, P)
    elseif on and had then joinRadio(src)
    elseif not on and had then takeKit(src, P) end
end
exports('SyncKit', syncKit)

-- 다른 모드에서 쓰는 것 (bnd_taxi: 내 택시인지 확인)
--   exports.bnd_traffic:GetCar(citizenid) → { net, model, plate, src } 또는 nil
exports('GetCar', function(cid)
    local c = Cars[cid]
    if not c then return nil end
    return { net = c.net, model = c.model, plate = c.plate, src = c.src }
end)

AddEventHandler('QBCore:Server:SetDuty', function(src) check(src) SetTimeout(300, function() syncKit(src) end) end)
AddEventHandler('QBCore:Server:OnJobUpdate', function(src) check(src) SetTimeout(300, function() syncKit(src) end) end)
AddEventHandler('QBCore:Server:PlayerLoaded', function(P)
    local src = P and P.PlayerData and P.PlayerData.source
    if src then SetTimeout(5000, function() syncKit(src) end) end
end)

local function dropped(src)
    LastTp[src] = nil
    for cid, c in pairs(Cars) do if c.src == src then removeCar(cid) end end
end
AddEventHandler('playerDropped', function() dropped(source) end)
AddEventHandler('QBCore:Server:OnPlayerUnload', function(src) dropped(src) end)

-- 혹시 놓친 경우를 위해 가끔 확인 (부서진 차 · 나간 사람 정리)
CreateThread(function()
    while true do
        Wait(15000)
        for cid, c in pairs(Cars) do
            local P = QBCore.Functions.GetPlayer(c.src)
            if not P or P.PlayerData.citizenid ~= cid then
                removeCar(cid)
            elseif not isStaff(P, Config.VehicleNeedDuty) then
                removeCar(cid, '근무가 끝나서 작업차를 기지에 반납했어요.')
            elseif c.net then
                local e = NetworkGetEntityFromNetworkId(c.net)
                if not e or e == 0 or not DoesEntityExist(e) then
                    Cars[cid] = nil
                    TriggerClientEvent('bnd_traffic:client:myCar', c.src, nil)
                end
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    for cid in pairs(Cars) do removeCar(cid) end
end)

--------------------------------------------------------------------------------
-- 관리자: 기지 자리 저장  /trafficpoint [기지번호] [desk|garage|spawn]
--------------------------------------------------------------------------------
local KINDS = { desk = 'vec4', garage = 'vec3', spawn = 'vec4' }
local KNAME = { desk = '기지 데스크', garage = '작업차 주차장', spawn = '작업차 나오는 자리' }

QBCore.Commands.Add('trafficpoint', '기지 자리를 내 위치로 저장 (관리자)', {
    { name = '기지', help = '1 택시 회사 · 2 Hayes 정비소 (번호 없이 쓰면 목록)' },
    { name = '종류', help = 'desk (데스크) · garage (주차장) · spawn (작업차 자리)' },
}, false, function(src, args)
    local hid, kind = tonumber(args[1]), args[2]
    if not hid or not station(hid) or not KINDS[kind or ''] then
        for i, h in ipairs(Config.Stations) do notify(src, ('%d · %s'):format(i, h.name)) end
        return notify(src, '예: /trafficpoint 1 desk · /trafficpoint 1 garage · /trafficpoint 1 spawn (작업차 자리는 차에 타서)', 'primary')
    end
    local ped = GetPlayerPed(src)
    local veh = GetVehiclePedIsIn(ped, false)
    local ent = (kind == 'spawn' and veh ~= 0) and veh or ped
    local p, w = GetEntityCoords(ent), GetEntityHeading(ent)
    local val = { x = p.x, y = p.y, z = p.z }
    if KINDS[kind] == 'vec4' then val.w = w end
    local path = ('Stations.%d.%s'):format(hid, kind)
    local ok = GetResourceState('bnd_dev') == 'started' and pcall(function() return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), path, val) end)
    if not ok then
        -- bnd_dev 가 없으면 이번 서버 켜짐 동안만 바꿔요
        local h = station(hid)
        h[kind] = KINDS[kind] == 'vec4' and vector4(val.x, val.y, val.z, val.w) or vector3(val.x, val.y, val.z)
        TriggerClientEvent('bnd_traffic:client:point', -1, hid, kind, val)
        notify(src, '저장은 안 되고 서버를 끌 때까지만 바뀌어요. (bnd_dev 를 켜 주세요)', 'error')
    end
    notify(src, ('%s · %s 를 지금 자리로 바꿨어요.'):format(station(hid).name, KNAME[kind]), 'success')
    print(('[bnd_traffic] %s 님이 %s = %.2f, %.2f, %.2f, %.1f'):format(GetPlayerName(src), path, val.x, val.y, val.z, val.w or 0))
end, 'admin')
