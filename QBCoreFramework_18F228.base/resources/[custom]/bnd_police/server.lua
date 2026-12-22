local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local Cars = {}       -- [citizenid] = { src, plate, net }
local LastTp = {}     -- [src] = 마지막 이동 시각

local function notify(src, m, t) TriggerClientEvent('QBCore:Notify', src, m, t or 'primary', 5000) end

local function isCop(P, needDuty)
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

-- 경찰차 치우기
local function removeCar(cid, why)
    local c = Cars[cid]
    if not c then return end
    Cars[cid] = nil
    if c.net then
        local e = NetworkGetEntityFromNetworkId(c.net)
        if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
    end
    if why and c.src and GetPlayerName(c.src) then notify(c.src, why, 'error') end
    if c.src then TriggerClientEvent('bnd_police:client:myCar', c.src, nil) end
end

local function cidOf(src) local P = QBCore.Functions.GetPlayer(src) return P and P.PlayerData.citizenid end

--------------------------------------------------------------------------------
-- 경찰서 사이 이동
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_police:server:teleport', function(src, cb, from, to)
    local P = QBCore.Functions.GetPlayer(src)
    if not isCop(P, Config.TeleportNeedDuty) then
        return cb(false, Config.TeleportNeedDuty and '출근한 경찰만 이동할 수 있어요.' or '경찰만 이동할 수 있어요.')
    end
    local a, b = station(from), station(to)
    if not a or not b or from == to then return cb(false, '갈 수 없는 경찰서이에요.') end
    if not near(src, a.desk, 8.0) then return cb(false, '경찰서 경찰 데스크에서만 이동할 수 있어요.') end
    if P.PlayerData.metadata.isdead then return cb(false, '기절한 상태에서는 이동할 수 없어요.') end
    local left = (LastTp[src] or 0) + Config.TeleportCooldown - os.time()
    if left > 0 then return cb(false, ('%d초 뒤에 다시 이동할 수 있어요.'):format(left)) end
    LastTp[src] = os.time()
    print(('[bnd_police] %s 님이 %s → %s 이동'):format(GetPlayerName(src), a.name, b.name))
    cb(true)
end)

--------------------------------------------------------------------------------
-- 경찰서에서 출근 · 퇴근
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_police:server:duty', function(hid)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local h = station(hid)
    if not isCop(P) or not h or not near(src, h.desk, 8.0) then return end
    local on = not P.PlayerData.job.onduty
    P.Functions.SetJobDuty(on)
    TriggerEvent('QBCore:Server:SetDuty', src, on)
    TriggerClientEvent('QBCore:Client:SetDuty', src, on)
    notify(src, on and ('%s 출근했어요. 호출을 받을 수 있어요.'):format(h.name) or '퇴근했어요.', on and 'success' or 'primary')
end)

--------------------------------------------------------------------------------
-- 경찰차
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_police:server:take', function(src, cb, hid, mi)
    local P = QBCore.Functions.GetPlayer(src)
    local h = station(hid)
    if not isCop(P) then return cb(false, '경찰만 경찰차를 받을 수 있어요.') end
    if Config.VehicleNeedDuty and not P.PlayerData.job.onduty then return cb(false, '경찰서 경찰 데스크에서 출근한 다음 꺼낼 수 있어요.') end
    if not h or not near(src, h.garage, 12.0) then return cb(false, '경찰서 주차장에서만 꺼낼 수 있어요.') end
    local cid = P.PlayerData.citizenid
    if Cars[cid] then removeCar(cid) end          -- 한 사람에 한 대: 예전 경찰차는 치워요
    local m = Config.VehicleModels[tonumber(mi) or 1] or Config.VehicleModels[1]
    if not m then return cb(false, '고를 수 있는 경찰차가 없어요. (config.lua)') end
    local plate = plateFor(cid)
    Cars[cid] = { src = src, plate = plate }
    cb(true, plate, m.model)
end)

RegisterNetEvent('bnd_police:server:spawned', function(net)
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
            Entity(e).state:set('policeOwner', cid, true)
            Entity(e).state:set('policePlate', c.plate, true)
        end
    end)
    TriggerClientEvent('bnd_police:client:myCar', src, net)
end)

RegisterNetEvent('bnd_police:server:return', function()
    local src = source
    local cid = cidOf(src)
    if cid and Cars[cid] then
        removeCar(cid)
        notify(src, '경찰차를 반납했어요.', 'success')
    end
end)

-- 퇴근하거나 직업이 바뀌면 경찰차가 사라져요
local function check(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local cid = P.PlayerData.citizenid
    if Cars[cid] and not isCop(P, Config.VehicleNeedDuty) then
        removeCar(cid, '근무가 끝나서 경찰차를 경찰서에 반납했어요.')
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

-- 경찰 무전 채널에 자동으로 (무전기 아이템을 받은 다음)
function joinRadio(src)
    if (Config.RadioChannel or 0) <= 0 or GetResourceState('qb-radio') ~= 'started' then return end
    SetTimeout(1500, function() TriggerClientEvent('qb-radio:client:join', src, Config.RadioChannel) end)
end

local function giveMissing(src)
    local given = {}
    for _, it in ipairs(Config.DutyItems or {}) do
        local need = (it.amount or 1) - countOf(src, it.name)
        if need > 0 and itemInfo(it.name) then
            local info = Config.WeaponAmmo and Config.WeaponAmmo[it.name] and { ammo = Config.WeaponAmmo[it.name] } or {}
            info.bnd_duty = true   -- 출근 장비 표시 (압수품 판매에서 빼요)
            local ok = pcall(function() exports['qb-inventory']:AddItem(src, it.name, need, false, info, 'bnd_police:duty') end)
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
    P.Functions.SetMetaData('bnd_police_kit', true)
    joinRadio(src)
    if #given > 0 then notify(src, '근무 장비를 받았어요: ' .. table.concat(given, ', '), 'success') end
end

-- 경찰서 데스크에서 탄약 · 장비 다시 보급
local LastSupply = {}
RegisterNetEvent('bnd_police:server:resupply', function(hid)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local h = station(hid)
    if not isCop(P, true) then return notify(src, '출근한 경찰만 보급받을 수 있어요.', 'error') end
    if not h or not near(src, h.desk, 8.0) then return notify(src, '경찰서 데스크에서만 보급받을 수 있어요.', 'error') end
    local left = (LastSupply[src] or 0) + (Config.ResupplyCooldown or 60) - os.time()
    if left > 0 then return notify(src, ('%d초 뒤에 다시 보급받을 수 있어요.'):format(left), 'error') end
    LastSupply[src] = os.time()
    local given = inv() and giveMissing(src) or {}
    -- 가방에 있는 경찰 총의 탄을 가득 채워요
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
    TriggerClientEvent('bnd_police:client:refill', src, Config.WeaponAmmo or {})
    local msg = filled > 0 and '탄약을 가득 채웠어요.' or '보급할 총이 없어요.'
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
            pcall(function() exports['qb-inventory']:RemoveItem(src, it.name, n, false, 'bnd_police:offduty') end)
            tries = tries + 1
            n = countOf(src, it.name)
        end
    end
    P.Functions.SetMetaData('bnd_police_kit', false)
    TriggerClientEvent('qb-radio:client:leave', src)
    notify(src, '근무 장비를 반납했어요.', 'primary')
end

local function syncKit(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local on = isCop(P, true)
    local had = P.PlayerData.metadata and P.PlayerData.metadata.bnd_police_kit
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
            elseif not isCop(P, Config.VehicleNeedDuty) then
                removeCar(cid, '근무가 끝나서 경찰차를 경찰서에 반납했어요.')
            elseif c.net then
                local e = NetworkGetEntityFromNetworkId(c.net)
                if not e or e == 0 or not DoesEntityExist(e) then
                    Cars[cid] = nil
                    TriggerClientEvent('bnd_police:client:myCar', c.src, nil)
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
-- 관리자: 경찰서 자리 저장  /policepoint [경찰서번호] [desk|garage|spawn]
--------------------------------------------------------------------------------
local KINDS = { desk = 'vec4', garage = 'vec3', spawn = 'vec4' }
local KNAME = { desk = '경찰 데스크', garage = '경찰차 주차장', spawn = '경찰차 나오는 자리' }

QBCore.Commands.Add('policepoint', '경찰서 자리를 내 위치로 저장 (관리자)', {
    { name = '경찰서', help = '1 미션로우 · 2 샌디 · 3 팔레토 (번호 없이 쓰면 목록)' },
    { name = '종류', help = 'desk (데스크) · garage (주차장) · spawn (경찰차 자리)' },
}, false, function(src, args)
    local hid, kind = tonumber(args[1]), args[2]
    if not hid or not station(hid) or not KINDS[kind or ''] then
        for i, h in ipairs(Config.Stations) do notify(src, ('%d · %s'):format(i, h.name)) end
        return notify(src, '예: /policepoint 1 desk · /policepoint 1 garage · /policepoint 1 spawn (경찰차 자리는 차에 타서)', 'primary')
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
        TriggerClientEvent('bnd_police:client:point', -1, hid, kind, val)
        notify(src, '저장은 안 되고 서버를 끌 때까지만 바뀌어요. (bnd_dev 를 켜 주세요)', 'error')
    end
    notify(src, ('%s · %s 를 지금 자리로 바꿨어요.'):format(station(hid).name, KNAME[kind]), 'success')
    print(('[bnd_police] %s 님이 %s = %.2f, %.2f, %.2f, %.1f'):format(GetPlayerName(src), path, val.x, val.y, val.z, val.w or 0))
end, 'admin')

--------------------------------------------------------------------------------
-- 신고 추적 (지도 아이콘이 용의자를 따라다녀요)
--   exports.bnd_police:TrackSuspect(용의자src, 제목, 내용, 초)
--------------------------------------------------------------------------------
local Tracks, NextTrack = {}, 0
local Incidents = {}   -- 출동 기록 (경찰 앱에서 봐요) [id] = { title, msg, x, y, z, at, src, status, responders }

local function dutyCops()
    local list = {}
    for s, P in pairs(QBCore.Functions.GetQBPlayers()) do
        local j = P.PlayerData.job or {}
        if j.onduty and (j.name == Config.Job or j.type == 'leo') then list[#list + 1] = s end
    end
    return list
end

local function trackSuspect(src, title, msg, seconds)
    src = tonumber(src)
    if not src or not GetPlayerName(src) then return false end
    title = tostring(title or '신고')
    seconds = tonumber(seconds) or Config.TrackSeconds
    local now = os.time()
    local found
    for id, t in pairs(Tracks) do
        if t.src == src and t.title == title then found = id t.untilT = math.max(t.untilT, now + seconds) end
    end
    local c = GetEntityCoords(GetPlayerPed(src))
    if not found then
        NextTrack = NextTrack + 1
        found = NextTrack
        Tracks[found] = { src = src, title = title, untilT = now + seconds }
        Incidents[found] = { id = found, title = title, msg = tostring(msg or ''), x = c.x + 0.0, y = c.y + 0.0, z = c.z + 0.0, at = now, src = src, status = 'open', responders = {} }
        for _, cop in ipairs(dutyCops()) do
            if cop ~= src then TriggerClientEvent('bnd_phone:client:push', cop, 'policeNew', { id = found, title = title, msg = tostring(msg or '') }) end
        end
    else
        Incidents[found] = Incidents[found] or { id = found, title = title, msg = tostring(msg or ''), at = now, src = src, status = 'open', responders = {} }
        Incidents[found].msg = tostring(msg or Incidents[found].msg)
    end
    for _, cop in ipairs(dutyCops()) do
        if cop ~= src then TriggerClientEvent('bnd_police:client:alert', cop, { id = found, title = title, msg = tostring(msg or ''), x = c.x, y = c.y, z = c.z }) end
    end
    return found
end
exports('TrackSuspect', trackSuspect)

-- 장소 신고 (사람은 추적 안 해요): 경찰청 앱 출동 목록에만 올리고 폰 알림
--   exports.bnd_police:ReportPlace(제목, 내용, {x,y,z}) → 출동 번호
exports('ReportPlace', function(title, msg, c)
    if type(c) ~= 'table' or not c.x then return false end
    NextTrack = NextTrack + 1
    local id = NextTrack
    title = tostring(title or '신고')
    Incidents[id] = { id = id, title = title, msg = tostring(msg or ''), x = c.x + 0.0, y = c.y + 0.0, z = (c.z or 0) + 0.0, at = os.time(), status = 'open', responders = {} }
    for _, cop in ipairs(dutyCops()) do
        TriggerClientEvent('bnd_phone:client:push', cop, 'policeNew', { id = id, title = title, msg = tostring(msg or '') })
    end
    return id
end)
exports('StopTrack', function(src)
    for id, t in pairs(Tracks) do if t.src == tonumber(src) then Tracks[id] = nil end end
end)

CreateThread(function()
    while true do
        Wait(Config.TrackUpdateMs or 1500)
        if next(Tracks) then
            local now, list = os.time(), {}
            for id, t in pairs(Tracks) do
                local ped = GetPlayerName(t.src) and GetPlayerPed(t.src) or 0
                if now >= t.untilT or ped == 0 then
                    Tracks[id] = nil
                else
                    local c = GetEntityCoords(ped)
                    list[#list + 1] = { id = id, title = t.title, x = c.x, y = c.y, z = c.z, left = t.untilT - now, car = GetVehiclePedIsIn(ped, false) ~= 0 }
                end
            end
            for _, cop in ipairs(dutyCops()) do TriggerClientEvent('bnd_police:client:tracks', cop, list) end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local s = source
    for id, t in pairs(Tracks) do if t.src == s then Tracks[id] = nil end end
end)

--------------------------------------------------------------------------------
-- 경찰 앱 (bnd_phone) 에서 쓰는 것
--------------------------------------------------------------------------------
local function officerName(s)
    local P = QBCore.Functions.GetPlayer(s)
    local ci = P and P.PlayerData.charinfo or {}
    local n = (ci.lastname or '') .. (ci.firstname or '')
    return n ~= '' and n or ('#' .. s)
end

-- 출동 목록 (추적 중이면 지금 위치 · 남은 시간)
exports('GetIncidents', function()
    local list, now = {}, os.time()
    for id, i in pairs(Incidents) do
        local t = Tracks[id]
        local x, y, z = i.x, i.y, i.z
        if t and GetPlayerName(t.src) then local c = GetEntityCoords(GetPlayerPed(t.src)) x, y, z = c.x, c.y, c.z end
        local rs = {}
        for s, name in pairs(i.responders) do rs[#rs + 1] = { src = s, name = name } end
        list[#list + 1] = { id = id, title = i.title, msg = i.msg, x = x, y = y, z = z, at = i.at, status = i.status,
            tracking = t ~= nil, left = t and math.max(0, t.untilT - now) or 0, responders = rs, closedBy = i.closedBy }
    end
    table.sort(list, function(a, b) return a.at > b.at end)
    return list
end)

exports('Respond', function(id, cop)
    local i = Incidents[tonumber(id) or 0]
    if not i or i.status ~= 'open' then return false, '이미 종결된 출동이에요.' end
    i.responders[cop] = officerName(cop)
    return true, i
end)

exports('CloseIncident', function(id, cop, force)
    local i = Incidents[tonumber(id) or 0]
    if not i or i.status ~= 'open' then return false, '이미 종결된 출동이에요.' end
    if not force and not i.responders[cop] then return false, '출동한 경찰이나 청장만 종결할 수 있어요.' end
    i.status = 'closed'
    i.closedBy = officerName(cop)
    i.closedAt = os.time()
    Tracks[i.id] = nil
    if _G.BND_WantedByTrack then _G.BND_WantedByTrack(i.id, i.closedBy) end   -- 수배 출동을 종결하면 수배도 해제
    return true
end)

-- 추격 포기: 같은 사건(같은 제목)으로 쫓던 용의자 추적을 모두 끝내요
--   다른 모드(밀수 · 에이전시 털기)는 'bnd_police:server:pursuitGivenUp' 을 받아 바로 도주 성공 처리해요
exports('GiveUpPursuit', function(id, cop)
    local i = Incidents[tonumber(id) or 0]
    if not i or i.status ~= 'open' then return false, '이미 종결된 출동이에요.' end
    if not Tracks[i.id] then return false, '지금 추격 중인 용의자가 아니에요.' end
    local who = officerName(cop)
    local srcs, now = {}, os.time()
    for oid, o in pairs(Incidents) do
        if o.status == 'open' and o.title == i.title and Tracks[oid] then
            srcs[#srcs + 1] = Tracks[oid].src
            Tracks[oid] = nil
            o.status = 'closed'
            o.closedBy = who .. ' (추격 포기)'
            o.closedAt = now
        end
    end
    TriggerEvent('bnd_police:server:pursuitGivenUp', srcs, who, i.title)
    return true, #srcs, i.title
end)

-- 이 경찰이 지금 맡은 출동 제목
exports('OfficerIncident', function(cop)
    for _, i in pairs(Incidents) do
        if i.status == 'open' and i.responders[cop] then return i.title, i.id end
    end
end)

-- 오래된 출동 정리 (종결 10분 · 열린 것 30분)
CreateThread(function()
    while true do
        Wait(60000)
        local now = os.time()
        for id, i in pairs(Incidents) do
            if (i.status == 'closed' and now - (i.closedAt or now) > 600) or (now - i.at > 1800) then Incidents[id] = nil end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local s = source
    for _, i in pairs(Incidents) do i.responders[s] = nil end
end)

--------------------------------------------------------------------------------
-- 수배령 (경찰청 앱): 요청 → 청장 승인 → 지도 아이콘이 수배자를 따라다녀요
--   나갔다 들어와도 남은 시간 동안 계속 수배돼요. 유치장에 구금되면 자동 해제.
--------------------------------------------------------------------------------
local W = Config.Wanted or { Minutes = { 30 }, ChiefGrade = 4, RequestExpire = 30 }
local Wanted, WReq, NextReq = {}, {}, 0   -- Wanted[cid] = {...} · WReq[id] = {...}

local function charOf(P) local ci = P and P.PlayerData.charinfo or {} local n = (ci.lastname or '') .. (ci.firstname or '') return n ~= '' and n or '시민' end
local function isChiefP(P)
    local j = P and P.PlayerData.job or {}
    local g = j.grade or {}
    return j.name == Config.Job and (j.isboss or g.isboss or (tonumber(g.level) or 0) >= (W.ChiefGrade or 4))
end
local function pushCops(kind, data, onlyChief)
    for s, P in pairs(QBCore.Functions.GetQBPlayers()) do
        local j = P.PlayerData.job or {}
        if j.name == Config.Job and (onlyChief and isChiefP(P) or (not onlyChief and j.onduty)) then
            TriggerClientEvent('bnd_phone:client:push', s, kind, data)
        end
    end
end
local function srcOfCid(cid)
    local P = QBCore.Functions.GetPlayerByCitizenId and QBCore.Functions.GetPlayerByCitizenId(cid)
    if P then return P.PlayerData.source end
    for s, OP in pairs(QBCore.Functions.GetQBPlayers()) do if OP.PlayerData.citizenid == cid then return s end end
end

local function trackWanted(w)
    local s = srcOfCid(w.cid)
    if not s then w.trackId = nil return end
    local left = w.untilT - os.time()
    if left <= 0 then return end
    w.trackId = trackSuspect(s, '수배: ' .. w.name, w.reason, left)
end

local function clearWanted(cid, by)
    local w = Wanted[cid]
    if not w then return false end
    Wanted[cid] = nil
    if w.trackId then
        Tracks[w.trackId] = nil
        local i = Incidents[w.trackId]
        if i and i.status == 'open' then i.status, i.closedBy, i.closedAt = 'closed', by or '수배 해제', os.time() end
    end
    pushCops('policeInfo', { text = ('%s 님의 수배가 해제됐어요.%s'):format(w.name, by and (' (' .. by .. ')') or '') })
    return true
end
_G.BND_WantedClearByCid = clearWanted   -- 유치장(jail_server.lua)에서 써요
_G.BND_WantedByTrack = function(trackId, by)
    for cid, w in pairs(Wanted) do if w.trackId == trackId then w.trackId = nil clearWanted(cid, by) end end
end

local function startWanted(r, approver)
    local w = { cid = r.cid, name = r.tname, reason = r.reason, by = r.by, bySrc = r.bySrc, approvedBy = approver,
        minutes = r.minutes, at = os.time(), untilT = os.time() + r.minutes * 60 }
    Wanted[r.cid] = w
    trackWanted(w)
    pushCops('policeNew', { title = '🚨 수배령 · ' .. w.name, msg = ('%s · %d분 · 승인 %s'):format(w.reason, w.minutes, approver) })
end

exports('WantedRequest', function(src, target, reason, minutes)
    local P, T = QBCore.Functions.GetPlayer(src), QBCore.Functions.GetPlayer(tonumber(target) or -1)
    local j = P and P.PlayerData.job or {}
    if j.name ~= Config.Job or not j.onduty then return false, '출근한 경찰만 수배를 요청할 수 있어요.' end
    if not T then return false, '접속 중인 사람만 수배할 수 있어요.' end
    if T.PlayerData.citizenid == P.PlayerData.citizenid then return false, '자기 자신은 수배할 수 없어요.' end
    local cid = T.PlayerData.citizenid
    if Wanted[cid] then return false, '이미 수배 중인 사람이에요.' end
    for _, r in pairs(WReq) do if r.cid == cid then return false, '이미 승인을 기다리는 요청이 있어요.' end end
    reason = tostring(reason or ''):gsub('[%c<>]', ''):sub(1, 100)
    if #reason < 2 then return false, '수배 사유를 적어 주세요.' end
    local ok = false
    for _, m in ipairs(W.Minutes) do if m == tonumber(minutes) then ok = true end end
    if not ok then minutes = W.Minutes[1] end
    NextReq = NextReq + 1
    local r = { id = NextReq, cid = cid, tname = charOf(T), tsrc = T.PlayerData.source, reason = reason, minutes = tonumber(minutes), by = charOf(P), bySrc = src, at = os.time() }
    if isChiefP(P) then
        startWanted(r, charOf(P))     -- 청장이 직접 내리면 바로 수배
        return true, 'issued'
    end
    WReq[r.id] = r
    pushCops('policeNew', { title = '수배 요청 · ' .. r.tname, msg = ('%s 경관 · %s · %d분 (승인 필요)'):format(r.by, r.reason, r.minutes) }, true)
    return true, 'requested'
end)

exports('WantedDecide', function(src, id, approve)
    local P = QBCore.Functions.GetPlayer(src)
    if not isChiefP(P) then return false, '청장만 승인할 수 있어요.' end
    local r = WReq[tonumber(id) or 0]
    if not r then return false, '이미 처리된 요청이에요.' end
    WReq[r.id] = nil
    if approve then
        if Wanted[r.cid] then return false, '이미 수배 중이에요.' end
        startWanted(r, charOf(P))
    end
    if GetPlayerName(r.bySrc) then
        TriggerClientEvent('bnd_phone:client:push', r.bySrc, 'policeInfo', { text = ('%s 수배 요청이 %s됐어요.'):format(r.tname, approve and '승인' or '거절') })
    end
    return true
end)

exports('WantedClear', function(src, cid)
    local P = QBCore.Functions.GetPlayer(src)
    local w = Wanted[cid]
    if not w then return false, '수배 중이 아니에요.' end
    if not isChiefP(P) and w.bySrc ~= src then return false, '청장이나 요청한 경찰만 해제할 수 있어요.' end
    clearWanted(cid, charOf(P))
    return true
end)

exports('WantedList', function()
    local now, list, reqs = os.time(), {}, {}
    for cid, w in pairs(Wanted) do
        local s = srcOfCid(cid)
        local e = { cid = cid, name = w.name, reason = w.reason, by = w.by, bySrc = w.bySrc, approvedBy = w.approvedBy, minutes = w.minutes, left = math.max(0, w.untilT - now), online = s ~= nil }
        if s then local c = GetEntityCoords(GetPlayerPed(s)) e.x, e.y, e.z = c.x, c.y, c.z end
        list[#list + 1] = e
    end
    table.sort(list, function(a, b) return a.left > b.left end)
    for _, r in pairs(WReq) do reqs[#reqs + 1] = { id = r.id, name = r.tname, reason = r.reason, minutes = r.minutes, by = r.by, bySrc = r.bySrc, at = r.at } end
    table.sort(reqs, function(a, b) return a.at > b.at end)
    return { wanted = list, requests = reqs }
end)
exports('IsWanted', function(cid) return Wanted[cid] ~= nil end)

-- 시간 끝 · 오래된 요청 정리 · 다시 접속한 수배자 다시 추적
CreateThread(function()
    while true do
        Wait(5000)
        local now = os.time()
        for cid, w in pairs(Wanted) do
            if now >= w.untilT then clearWanted(cid, '시간 만료')
            elseif not (w.trackId and Tracks[w.trackId]) then trackWanted(w) end
        end
        for id, r in pairs(WReq) do if now - r.at > (W.RequestExpire or 30) * 60 then WReq[id] = nil end end
    end
end)

--------------------------------------------------------------------------------
-- 압수품 판매 (경찰서 데스크)
--------------------------------------------------------------------------------
local function sellable(P)
    local list, total = {}, 0
    for _, it in pairs(P.PlayerData.items or {}) do
        local price = it and Config.SeizedSell and Config.SeizedSell[it.name]
        local duty = it and type(it.info) == 'table' and it.info.bnd_duty
        if price and not duty then
            local n = tonumber(it.amount) or 1
            local info = itemInfo(it.name)
            list[#list + 1] = { name = it.name, slot = it.slot, amount = n, price = price, label = info and info.label or it.name }
            total = total + price * n
        end
    end
    return list, math.floor(total)
end

QBCore.Functions.CreateCallback('bnd_police:server:seizedList', function(src, cb, hid)
    local P = QBCore.Functions.GetPlayer(src)
    local h = station(hid)
    if not isCop(P, true) then return cb(false, '출근한 경찰만 압수품을 팔 수 있어요.') end
    if not h or not near(src, h.desk, 8.0) then return cb(false, '경찰서 데스크에서만 팔 수 있어요.') end
    local list, total = sellable(P)
    cb(true, list, total)
end)

RegisterNetEvent('bnd_police:server:seizedSell', function(hid)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local h = station(hid)
    if not isCop(P, true) then return notify(src, '출근한 경찰만 압수품을 팔 수 있어요.', 'error') end
    if not h or not near(src, h.desk, 8.0) then return notify(src, '경찰서 데스크에서만 팔 수 있어요.', 'error') end
    local list = sellable(P)
    local got, n = 0, 0
    for _, it in ipairs(list) do
        local ok, removed = pcall(function() return exports['qb-inventory']:RemoveItem(src, it.name, it.amount, it.slot, 'bnd_police:seized-sell') end)
        if ok and removed ~= false then got = got + it.price * it.amount n = n + it.amount end
    end
    got = math.floor(got)   -- 검은돈 낱장은 1개 0.7원이라
    if got <= 0 then return notify(src, '팔 수 있는 압수품이 없어요.', 'error') end
    P.Functions.AddMoney('bank', got, 'police-seized-sell')
    notify(src, ('압수품 %d개를 팔았어요. %s원이 계좌로 들어왔어요.'):format(n, (tostring(got):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', ''))), 'success')
    print(('[bnd_police] 압수품 판매: %s %d개 %d원'):format(GetPlayerName(src) or src, n, got))
end)
