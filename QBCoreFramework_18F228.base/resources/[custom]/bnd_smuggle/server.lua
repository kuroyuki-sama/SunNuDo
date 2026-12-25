local QBCore = exports['qb-core']:GetCoreObject()

local function notify(src, msg, kind, ms) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', ms or 6000) end
local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end
local function isAdmin(src) return QBCore.Functions.HasPermission(src, 'admin') or QBCore.Functions.HasPermission(src, 'god') or IsPlayerAceAllowed(src, 'command') end
local function v3(p) return vector3(p.x + 0.0, p.y + 0.0, p.z + 0.0) end
local function dist2(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
local function near(src, p, r)
    if not p then return false end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return #(GetEntityCoords(ped) - v3(p)) <= (r or 3.0)
end

--------------------------------------------------------------------------------
-- 목표 지점 (points.json → 없으면 config)
--------------------------------------------------------------------------------
local Drops = {}
local Crates, Guards = {}, {}   -- 관리자가 찍은 화물 상자 · 경비 자리 (비어 있으면 갑판을 자동으로 찾아요)
local function loadPoints()
    local raw = LoadResourceFile(GetCurrentResourceName(), 'points.json')
    local saved = raw and json.decode(raw) or {}
    Drops = {}
    Crates, Guards = {}, {}
    for _, p in ipairs(saved.crates or {}) do if type(p) == 'table' and p.x then Crates[#Crates + 1] = p end end
    for _, p in ipairs(saved.guards or {}) do if type(p) == 'table' and p.x then Guards[#Guards + 1] = p end end
    for i, d in ipairs(Config.Dropoffs) do Drops[i] = { name = d.name, x = d.x, y = d.y, z = d.z } end
    for k, v in pairs(saved.drops or {}) do
        local i = tonumber(k)
        if i and type(v) == 'table' then Drops[i] = { name = v.name or (Drops[i] and Drops[i].name) or ('목표 지점 ' .. i), x = v.x, y = v.y, z = v.z } end
    end
end
local function savePoints()
    SaveResourceFile(GetCurrentResourceName(), 'points.json', json.encode({ drops = Drops, crates = Crates, guards = Guards }, { indent = true }), -1)
end
loadPoints()

--------------------------------------------------------------------------------
-- 작전 상태 (한 번에 한 크루)
--------------------------------------------------------------------------------
local Run = nil
local NextId = 0
local ReadyAt = 0
local PlayerReady = {}   -- [citizenid] = 다시 할 수 있는 시각

local function crewList(run) local l = {} for s in pairs(run.crew) do l[#l + 1] = s end table.sort(l) return l end
local function toCrew(run, ev, ...) for _, s in ipairs(crewList(run)) do TriggerClientEvent(ev, s, ...) end end
-- 크루 모두에게 차 열쇠 (서버가 바로 줘요 · 차에서 멀리 있어도 받아요)
local function crewKeys(run, plate)
    for _, s in ipairs(crewList(run)) do
        local ok = GetResourceState('qb-vehiclekeys') == 'started' and pcall(function() exports['qb-vehiclekeys']:GiveKeys(s, plate) end)
        if not ok then TriggerClientEvent('bnd_smuggle:client:keys', s, plate) end
    end
end
local function crewSay(run, msg, kind, ms) for _, s in ipairs(crewList(run)) do notify(s, msg, kind, ms) end end

local function countPolice()
    local n, set = 0, {}
    for _, j in ipairs(Config.PoliceJobs) do set[j] = true end
    for _, P in pairs(QBCore.Functions.GetQBPlayers()) do
        local j = P.PlayerData.job or {}
        if j.onduty and (set[j.name] or j.type == 'leo') then n = n + 1 end
    end
    return n
end

local function publicState(run)
    local searched = {}
    for i in pairs(run.searched) do searched[#searched + 1] = i end
    local holders = {}   -- 마약을 가진 크루 (추격조가 쫓아요)
    for s, n in pairs(run.picked or {}) do if n > 0 and run.crew[s] then holders[#holders + 1] = s end end
    return {
        id = run.id, stage = run.stage, found = run.found, need = Config.DrugsNeeded, crew = #crewList(run), area = run.area,
        spots = run.spots, searched = searched, setupBy = run.setupBy, holders = holders, lives = run.lives,
        van = run.vanNet, drop = run.drop, left = math.max(0, run.endsAt - os.time()), car = run.carNet,
    }
end
local function pushState(run) toCrew(run, 'bnd_smuggle:client:state', publicState(run)) end

local function addRep(src, delta)
    if GetResourceState('bnd_underground') == 'started' then pcall(function() exports['bnd_underground']:AddRep(src, delta) end) end
end
local function stopTrack(src)
    if GetResourceState('bnd_police') == 'started' then pcall(function() exports['bnd_police']:StopTrack(src) end) end
end

local setSpots, freeNow, finishPursuit, autoSeize
--------------------------------------------------------------------------------
-- 따로 세션 (라우팅 버킷)
--------------------------------------------------------------------------------
local I = Config.Instance or {}
local function instOn(run) return I.Enabled ~= false and run and run.bucket and run.stage < 3 end

local function moveVehicle(veh, bucket)
    if veh and veh ~= 0 and DoesEntityExist(veh) then SetEntityRoutingBucket(veh, bucket) end
end

-- 크루 한 명을 세션 안/밖으로 (타고 있는 차까지)
local function putIn(run, src, inside)
    if not run or not run.bucket then return true end
    local target = inside and run.bucket or 0
    if GetPlayerRoutingBucket(src) == target then return true end
    local ped = GetPlayerPed(src)
    local veh = ped and GetVehiclePedIsIn(ped, false) or 0
    if veh and veh ~= 0 then
        if GetPedInVehicleSeat(veh, -1) ~= ped then return false end   -- 운전자가 옮겨요
        for seat = -1, 6 do
            local p = GetPedInVehicleSeat(veh, seat)
            if p and p ~= 0 then
                local owner = NetworkGetEntityOwner(p)
                if p ~= ped and IsPedAPlayer(p) and not run.crew[owner] then
                    notify(src, '작전 크루가 아닌 사람이 타 있어서 작전 구역에 들어갈 수 없어요.', 'error')
                    return false
                end
            end
        end
        moveVehicle(veh, target)
        local net = NetworkGetNetworkIdFromEntity(veh)
        if inside then
            run.cars[net] = true
            run.ownCars = run.ownCars or {}
            local known = false
            for _, n in ipairs(run.ownCars) do if n == net then known = true end end
            if not known then run.ownCars[#run.ownCars + 1] = net end
        else
            run.cars[net] = nil
        end
        for seat = -1, 6 do
            local p = GetPedInVehicleSeat(veh, seat)
            if p and p ~= 0 and IsPedAPlayer(p) then
                local owner = NetworkGetEntityOwner(p)
                if run.crew[owner] then SetPlayerRoutingBucket(owner, target) end
            end
        end
    else
        SetPlayerRoutingBucket(src, target)
    end
    return true
end

-- 모두 원래 세계로 (작전 끝 · 운반 시작)
local function releaseAll(run)
    if not run or not run.bucket then return end
    for net in pairs(run.cars or {}) do
        local e = NetworkGetEntityFromNetworkId(net)
        moveVehicle(e, 0)
    end
    run.cars = {}
    for s in pairs(run.crew) do
        if GetPlayerName(s) and GetPlayerRoutingBucket(s) ~= 0 then SetPlayerRoutingBucket(s, 0) end
    end
end

-- 손님이 수색 구역 안/밖을 알려 줘요
RegisterNetEvent('bnd_smuggle:server:zone', function(runId, inside)
    local src = source
    local run = Run
    if not run or run.id ~= runId or not run.crew[src] then return end
    if not instOn(run) then return end
    if inside then
        local ped = GetPlayerPed(src)
        local A = run.area
        if not ped or ped == 0 or not A or dist2(GetEntityCoords(ped), A) > (A.r or 260.0) + 40.0 then return end
        if putIn(run, src, true) then
            if not run.entered then
                run.entered = true
                crewSay(run, '작전 구역에 들어왔어요. 지금부터는 크루만 있는 따로 세션이에요. (다른 플레이어가 끼어들 수 없어요)', 'primary', 7000)
            end
        end
    else
        putIn(run, src, false)
    end
end)

local function deleteNet(net)
    local e = net and NetworkGetEntityFromNetworkId(net)
    if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
end

local function nameOf(s)
    local P = QBCore.Functions.GetPlayer(s)
    local c = P and P.PlayerData.charinfo
    if c and (c.lastname or c.firstname) then return (c.lastname or '') .. (c.firstname or '') end
    return GetPlayerName(s) or '크루'
end

local function giveDrug(s, n)
    local item = Config.Reward.DrugItem
    local ok, r = pcall(function() return exports['qb-inventory']:AddItem(s, item, n, false, nil, 'bnd_smuggle:found') end)
    local info = QBCore.Shared and QBCore.Shared.Items and QBCore.Shared.Items[item]
    if ok and r ~= false and info then TriggerClientEvent('qb-inventory:client:ItemBox', s, info, 'add', n) end
    return ok and r ~= false
end

-- 실패하면 이번 작전에서 찾은 마약을 거둬 가요 (가방에 남은 만큼만)
local function takeBackDrugs(run)
    local item = Config.Reward.DrugItem
    for s, n in pairs(run.picked or {}) do
        if n > 0 and GetPlayerName(s) then
            local have = 0
            pcall(function() have = exports['qb-inventory']:GetItemCount(s, item) or 0 end)
            local take = math.min(n, have)
            if take > 0 then
                pcall(function() exports['qb-inventory']:RemoveItem(s, item, take, false, 'bnd_smuggle:lost') end)
                local info = QBCore.Shared and QBCore.Shared.Items and QBCore.Shared.Items[item]
                if info then TriggerClientEvent('qb-inventory:client:ItemBox', s, info, 'remove', take) end
            end
        end
    end
end

-- GTA 습격 완료 화면 (초록)
local function celebrate(s, data)
    if Config.Celebrate and Config.Celebrate.Enabled == false then return end
    data.seconds = (Config.Celebrate and Config.Celebrate.Seconds) or 11
    TriggerClientEvent('bnd_smuggle:client:celebrate', s, data)
end
-- 마약을 많이 찾은 순서로 등급 (플래티넘 · 골드 · 실버 · 브론즈)
local GRADES = { '플래티넘', '골드', '실버', '브론즈' }
local function ranks(run)
    local list = {}
    for _, s in ipairs(crewList(run)) do list[#list + 1] = { s = s, n = run.picked[s] or 0 } end
    table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.s < b.s end)
    local out = {}
    for i, x in ipairs(list) do out[i] = { name = nameOf(x.s), grade = GRADES[math.min(i, #GRADES)] } end
    return out
end
local function mmss(sec) sec = math.max(0, math.floor(sec or 0)) return ('%02d:%02d'):format(sec // 60, sec % 60) end

local function endRun(reason, ok, noRep)
    local run = Run
    if not run then return end
    Run = nil
    if not ok and (run.stage or 0) <= 2 then takeBackDrugs(run) end
    for _, n in ipairs(run.nets) do deleteNet(n) end
    releaseAll(run)
    if run.vanNet then
        local net = run.vanNet
        SetTimeout(1000, function() deleteNet(net) end)
    end
    if run.carNet and not run.carIsOwn then
        local net = run.carNet
        SetTimeout(ok and 120000 or 30000, function() deleteNet(net) end)   -- 새로 만든 도주 차량만 잠시 뒤 정리 (크루 차는 그대로)
    end
    toCrew(run, 'bnd_smuggle:client:ended', ok == true)
    if reason then crewSay(run, reason, ok and 'success' or 'error', 9000) end
    if not ok and not noRep then for s in pairs(run.crew) do addRep(s, -Config.FailRepLoss) end end
    for s in pairs(run.crew) do stopTrack(s) end
    ReadyAt = os.time() + (Config.Cooldown or 0)
    -- 끝나면 (성공 · 실패 · 중단) 그 크루 모두 개인 대기 시간
    for _, cid in pairs(run.cids or {}) do PlayerReady[cid] = os.time() + (Config.PlayerCooldown or 0) end
    print(('[bnd_smuggle] 작전 #%d 끝 (%s)'):format(run.id, ok and '성공' or tostring(reason)))
end

--------------------------------------------------------------------------------
-- 시작: 거점 작전관(강실장)이 계약을 넘겨줘요  exports.bnd_smuggle:AssignHeistContract(src)
--------------------------------------------------------------------------------

-- 평판 조건: 파티장 평판이 이 값 이하여야 (bnd_underground)
local function repOf(src)
    if GetResourceState('bnd_underground') ~= 'started' then return nil end
    local ok, r = pcall(function() return exports['bnd_underground']:GetRep(src) end)
    return ok and tonumber(r) or nil
end
local function repOk(src)
    if not Config.MaxRep then return true end
    local r = repOf(src)
    return r == nil or r <= Config.MaxRep
end

local function assign(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return false, '플레이어 정보를 찾을 수 없어요.' end
    if Run then return false, '지금 다른 크루가 밀수 작전 중이에요.' end
    if not repOk(src) then return false, ('파티장 평판이 %d 이하여야 해요.'):format(Config.MaxRep) end
    local now = os.time()
    if now < ReadyAt then return false, ('항구 경계가 삼엄해요. %d분 뒤에 다시 열려요.'):format(math.ceil((ReadyAt - now) / 60)) end
    if countPolice() < Config.MinPolice then return false, ('출근한 경찰이 %d명 이상 있어야 해요.'):format(Config.MinPolice) end
    if #Drops == 0 then return false, '목표 지점이 없어요. (관리자 /smugpoint drop 1)' end

    local members = { src }
    if GetResourceState('bnd_party') == 'started' then
        local ok, list = pcall(function() return exports.bnd_party:GetPartyMembers(src) end)
        if ok and type(list) == 'table' and #list > 0 then members = list end
    end
    if #members > Config.MaxCrew then return false, ('크루는 최대 %d명이에요. (지금 파티 %d명)'):format(Config.MaxCrew, #members) end
    local crew, cids = {}, {}
    for _, m in ipairs(members) do
        m = tonumber(m)
        local MP = m and QBCore.Functions.GetPlayer(m)
        if MP then
            local cid = MP.PlayerData.citizenid
            if (PlayerReady[cid] or 0) > now then
                return false, ('%s 님은 %d분 뒤에 다시 할 수 있어요.'):format(GetPlayerName(m) or m, math.ceil((PlayerReady[cid] - now) / 60))
            end
            crew[m] = true
            cids[m] = cid
        end
    end

    NextId = NextId + 1
    local di = math.random(1, #Drops)
    Run = {
        id = NextId, crew = crew, cids = cids, stage = 0, found = 0, spots = nil, drugAt = {}, searched = {}, busy = {}, picked = {}, lives = (Config.Lives and Config.Lives.Count) or 2,
        setupBy = nil, nets = {}, vanNet = nil, drop = { i = di, name = Drops[di].name, x = Drops[di].x, y = Drops[di].y, z = Drops[di].z },
        startedAt = now, endsAt = now + Config.TimeLimit, leader = src, cars = {},
        bucket = (I.Enabled ~= false) and ((I.BucketBase or 7000) + NextId) or nil,
    }
    if Run.bucket then
        SetRoutingBucketPopulationEnabled(Run.bucket, false)
        SetRoutingBucketEntityLockdownMode(Run.bucket, 'inactive')   -- 'relaxed' 는 스크립트가 만든 경비 · 차량을 막아요 (자연 생성은 위에서 꺼요)
    end
    -- 밑작업 수색 구역: 화물선에서 무작위로 비켜서 (배가 가운데에 있지 않게)
    local a = math.random() * math.pi * 2
    local off = math.random() * (Config.Scout.areaOffset or 150.0)
    local C = Config.Ship.center
    Run.area = { x = C.x + math.cos(a) * off, y = C.y + math.sin(a) * off, z = C.z, r = Config.Scout.areaRadius }
    for m in pairs(crew) do
        TriggerClientEvent('bnd_smuggle:client:brief', m, Run.area, Config.Name)
        notify(m, ('[%s] 밑작업: 남부 항구에 정박한 목표 화물선을 찾으세요. 지도에 표시된 구역을 둘러보세요. (크루 %d명)'):format(Config.Name, #crewList(Run)), 'success', 10000)
    end
    pushState(Run)
    print(('[bnd_smuggle] 작전 #%d 시작 · 크루 %d명 · 목표 %s'):format(Run.id, #crewList(Run), Run.drop.name))
    return true
end
-- 경찰 추격전 중인지 (언더그라운드 출입 막기 · bnd_hideout)
exports('InPursuit', function(src)
    src = tonumber(src)
    return Run ~= nil and Run.stage == 3 and Run.crew[src] == true and not (Run.caught or {})[src]
end)
exports('AssignHeistContract', function(src) return assign(src) end)

-- 강실장 작전 창에 보여 줄 조건 (bnd_hideout): { { label, ok, text }, ... }
exports('ContractStatus', function(src)
    local now = os.time()
    local rows = {}
    local members = { src }
    if GetResourceState('bnd_party') == 'started' then
        local ok, list = pcall(function() return exports.bnd_party:GetPartyMembers(src) end)
        if ok and type(list) == 'table' and #list > 0 then members = list end
    end
    rows[#rows + 1] = { label = '다른 크루가 작전 중이 아님', ok = Run == nil, text = Run and '진행 중' or nil }
    if Config.MaxRep then
        local r = repOf(src)
        rows[#rows + 1] = { label = ('파티장 평판 %d 이하'):format(Config.MaxRep), ok = r == nil or r <= Config.MaxRep, text = (r and r > Config.MaxRep) and '평판 부족' or nil }
    end
    if (Config.Cooldown or 0) > 0 then
        rows[#rows + 1] = { label = '작전 대기 시간', ok = now >= ReadyAt, text = now < ReadyAt and (math.ceil((ReadyAt - now) / 60) .. '분 뒤') or nil }
    end
    local cops = countPolice()
    if (Config.MinPolice or 0) > 0 then
        rows[#rows + 1] = { label = ('출근한 경찰 %d명 이상'):format(Config.MinPolice), ok = cops >= Config.MinPolice, text = cops < Config.MinPolice and ('지금 %d명'):format(cops) or nil }
    end
    rows[#rows + 1] = { label = ('크루(파티) %d명 이하'):format(Config.MaxCrew), ok = #members <= Config.MaxCrew, text = ('지금 %d명'):format(#members) }
    local wait = 0
    for _, m in ipairs(members) do
        local MP = QBCore.Functions.GetPlayer(tonumber(m) or -1)
        if MP then wait = math.max(wait, (PlayerReady[MP.PlayerData.citizenid] or 0) - now) end
    end
    rows[#rows + 1] = { label = '크루 개인 대기 시간', ok = wait <= 0, text = wait > 0 and (math.ceil(wait / 60) .. '분 뒤') or nil }
    return rows
end)


--------------------------------------------------------------------------------
-- 밑작업: 목표 화물선 확인 (크루 한 명이 배를 찾아 바라보면)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_smuggle:server:scouted', function(runId)
    local src = source
    local run = Run
    if not run or run.id ~= runId or not run.crew[src] or run.stage ~= 0 then return end
    local C = Config.Ship.center
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or dist2(GetEntityCoords(ped), C) > Config.Scout.seeDistance + 15.0 then return end
    run.stage = 1
    crewSay(run, ('목표 화물선을 찾았어요! 1단계: 화물선에 올라 숨겨진 마약 %d개를 찾으세요.'):format(Config.DrugsNeeded), 'success', 9000)
    toCrew(run, 'bnd_smuggle:client:found', C)
    pushState(run)
end)

--------------------------------------------------------------------------------
-- 1단계: 화물선 도착 → 한 명이 갑판 자리를 찾아 보내요 (상자 · 경비 자리)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_smuggle:server:arrived', function()
    local src = source
    local run = Run
    if not run or not run.crew[src] or run.stage ~= 1 or run.setupBy then return end
    if not near(src, Config.Ship.center, Config.Ship.arriveRadius + 20.0) then return end
    run.setupBy = src
    if #Crates >= Config.DrugsNeeded then
        -- 관리자가 찍어 둔 상자 자리를 써요
        setSpots(run, Crates)
    end
    TriggerClientEvent('bnd_smuggle:client:setup', src, run.id, { spots = run.spots, guards = (#Guards > 0) and Guards or nil })
end)

-- 상자 자리 정하기 + 어느 상자에 마약이 있는지 (서버만 알아요)
setSpots = function(run, list)
    local spots = {}
    for i, p in ipairs(list) do spots[i] = { x = p.x, y = p.y, z = p.z } end
    run.spots = spots
    local idx = {}
    for i = 1, #spots do idx[i] = i end
    for i = #idx, 2, -1 do local j = math.random(1, i) idx[i], idx[j] = idx[j], idx[i] end
    for k = 1, math.min(Config.DrugsNeeded, #idx) do run.drugAt[idx[k]] = true end
    crewSay(run, ('화물선에 화물 상자 %d개가 있어요. 경비를 조심하면서 [E] 로 뒤져 보세요.'):format(#spots), 'primary', 8000)
    pushState(run)
end

local function addNets(run, nets)
    for _, n in ipairs(type(nets) == 'table' and nets or {}) do
        if tonumber(n) and #run.nets < 200 then run.nets[#run.nets + 1] = tonumber(n) end
    end
end

RegisterNetEvent('bnd_smuggle:server:spots', function(runId, spots, guardNets)
    local src = source
    local run = Run
    if not run or run.id ~= runId or run.setupBy ~= src then return end
    if run.spots then return addNets(run, guardNets) end   -- 상자는 관리자 자리 · 경비 번호만 받아요
    if type(spots) ~= 'table' then return end
    local list = {}
    for _, p in ipairs(spots) do
        local x, y, z = tonumber(p.x), tonumber(p.y), tonumber(p.z)
        -- 화물선 범위 안 자리만 받아요
        if x and y and z and dist2({ x = x, y = y }, Config.Ship.center) <= Config.Ship.scanRadius + 5.0 and z > -5 and z < 80 then
            list[#list + 1] = { x = x, y = y, z = z }
        end
        if #list >= Config.SearchSpots then break end
    end
    if #list < Config.DrugsNeeded then
        run.setupBy = nil
        return notify(src, '갑판 자리를 찾지 못했어요. 화물선에 조금 더 가까이 가 보세요.', 'error')
    end
    addNets(run, guardNets)
    setSpots(run, list)
end)

RegisterNetEvent('bnd_smuggle:server:startSearch', function(i)
    local src = source
    local run = Run
    i = tonumber(i)
    if not run or not run.crew[src] or run.stage ~= 1 or not run.spots or not i or not run.spots[i] then return end
    if run.searched[i] or run.busy[i] then return notify(src, '이미 뒤진 상자예요.', 'error') end
    if not near(src, run.spots[i], 3.0) then return end
    run.busy[i] = { src = src, at = os.time() }
    TriggerClientEvent('bnd_smuggle:client:search', src, i)
end)

RegisterNetEvent('bnd_smuggle:server:finishSearch', function(i, ok)
    local src = source
    local run = Run
    i = tonumber(i)
    if not run or not i or not run.busy[i] or run.busy[i].src ~= src then return end
    local b = run.busy[i]
    run.busy[i] = nil
    if not ok then return end
    if os.time() - b.at < Config.SearchSeconds - 1 or not near(src, run.spots[i], 3.5) then return end
    run.searched[i] = true
    if run.drugAt[i] then
        -- 찾은 사람이 가져요
        giveDrug(src, 1)
        run.found = run.found + 1
        run.picked[src] = (run.picked[src] or 0) + 1
        notify(src, ('마약을 찾아서 챙겼어요! (내가 챙긴 것 %d개)'):format(run.picked[src]), 'success')
        crewSay(run, ('%s 님이 마약을 찾았어요! (%d/%d)'):format(nameOf(src), run.found, Config.DrugsNeeded), 'primary')
    else
        notify(src, '빈 상자예요. 다른 상자를 뒤져 보세요.', 'primary')
    end
    if run.found >= Config.DrugsNeeded and run.stage == 1 then
        run.stage = 2
        run.vanBy = src
        TriggerClientEvent('bnd_smuggle:client:spawnVan', src, run.id, Config.Ship.center)
        crewSay(run, ('2단계: 마약을 다 챙겼어요! 부두에 나온 운반 차량(%s)을 타고 목표 지점 [%s] 으로 옮기세요.'):format(Config.VanPlate, run.drop.name), 'success', 12000)
    end
    pushState(run)
end)

--------------------------------------------------------------------------------
-- 2단계: 운반 차량
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_smuggle:server:van', function(runId, net)
    local src = source
    local run = Run
    if not run or run.id ~= runId or run.vanBy ~= src or run.vanNet or not tonumber(net) then return end
    run.vanNet = tonumber(net)
    run.departAt = os.time()
    crewKeys(run, Config.VanPlate)
    pushState(run)
end)

-- 추격조 · 경비 정리용 번호
RegisterNetEvent('bnd_smuggle:server:nets', function(runId, nets)
    local src = source
    local run = Run
    if not run or run.id ~= runId or not run.crew[src] or type(nets) ~= 'table' then return end
    for _, n in ipairs(nets) do if tonumber(n) and #run.nets < 200 then run.nets[#run.nets + 1] = tonumber(n) end end
end)

-- 차량이 부서지면 실패
RegisterNetEvent('bnd_smuggle:server:vanLost', function(runId)
    local src = source
    local run = Run
    if not run or run.id ~= runId or not run.crew[src] or run.stage ~= 2 then return end
    endRun('운반 차량이 부서져서 마약을 잃었어요. 작전 실패.', false)
end)

-- 공용 목숨: 크루가 쓰러지면 (bnd_death 가 알려줘요)
local function reviveHere(s, msg)
    if GetResourceState('bnd_death') ~= 'started' then return end
    pcall(function() exports['bnd_death']:Revive(s, { msg = msg }) end)
end

AddEventHandler('bnd_death:server:downed', function(s)
    local run = Run
    s = tonumber(s)
    if not run or not s or not run.crew[s] or (run.stage or 0) >= 3 then return end
    local runId = run.id
    -- 긴급 소생 팩 (bnd_pandora): 쓰러진 사람이 가지고 있으면 자동으로 · 공용 목숨은 그대로 · 미션마다 크루 전체에서 1번
    if not run.kitUsed and GetResourceState('bnd_pandora') == 'started' then
        local okK, used = pcall(function() return exports['bnd_pandora']:UseReviveKit(s) end)
        if okK and used then
            run.kitUsed = true
            crewSay(run, ('%s 님이 긴급 소생 팩으로 바로 일어나요! (남은 목숨 %d개 그대로 · 이번 미션에서는 더 못 써요)'):format(nameOf(s), run.lives or 0), 'success', 8000)
            SetTimeout(500, function() reviveHere(s, '긴급 소생 팩으로 다시 일어났어요.') end)
            return
        end
    end
    if (run.lives or 0) > 0 then
        run.lives = run.lives - 1
        local left = run.lives
        crewSay(run, ('%s 님이 쓰러졌어요! 공용 목숨을 1개 써서 다시 일어나요. (남은 목숨 %d개)'):format(nameOf(s), left), left > 0 and 'primary' or 'error', 8000)
        pushState(run)
        SetTimeout(((Config.Lives and Config.Lives.ReviveDelay) or 3) * 1000, function()
            if Run and Run.id == runId then reviveHere(s, ('공용 목숨으로 다시 일어났어요. (남은 목숨 %d개)'):format(left)) end
        end)
    else
        endRun(('%s 님이 쓰러졌어요. 공용 목숨을 다 써서 게임 오버! 작전 실패.'):format(nameOf(s)), false)
        SetTimeout(3000, function() reviveHere(s, '작전 실패. 원래 세계로 돌아왔어요.') end)
    end
end)

-- 경찰이 경찰청 앱에서 추격을 포기하면: 추격전을 바로 끝내고 안 잡힌 크루에게 보상
AddEventHandler('bnd_police:server:pursuitGivenUp', function(srcs, cop)
    local run = Run
    if not run or run.stage ~= 3 or type(srcs) ~= 'table' then return end
    local hit = false
    for _, s in ipairs(srcs) do if run.crew[tonumber(s)] then hit = true end end
    if not hit then return end
    crewSay(run, ('경찰(%s)이 추격을 포기했어요! 도주 성공!'):format(tostring(cop or '경찰')), 'success', 9000)
    finishPursuit(run)
end)

-- F5 작전 포기 (크루 누구나 · 크루 전체 실패)
RegisterNetEvent('bnd_smuggle:server:quit', function()
    local src = source
    local run = Run
    if not run or not run.crew[src] then return end
    if (run.stage or 0) >= 3 then takeBackDrugs(run) end   -- 포기하면 추격전 중이어도 이번에 찾은 마약은 사라져요 (운반 전이면 endRun 이 거둬요)
    endRun(('%s 님이 작전을 포기했어요. 작전 실패. 이번에 찾은 마약은 사라져요. (평판은 그대로예요)'):format(nameOf(src)), false, true)   -- 포기는 평판이 안 떨어져요
end)

RegisterNetEvent('bnd_smuggle:server:deliver', function(runId)
    local src = source
    local run = Run
    if not run or run.id ~= runId or not run.crew[src] or run.stage ~= 2 or not run.vanNet then return end
    local van = NetworkGetEntityFromNetworkId(run.vanNet)
    if not van or van == 0 or not DoesEntityExist(van) then return end
    local ped = GetPlayerPed(src)
    if GetVehiclePedIsIn(ped, false) ~= van then return notify(src, '운반 차량에 탄 채로 넘겨야 해요.', 'error') end
    if #(GetEntityCoords(van) - v3(run.drop)) > Config.DeliverRadius + 4.0 then return end

    -- 밴 반납 → 원래 세계로 → 3단계 경찰 추격전
    run.stage = 3
    local vanNet = run.vanNet
    run.vanNet = nil
    deleteNet(vanNet)
    releaseAll(run)
    local now = os.time()
    run.pursuitEnds = now + Config.PursuitSeconds
    run.endsAt = run.pursuitEnds
    run.carBy = src
    -- 운반 성공 화면 (마약은 화물선에서 찾은 사람이 이미 갖고 있어요)
    local R = Config.Reward
    local list = crewList(run)
    for _, s in ipairs(list) do
        celebrate(s, {
            title = '운반 성공', top = '운반', big = '성공', ranks = ranks(run),
        })
    end
    -- 운반 성공: 평판 대폭 하락 (악명 ↑)
    for _, s in ipairs(list) do
        addRep(s, -(Config.DeliverRepLoss or 200))
        notify(s, '마약 운반 성공! 뒷세계에 이름이 퍼졌어요.', 'error', 8000)
    end
    -- 도주 차량: 크루가 처음에 타고 온 차를 목표 지점 앞으로 (없으면 새 차)
    TriggerClientEvent('bnd_smuggle:client:getawaySpot', src, run.id, run.drop)
    for s in pairs(run.crew) do
        if GetResourceState('bnd_police') == 'started' then
            pcall(function()
                exports['bnd_police']:TrackSuspect(s, '항구 마약 밀수 일당', ('%s 에서 마약을 넘긴 밀수 일당이 도주 중이에요'):format(run.drop.name), Config.PursuitSeconds)
            end)
        end
    end
    crewSay(run, ('밴을 반납했어요! 3단계: 원래 세계로 돌아왔어요. 크루 도주 차량(%s)을 타고 %d분 동안 경찰을 따돌리세요!'):format(Config.GetawayPlate, math.floor(Config.PursuitSeconds / 60)), 'error', 12000)
    pushState(run)
end)

-- 목표 지점 근처 도로 자리를 받아서, 크루가 타고 온 차를 옮겨 놓아요
RegisterNetEvent('bnd_smuggle:server:getawaySpot', function(runId, p)
    local src = source
    local run = Run
    if not run or run.id ~= runId or run.carBy ~= src or run.carNet or type(p) ~= 'table' then return end
    local x, y, z, h = tonumber(p.x), tonumber(p.y), tonumber(p.z), tonumber(p.h) or 0.0
    if not (x and y and z) or dist2({ x = x, y = y }, run.drop) > 80.0 then return end
    for _, net in ipairs(run.ownCars or {}) do
        local veh = NetworkGetEntityFromNetworkId(net)
        if veh and veh ~= 0 and DoesEntityExist(veh) then
            SetEntityRoutingBucket(veh, 0)
            SetEntityCoords(veh, x, y, z + 0.5, false, false, false, false)
            SetEntityHeading(veh, h)
            run.carNet = net
            run.carIsOwn = true
            crewSay(run, '크루가 타고 온 차가 목표 지점 앞에 준비돼 있어요. 타고 도망치세요!', 'primary', 8000)
            pushState(run)
            return
        end
    end
    TriggerClientEvent('bnd_smuggle:client:spawnGetaway', src, run.id, run.drop)   -- 타고 온 차가 없으면 새 차
end)

RegisterNetEvent('bnd_smuggle:server:getaway', function(runId, net)
    local src = source
    local run = Run
    if not run or run.id ~= runId or run.carBy ~= src or run.carNet or not tonumber(net) then return end
    run.carNet = tonumber(net)
    crewKeys(run, Config.GetawayPlate)
    pushState(run)
end)

-- 추격전 끝: 잡히거나 쓰러지지 않은 사람에게 보상
freeNow = function(s)
    local MP = GetPlayerName(s) and QBCore.Functions.GetPlayer(s)
    if not MP then return false end
    local m = MP.PlayerData.metadata or {}
    return not (m.isdead or m.inlaststand or m.ishandcuffed or (tonumber(m.bnd_jail) or 0) > 0)
end

finishPursuit = function(run)
    local R = Config.Reward
    local winners = {}
    for _, s in ipairs(crewList(run)) do if freeNow(s) and not (run.caught or {})[s] then winners[#winners + 1] = s end end
    if #winners == 0 then
        return endRun('크루 모두 잡히거나 쓰러졌어요. 작전 실패.', false)
    end
    local n = #crewList(run)    -- 크루 인원수로 똑같이 나눠요 (잡힌 사람 몫은 사라져요)
    local cash = R.PerMember and R.Cash or math.floor(R.Cash / math.max(1, n))
    for _, s in ipairs(winners) do
        local MP = QBCore.Functions.GetPlayer(s)
        local paid = false
        if R.CashType == 'dirty' and GetResourceState('bnd_dirtymoney') == 'started' then
            local ok, r = pcall(function() return exports['bnd_dirtymoney']:AddDirtyMoney(s, cash, 'bnd_smuggle:reward') end)
            paid = ok and r
        end
        if not paid and MP then MP.Functions.AddMoney('cash', cash, 'bnd_smuggle:reward') end
        addRep(s, -Config.RepLoss)
        notify(s, ('밀수 작전 성공! 경찰을 따돌렸어요. 돈 %s 을(를) 받았어요. 마약은 언더그라운드 장물 팔기에서 팔 수 있어요.'):format(won(cash)), 'success', 12000)
        celebrate(s, {
            title = '작전 완료', top = '밀수', big = '성공', ranks = ranks(run),
            cash = cash, cashTop = '받은 돈',
        })
    end
    for _, s in ipairs(crewList(run)) do
        local got = false
        for _, w in ipairs(winners) do if w == s then got = true end end
        if not got then notify(s, '추격전에서 잡히거나 쓰러져서 돈 보상을 못 받았어요.', 'error', 9000) end
    end
    endRun(nil, true)
end

--------------------------------------------------------------------------------
-- 시간 · 크루 확인
--------------------------------------------------------------------------------
local function tick()
    local run = Run
    if run then
        local alive = 0
        for s in pairs(run.crew) do if GetPlayerName(s) then alive = alive + 1 end end
        if alive == 0 then
            endRun(nil, false)
        elseif run.stage == 3 then
            if os.time() >= run.pursuitEnds then
                finishPursuit(run)
            else
                -- 한 번 잡히거나 쓰러지면 그 사람은 '잡힘' (수갑을 풀거나 유치장에 가도 그대로)
                --   잡히는 순간 가진 마약은 경찰이 압수 → 근처 경찰에게 1개당 포상금
                run.caught = run.caught or {}
                local free = 0
                for s in pairs(run.crew) do
                    if GetPlayerName(s) then
                        if not run.caught[s] and not freeNow(s) then
                            run.caught[s] = true
                            crewSay(run, ('%s 님이 경찰에게 잡혔어요!'):format(nameOf(s)), 'error', 8000)
                            autoSeize(s)
                        end
                        if not run.caught[s] then free = free + 1 end
                    end
                end
                if free == 0 then endRun('크루 모두 경찰에게 잡히거나 쓰러졌어요. 작전 실패.', false) end
            end
        elseif os.time() >= run.endsAt then
            endRun('제한 시간이 지나서 작전에 실패했어요.', false)
        end
        -- 2단계 추격조: 누가 운전하든 운전석에 사람이 앉고 Ambush.delay 초 뒤, 운전자 화면에서 만들어요
        if Run == run and run.stage == 2 and run.vanNet and not run.ambushed and Config.Ambush.enabled then
            local who
            pcall(function()
                local van = NetworkGetEntityFromNetworkId(run.vanNet)
                local driver = (van and van ~= 0 and DoesEntityExist(van)) and GetPedInVehicleSeat(van, -1) or 0
                if driver and driver ~= 0 then
                    -- 운전석에 앉은 크루 찾기 (크루 각자의 캐릭터와 비교 · 네이티브 차이로 못 찾는 일 없게)
                    for s in pairs(run.crew) do
                        if GetPlayerPed(s) == driver then who = s break end
                    end
                end
            end)
            if who then run.driveAt = run.driveAt or os.time() end
            local due = run.driveAt and os.time() - run.driveAt >= Config.Ambush.delay
            -- 운전자를 못 찾아도 밴이 나오고 (delay + 30)초 지나면 마약 가진 크루에게 보내요
            if not due and run.departAt and os.time() - run.departAt >= Config.Ambush.delay + 30 then
                due = true
                if not who then
                    for s, n in pairs(run.picked or {}) do if n > 0 and run.crew[s] and GetPlayerName(s) then who = s break end end
                    who = who or run.vanBy
                end
            end
            if due and who and run.crew[who] then
                run.ambushed = true
                print(('[bnd_smuggle] 작전 #%d 추격조 보냄 → %s (%s)'):format(run.id, tostring(who), tostring(GetPlayerName(who))))
                TriggerClientEvent('bnd_smuggle:client:ambush', who, run.id, run.vanNet)
            end
        end
        -- 상자를 뒤지다 멈춘 사람 풀어 주기
        if Run == run then
            for i, b in pairs(run.busy) do if os.time() - b.at > Config.SearchSeconds + 10 then run.busy[i] = nil end end
        end
    end

end
AddEventHandler('bnd_smuggle:tick', tick)   -- 서버 안에서만 (시험용)

CreateThread(function()
    while true do
        Wait(3000)
        tick()
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    local run = Run
    if run and run.crew[src] then
        run.crew[src] = nil
        if not next(run.crew) then endRun(nil, false) else pushState(run) end
    end
end)

RegisterNetEvent('bnd_smuggle:server:sync', function()
    local src = source
    if Run and Run.crew[src] then TriggerClientEvent('bnd_smuggle:client:state', src, publicState(Run)) end
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() or not Run then return end
    for _, n in ipairs(Run.nets) do deleteNet(n) end
    deleteNet(Run.vanNet)
end)

--------------------------------------------------------------------------------
-- 관리자
--------------------------------------------------------------------------------
local HELP = '/smugpoint crate <번호|clear> · guard <번호|clear> · drop <번호> · show · list'

QBCore.Commands.Add('smugpoint', '밀수 자리 저장: 화물 상자 · 경비 · 목표 지점 (관리자)', {
    { name = '종류', help = 'crate(화물 상자) · guard(경비) · drop(목표 지점) · show(표시) · list(개수)' },
    { name = '번호', help = '번호 또는 clear(전부 지우기)' },
}, false, function(src, args)
    if not isAdmin(src) then return end
    local kind, arg = args[1], args[2]
    local ped = GetPlayerPed(src)
    local c = GetEntityCoords(ped)
    local here = { x = math.floor(c.x * 100) / 100, y = math.floor(c.y * 100) / 100, z = math.floor((c.z - 1.0) * 100) / 100, w = math.floor(GetEntityHeading(ped)) }

    if kind == 'list' then
        return notify(src, ('화물 상자 %d개 · 경비 %d명 · 목표 지점 %d곳 (상자가 %d개 미만이면 갑판을 자동으로 찾아요)'):format(#Crates, #Guards, #Drops, Config.DrugsNeeded), 'primary', 9000)
    elseif kind == 'show' then
        return TriggerClientEvent('bnd_smuggle:client:showPoints', src, { crates = Crates, guards = Guards, drops = Drops })
    end

    local list, max, label
    if kind == 'crate' then list, max, label = Crates, 20, '화물 상자'
    elseif kind == 'guard' then list, max, label = Guards, math.floor(tonumber(Config.MaxGuards) or 50), '경비'
    elseif kind == 'drop' then list, max, label = Drops, 10, '목표 지점'
    else return notify(src, HELP, 'error', 9000) end

    if arg == 'clear' then
        if kind == 'drop' then return notify(src, '목표 지점은 하나씩 덮어써 주세요.', 'error') end
        for i = #list, 1, -1 do list[i] = nil end
        savePoints()
        return notify(src, ('%s 자리를 모두 지웠어요. (다음 작전부터 자동)'):format(label), 'success')
    end
    local i = tonumber(arg) or (#list + 1)
    if i < 1 or i > math.min(max, #list + 1) then return notify(src, ('%s 번호는 1~%d 예요. (다음 빈 번호: %d)'):format(label, math.min(max, #list + 1), #list + 1), 'error') end
    if kind == 'drop' then
        list[i] = { name = (list[i] and list[i].name) or ('목표 지점 ' .. i), x = here.x, y = here.y, z = here.z + 1.0 }
    else
        list[i] = here
    end
    savePoints()
    notify(src, ('%s %d번을 여기로 저장했어요. (지금 %s %d개)'):format(label, i, label, #list), 'success')
    TriggerClientEvent('bnd_smuggle:client:showPoints', src, { crates = Crates, guards = Guards, drops = Drops })
end, 'admin')

QBCore.Commands.Add('smugstop', '진행 중인 밀수 작전 끝내기 (관리자)', {}, false, function(src)
    if not isAdmin(src) then return end
    if not Run then return notify(src, '진행 중인 작전이 없어요.', 'error') end
    endRun('관리자가 작전을 멈췄어요.', false)
    ReadyAt = 0
end, 'admin')

QBCore.Commands.Add('smugstart', '밀수 작전 바로 시작 (관리자 · 테스트)', {}, false, function(src)
    if not isAdmin(src) then return end
    ReadyAt = 0
    local P = QBCore.Functions.GetPlayer(src)
    if P then PlayerReady[P.PlayerData.citizenid] = nil end
    local ok, err = assign(src)
    if not ok then notify(src, err, 'error') end
end, 'admin')

--------------------------------------------------------------------------------
-- 경찰: 마약 압수 (/마약압수 [번호]) · 압수한 경찰에게 1개당 포상금 (계좌)
--------------------------------------------------------------------------------
local function isPoliceP(P)
    local j = P and P.PlayerData.job or {}
    for _, n in ipairs(Config.Seize.PoliceJobs or { 'police' }) do if j.name == n then return true end end
    return j.type == 'leo'
end

local function seizeDrugs(copSrc, targetSrc)
    local Cop, T = QBCore.Functions.GetPlayer(copSrc), QBCore.Functions.GetPlayer(targetSrc)
    if not Cop or not T then return false, '대상을 찾을 수 없어요.' end
    if not isPoliceP(Cop) then return false, '경찰만 마약을 압수할 수 있어요.' end
    if Cop.PlayerData.job.onduty == false then return false, '출근 상태에서만 압수할 수 있어요.' end
    if #(GetEntityCoords(GetPlayerPed(copSrc)) - GetEntityCoords(GetPlayerPed(targetSrc))) > Config.Seize.Distance then return false, '대상과 너무 멀어요.' end
    local m = T.PlayerData.metadata or {}
    if not (m.ishandcuffed or m.isdead or m.inlaststand) then return false, '수갑을 찼거나 제압된 사람에게서만 압수할 수 있어요.' end
    local item = Config.Seize.Item
    local okC, n = pcall(function() return exports['qb-inventory']:GetItemCount(targetSrc, item) end)
    n = okC and tonumber(n) or 0
    if n <= 0 then return false, '대상에게 마약이 없어요.' end
    local okR, removed = pcall(function() return exports['qb-inventory']:RemoveItem(targetSrc, item, n, false, 'bnd_smuggle:seize') end)
    if not okR or not removed then return false, '압수하지 못했어요.' end
    local info = QBCore.Shared and QBCore.Shared.Items and QBCore.Shared.Items[item]
    if info then TriggerClientEvent('qb-inventory:client:ItemBox', targetSrc, info, 'remove', n) end
    local pay = n * (Config.Seize.PerDrug or 0)
    if pay > 0 then Cop.Functions.AddMoney('bank', pay, 'bnd_smuggle:seize') end
    notify(copSrc, ('마약 %d개를 압수했어요! 포상금 %s 을(를) 계좌로 받았어요.'):format(n, won(pay)), 'success', 9000)
    notify(targetSrc, ('경찰에게 마약 %d개를 압수당했어요.'):format(n), 'error', 9000)
    return true
end
exports('SeizeDrugs', seizeDrugs)

-- 경찰 포상금 나누기 (근처 출근 경찰 · 없으면 출근한 경찰 모두)
local function payPolice(nearSrc, n, why)
    local pay = n * (Config.Seize.PerDrug or 0)
    if n <= 0 then return end
    local cops, near = {}, {}
    local c = nearSrc and GetEntityCoords(GetPlayerPed(nearSrc))
    for o, P in pairs(QBCore.Functions.GetQBPlayers()) do
        if isPoliceP(P) and P.PlayerData.job.onduty ~= false then
            cops[#cops + 1] = P
            if c and #(GetEntityCoords(GetPlayerPed(o)) - c) <= (Config.Seize.ShareRadius or 80.0) then near[#near + 1] = P end
        end
    end
    local list = (#near > 0) and near or cops
    if #list == 0 or pay <= 0 then return end
    local each = math.floor(pay / #list)
    for _, P in ipairs(list) do
        P.Functions.AddMoney('bank', each, 'bnd_smuggle:seize')
        notify(P.PlayerData.source, ('%s 마약 %d개 압수 포상금 %s 을(를) 계좌로 받았어요.%s'):format(why or '', n, won(each), #list > 1 and (' (' .. #list .. '명이 나눔)') or ''), 'success', 9000)
    end
end

-- 잡힌 밀수범의 마약을 바로 압수해요
autoSeize = function(s)
    local item = Config.Seize.Item
    local okC, n = pcall(function() return exports['qb-inventory']:GetItemCount(s, item) end)
    n = okC and tonumber(n) or 0
    if n <= 0 then return 0 end
    local okR, removed = pcall(function() return exports['qb-inventory']:RemoveItem(s, item, n, false, 'bnd_smuggle:caught') end)
    if not okR or not removed then return 0 end
    local info = QBCore.Shared and QBCore.Shared.Items and QBCore.Shared.Items[item]
    if info then TriggerClientEvent('qb-inventory:client:ItemBox', s, info, 'remove', n) end
    notify(s, ('경찰에게 잡혀서 마약 %d개를 압수당했어요.'):format(n), 'error', 9000)
    payPolice(s, n, '밀수범 검거!')
    return n
end

-- 경찰이 수색(인벤토리)으로 빼앗은 마약은 갖고 있지 않고 바로 포상금으로 바뀌어요
local function convertPoliceDrugs()
    local item = Config.Seize.Item
    for o, P in pairs(QBCore.Functions.GetQBPlayers()) do
        if isPoliceP(P) and P.PlayerData.job.onduty ~= false then
            local okC, n = pcall(function() return exports['qb-inventory']:GetItemCount(o, item) end)
            n = okC and tonumber(n) or 0
            if n > 0 then
                local okR, removed = pcall(function() return exports['qb-inventory']:RemoveItem(o, item, n, false, 'bnd_smuggle:police') end)
                if okR and removed then
                    local pay = n * (Config.Seize.PerDrug or 0)
                    if pay > 0 then P.Functions.AddMoney('bank', pay, 'bnd_smuggle:seize') end
                    notify(o, ('압수한 마약 %d개를 증거물로 넘기고 포상금 %s 을(를) 계좌로 받았어요.'):format(n, won(pay)), 'success', 9000)
                end
            end
        end
    end
end
AddEventHandler('bnd_smuggle:policeTick', convertPoliceDrugs)   -- 시험용
CreateThread(function() while true do Wait(5000) convertPoliceDrugs() end end)

QBCore.Commands.Add('마약압수', '제압된 사람의 마약 압수 (경찰)', { { name = '번호', help = '대상 서버 번호 (비우면 가장 가까운 사람)' } }, false, function(src, args)
    local target = tonumber(args[1])
    if not target then
        local my = GetEntityCoords(GetPlayerPed(src))
        local best = Config.Seize.Distance + 0.1
        for o in pairs(QBCore.Functions.GetQBPlayers()) do
            if o ~= src then
                local d = #(my - GetEntityCoords(GetPlayerPed(o)))
                if d < best then best, target = d, o end
            end
        end
    end
    if not target then return notify(src, '주변에 압수할 대상이 없어요.', 'error') end
    local ok, err = seizeDrugs(src, target)
    if not ok then notify(src, err, 'error') end
end)
