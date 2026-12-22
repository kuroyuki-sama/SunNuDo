local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local Cars = {}       -- [citizenid] = { src, plate, net }
local LastTp = {}     -- [src] = 마지막 이동 시각

local function notify(src, m, t) TriggerClientEvent('QBCore:Notify', src, m, t or 'primary', 5000) end

local function isEms(P, needDuty)
    local j = P and P.PlayerData.job
    if not j or j.name ~= Config.Job then return false end
    if needDuty and not j.onduty then return false end
    return true
end

local function hospital(i) return Config.Hospitals[tonumber(i) or 0] end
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

-- 구급차 치우기
local function removeCar(cid, why)
    local c = Cars[cid]
    if not c then return end
    Cars[cid] = nil
    if c.net then
        local e = NetworkGetEntityFromNetworkId(c.net)
        if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
    end
    if why and c.src and GetPlayerName(c.src) then notify(c.src, why, 'error') end
    if c.src then TriggerClientEvent('bnd_ems:client:myCar', c.src, nil) end
end

local function cidOf(src) local P = QBCore.Functions.GetPlayer(src) return P and P.PlayerData.citizenid end

--------------------------------------------------------------------------------
-- 병원 사이 이동
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_ems:server:teleport', function(src, cb, from, to)
    local P = QBCore.Functions.GetPlayer(src)
    if not isEms(P, Config.TeleportNeedDuty) then
        return cb(false, Config.TeleportNeedDuty and '출근한 EMS 만 이동할 수 있어요.' or 'EMS 만 이동할 수 있어요.')
    end
    local a, b = hospital(from), hospital(to)
    if not a or not b or from == to then return cb(false, '갈 수 없는 병원이에요.') end
    if not near(src, a.desk, 8.0) then return cb(false, '병원 EMS 데스크에서만 이동할 수 있어요.') end
    if P.PlayerData.metadata.isdead then return cb(false, '기절한 상태에서는 이동할 수 없어요.') end
    local left = (LastTp[src] or 0) + Config.TeleportCooldown - os.time()
    if left > 0 then return cb(false, ('%d초 뒤에 다시 이동할 수 있어요.'):format(left)) end
    LastTp[src] = os.time()
    print(('[bnd_ems] %s 님이 %s → %s 이동'):format(GetPlayerName(src), a.name, b.name))
    cb(true)
end)

--------------------------------------------------------------------------------
-- 병원에서 출근 · 퇴근
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_ems:server:duty', function(hid)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local h = hospital(hid)
    if not isEms(P) or not h or not near(src, h.desk, 8.0) then return end
    local on = not P.PlayerData.job.onduty
    P.Functions.SetJobDuty(on)
    TriggerEvent('QBCore:Server:SetDuty', src, on)
    TriggerClientEvent('QBCore:Client:SetDuty', src, on)
    notify(src, on and ('%s 출근했어요. 호출을 받을 수 있어요.'):format(h.name) or '퇴근했어요.', on and 'success' or 'primary')
end)

--------------------------------------------------------------------------------
-- 구급차
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_ems:server:take', function(src, cb, hid)
    local P = QBCore.Functions.GetPlayer(src)
    local h = hospital(hid)
    if not isEms(P) then return cb(false, 'EMS 만 구급차를 받을 수 있어요.') end
    if Config.VehicleNeedDuty and not P.PlayerData.job.onduty then return cb(false, '병원 EMS 데스크에서 출근한 다음 꺼낼 수 있어요.') end
    if not h or not near(src, h.garage, 12.0) then return cb(false, '병원 주차장에서만 꺼낼 수 있어요.') end
    local cid = P.PlayerData.citizenid
    if Cars[cid] then removeCar(cid) end          -- 한 사람에 한 대: 예전 구급차는 치워요
    local plate = plateFor(cid)
    Cars[cid] = { src = src, plate = plate }
    cb(true, plate)
end)

RegisterNetEvent('bnd_ems:server:spawned', function(net)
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
            Entity(e).state:set('emsOwner', cid, true)
            Entity(e).state:set('emsPlate', c.plate, true)
        end
    end)
    TriggerClientEvent('bnd_ems:client:myCar', src, net)
end)

RegisterNetEvent('bnd_ems:server:return', function()
    local src = source
    local cid = cidOf(src)
    if cid and Cars[cid] then
        removeCar(cid)
        notify(src, '구급차를 반납했어요.', 'success')
    end
end)

-- 퇴근하거나 직업이 바뀌면 구급차가 사라져요
local function check(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local cid = P.PlayerData.citizenid
    if Cars[cid] and not isEms(P, Config.VehicleNeedDuty) then
        removeCar(cid, '근무가 끝나서 구급차를 병원에 반납했어요.')
    end
end
--------------------------------------------------------------------------------
-- 출근 장비 (무전기 · 붕대 · 손전등 · 소화기)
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

-- EMS 무전 채널에 자동으로 (무전기 아이템을 받은 다음)
function joinRadio(src)
    if (Config.RadioChannel or 0) <= 0 or GetResourceState('qb-radio') ~= 'started' then return end
    SetTimeout(1500, function() TriggerClientEvent('qb-radio:client:join', src, Config.RadioChannel) end)
end

-- 모자란 만큼 채워 줘요 · 가방이 무거우면 들어가는 만큼만 (전엔 AddItem 이 실패해도 받은 걸로 쳐서 '받았다'는데 안 들어왔어요)
local function giveMissing(src)
    local given, full = {}, {}
    for _, it in ipairs(Config.DutyItems or {}) do
        local need = (it.amount or 1) - countOf(src, it.name)
        if need > 0 and itemInfo(it.name) then
            local info = Config.WeaponAmmo and Config.WeaponAmmo[it.name] and { ammo = Config.WeaponAmmo[it.name] } or {}
            info.bnd_duty = true   -- 출근 장비 표시
            local n = need
            while n > 0 do
                local okC, can = pcall(function() return exports['qb-inventory']:CanAddItem(src, it.name, n) end)
                if not okC or can then break end
                n = n - 1
            end
            local okA, added = false, false
            if n > 0 then okA, added = pcall(function() return exports['qb-inventory']:AddItem(src, it.name, n, false, info, 'bnd_ems:duty') end) end
            if okA and added then
                given[#given + 1] = ('%s %d개'):format(itemInfo(it.name).label, n)
                pcall(function() TriggerClientEvent('qb-inventory:client:ItemBox', src, itemInfo(it.name), 'add', n) end)
            end
            if not (okA and added) or n < need then full[#full + 1] = itemInfo(it.name).label end
        end
    end
    if #full > 0 then notify(src, '가방이 무거워서 다 못 받았어요: ' .. table.concat(full, ', ') .. ' (가방을 비우고 다시 보급받으세요)', 'error') end
    return given
end

local function giveKit(src, P)
    if not inv() then return end
    local given = giveMissing(src)
    P.Functions.SetMetaData('bnd_ems_kit', true)
    joinRadio(src)
    if #given > 0 then notify(src, '근무 장비를 받았어요: ' .. table.concat(given, ', '), 'success') end
end

-- 병원 데스크에서 장비 다시 보급
local LastSupply = {}
RegisterNetEvent('bnd_ems:server:resupply', function(hid)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local h = hospital(hid)
    if not isEms(P, true) then return notify(src, '출근한 EMS 만 보급받을 수 있어요.', 'error') end
    if not h or not near(src, h.desk, 8.0) then return notify(src, '병원 EMS 데스크에서만 보급받을 수 있어요.', 'error') end
    local left = (LastSupply[src] or 0) + (Config.ResupplyCooldown or 60) - os.time()
    if left > 0 then return notify(src, ('%d초 뒤에 다시 보급받을 수 있어요.'):format(left), 'error') end
    LastSupply[src] = os.time()
    local given = inv() and giveMissing(src) or {}
    -- (EMS 는 총이 없어서 보통 건너뛰어요)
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
    TriggerClientEvent('bnd_ems:client:refill', src, Config.WeaponAmmo or {})
    local msg = '장비를 확인했어요.'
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
            pcall(function() exports['qb-inventory']:RemoveItem(src, it.name, n, false, 'bnd_ems:offduty') end)
            tries = tries + 1
            n = countOf(src, it.name)
        end
    end
    P.Functions.SetMetaData('bnd_ems_kit', false)
    TriggerClientEvent('qb-radio:client:leave', src)
    notify(src, '근무 장비를 반납했어요.', 'primary')
end

local function syncKit(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local on = isEms(P, true)
    local had = P.PlayerData.metadata and P.PlayerData.metadata.bnd_ems_kit
    if on and not had then giveKit(src, P)
    elseif on and had then joinRadio(src)
    elseif not on and had then takeKit(src, P) end
end
exports('SyncKit', syncKit)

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
            elseif not isEms(P, Config.VehicleNeedDuty) then
                removeCar(cid, '근무가 끝나서 구급차를 병원에 반납했어요.')
            elseif c.net then
                local e = NetworkGetEntityFromNetworkId(c.net)
                if not e or e == 0 or not DoesEntityExist(e) then
                    Cars[cid] = nil
                    TriggerClientEvent('bnd_ems:client:myCar', c.src, nil)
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
-- 환자 치료 키트
--------------------------------------------------------------------------------
local function charge(P, amount)
    if amount <= 0 then return true end
    if (P.PlayerData.money.cash or 0) >= amount then return P.Functions.RemoveMoney('cash', amount, 'bnd_ems-treat') end
    if (P.PlayerData.money.bank or 0) >= amount then return P.Functions.RemoveMoney('bank', amount, 'bnd_ems-treat') end
    return false
end
local function commas(n)
    local r = tostring(math.floor(n or 0)):reverse():gsub('(%d%d%d)', '%1,'):reverse()
    return (r:gsub('^,', ''))
end

CreateThread(function()
    Wait(1500)
    local T = Config.Treat
    if not T or not T.Item then return end
    QBCore.Functions.CreateUseableItem(T.Item, function(src)
        local P = QBCore.Functions.GetPlayer(src)
        if not isEms(P, true) then return notify(src, '치료 키트는 출근한 EMS 만 쓸 수 있어요.', 'error') end
        TriggerClientEvent('bnd_ems:client:treat', src)
    end)
end)

local Treating = {}
RegisterNetEvent('bnd_ems:server:treat', function(target)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local T = Config.Treat
    if not isEms(P, true) then return end
    if (Treating[src] or 0) > os.time() then return end
    Treating[src] = os.time() + 2
    target = tonumber(target) or src
    local TP = QBCore.Functions.GetPlayer(target)
    if not TP then return notify(src, '치료할 사람을 찾지 못했어요.', 'error') end
    if target ~= src then
        local a, b = GetPlayerPed(src), GetPlayerPed(target)
        if a == 0 or b == 0 or #(GetEntityCoords(a) - GetEntityCoords(b)) > (T.Range or 3.0) + 2.0 then
            return notify(src, '환자가 너무 멀어요.', 'error')
        end
    end
    local md = TP.PlayerData.metadata or {}
    if md.isdead or md.inlaststand then return notify(src, '기절한 사람은 치료 키트로 못 살려요. 기절 화면의 살리기를 써 주세요.', 'error') end
    local ok, removed = pcall(function() return exports['qb-inventory']:RemoveItem(src, T.Item, 1, false, 'bnd_ems-treat') end)
    if not ok or not removed then return notify(src, '치료 키트가 없어요.', 'error') end
    TriggerClientEvent('bnd_ems:client:healed', target, T.Heal or 100)
    if target == src then return notify(src, '치료 키트로 내 상처를 치료했어요.', 'success') end
    local fee = math.floor(T.Fee or 0)
    if fee > 0 and charge(TP, fee) then
        local pay = math.floor(fee * (T.EmsShare or 1.0))
        if pay > 0 then P.Functions.AddMoney('cash', pay, 'bnd_ems-treat') end
        notify(target, ('EMS 에게 치료받았어요. 치료비 %s원'):format(commas(fee)), 'success')
        notify(src, ('환자를 치료했어요. 받은 치료비 %s원'):format(commas(pay)), 'success')
    else
        notify(target, 'EMS 에게 치료받았어요.', 'success')
        notify(src, '환자를 치료했어요. (치료비를 낼 돈이 없어서 무료)', 'success')
    end
end)

--------------------------------------------------------------------------------
-- 관리자: 병원 자리 저장  /emspoint [병원번호] [desk|garage|spawn]
--------------------------------------------------------------------------------
local KINDS = { desk = 'vec4', garage = 'vec3', spawn = 'vec4' }
local KNAME = { desk = 'EMS 데스크', garage = '구급차 주차장', spawn = '구급차 나오는 자리' }

QBCore.Commands.Add('emspoint', 'EMS 병원 자리를 내 위치로 저장 (관리자)', {
    { name = '병원', help = '1 필박스 · 2 샌디 · 3 팔레토 (번호 없이 쓰면 목록)' },
    { name = '종류', help = 'desk (데스크) · garage (주차장) · spawn (구급차 자리)' },
}, false, function(src, args)
    local hid, kind = tonumber(args[1]), args[2]
    if not hid or not hospital(hid) or not KINDS[kind or ''] then
        for i, h in ipairs(Config.Hospitals) do notify(src, ('%d · %s'):format(i, h.name)) end
        return notify(src, '예: /emspoint 1 desk · /emspoint 1 garage · /emspoint 1 spawn (구급차 자리는 차에 타서)', 'primary')
    end
    local ped = GetPlayerPed(src)
    local veh = GetVehiclePedIsIn(ped, false)
    local ent = (kind == 'spawn' and veh ~= 0) and veh or ped
    local p, w = GetEntityCoords(ent), GetEntityHeading(ent)
    local val = { x = p.x, y = p.y, z = p.z }
    if KINDS[kind] == 'vec4' then val.w = w end
    local path = ('Hospitals.%d.%s'):format(hid, kind)
    local ok = GetResourceState('bnd_dev') == 'started' and pcall(function() return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), path, val) end)
    if not ok then
        -- bnd_dev 가 없으면 이번 서버 켜짐 동안만 바꿔요
        local h = hospital(hid)
        h[kind] = KINDS[kind] == 'vec4' and vector4(val.x, val.y, val.z, val.w) or vector3(val.x, val.y, val.z)
        TriggerClientEvent('bnd_ems:client:point', -1, hid, kind, val)
        notify(src, '저장은 안 되고 서버를 끌 때까지만 바뀌어요. (bnd_dev 를 켜 주세요)', 'error')
    end
    notify(src, ('%s · %s 를 지금 자리로 바꿨어요.'):format(hospital(hid).name, KNAME[kind]), 'success')
    print(('[bnd_ems] %s 님이 %s = %.2f, %.2f, %.2f, %.1f'):format(GetPlayerName(src), path, val.x, val.y, val.z, val.w or 0))
end, 'admin')
