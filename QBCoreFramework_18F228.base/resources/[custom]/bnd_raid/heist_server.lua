-- 습격 T3 (은행) · T4 (군사기지): heist_config.lua 의 Config.Heists 하나가 습격 하나
--   흐름: 강실장 작전(AssignHeistContract) → 크루 브리핑 → 밖의 초록 원에서 잠입(크루 인스턴스) → 경비
--         → 잠금 열기(보안 패널 · 단말기, 시간 + 아이템) → 금고 · 무기고 털기(찾은 사람이 가져요)
--         → spawn 자리에서 빠져나가기 → 크루 모두 밖으로 · 검은돈 보상 · 평판 ↓ → 경찰 추격전 (챙긴 것 지키기)
--   실패(시간 초과 · 목숨 다 씀 · F5 포기) = 챙긴 것 회수 · 추격전에서 잡히면 압수 + 근처 경찰 포상금
local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands', 'Shared' })
local H = Config.Heists or {}

local function notify(src, msg, kind, ms) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', ms or 6000) end
local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end
local function itemLabel(item) return ((QBCore.Shared.Items or {})[item] or {}).label or item end
local function v3(p) return vector3(p.x + 0.0, p.y + 0.0, p.z + 0.0) end
local function near(src, p, r) return p ~= nil and #(GetEntityCoords(GetPlayerPed(src)) - v3(p)) <= (r or 3.0) end
local function nameOf(s)
    local P = QBCore.Functions.GetPlayer(s)
    local c = P and P.PlayerData.charinfo
    if c and (c.lastname or c.firstname) then return (c.lastname or '') .. (c.firstname or '') end
    return GetPlayerName(s) or '크루'
end

--------------------------------------------------------------------------------
-- 자리 (heists.json → 없으면 heist_config 값)
--------------------------------------------------------------------------------
local HP = {}
local function loadHP()
    local raw = LoadResourceFile(GetCurrentResourceName(), 'heists.json')
    local saved = raw and json.decode(raw) or {}
    for hid, h in pairs(H) do
        local p = {}
        for k, v in pairs(h.points) do p[k] = v end
        for k, v in pairs((saved or {})[hid] or {}) do p[k] = v end
        p.loot, p.guards = p.loot or {}, p.guards or {}
        HP[hid] = p
    end
end
local function saveHP()
    SaveResourceFile(GetCurrentResourceName(), 'heists.json', json.encode(HP, { indent = true }), -1)
    TriggerClientEvent('bnd_raid:h:points', -1, HP)
end
loadHP()
RegisterNetEvent('bnd_raid:h:sync', function() TriggerClientEvent('bnd_raid:h:points', source, HP) end)

--------------------------------------------------------------------------------
-- 상태: 습격마다 한 크루 · stage 1 브리핑 · 2 안 · 3 경찰 추격전
--------------------------------------------------------------------------------
local Runs, ReadyAt, PlayerReady, NextId = {}, {}, {}, 0

local function runOf(src)
    for _, run in pairs(Runs) do if run.crew[src] then return run end end
end
local function crewList(run) local l = {} for s in pairs(run.crew) do l[#l + 1] = s end table.sort(l) return l end
local function toCrew(run, ev, ...) for _, s in ipairs(crewList(run)) do TriggerClientEvent(ev, s, ...) end end
local function crewSay(run, msg, kind, ms) for _, s in ipairs(crewList(run)) do notify(s, msg, kind, ms) end end

local function isPoliceP(P)
    local j = P and P.PlayerData.job or {}
    for _, n in ipairs(Config.PoliceJobs or { 'police' }) do if j.name == n then return true end end
    return j.type == 'leo'
end
local function countPolice()
    local n = 0
    for _, P in pairs(QBCore.Functions.GetQBPlayers()) do if isPoliceP(P) and P.PlayerData.job.onduty then n = n + 1 end end
    return n
end
local function repOf(src)
    if GetResourceState('bnd_underground') ~= 'started' then return nil end
    local ok, r = pcall(function() return exports['bnd_underground']:GetRep(src) end)
    return ok and tonumber(r) or nil
end
local function addRep(s, d) if GetResourceState('bnd_underground') == 'started' then pcall(function() exports['bnd_underground']:AddRep(s, d) end) end end
local function track(s, title, msg, secs) if GetResourceState('bnd_police') == 'started' then pcall(function() exports['bnd_police']:TrackSuspect(s, title, msg, secs) end) end end
local function stopTrack(s) if GetResourceState('bnd_police') == 'started' then pcall(function() exports['bnd_police']:StopTrack(s) end) end end
local function partyOf(src)
    local members = { src }
    if GetResourceState('bnd_party') == 'started' then
        local ok, list = pcall(function() return exports.bnd_party:GetPartyMembers(src) end)
        if ok and type(list) == 'table' and #list > 0 then members = list end
    end
    return members
end
local function count(s, item)
    local ok, n = pcall(function() return exports['qb-inventory']:GetItemCount(s, item) end)
    return ok and tonumber(n) or 0
end
local function take(s, item, n)
    if n <= 0 then return 0 end
    local ok, r = pcall(function() return exports['qb-inventory']:RemoveItem(s, item, n, false, 'bnd_raid:heist') end)
    if not ok or not r then return 0 end
    local info = (QBCore.Shared.Items or {})[item]
    if info then TriggerClientEvent('qb-inventory:client:ItemBox', s, info, 'remove', n) end
    return n
end
local function dirtyAdd(s, amt) local ok, r = pcall(function() return exports['bnd_dirtymoney']:AddDirtyMoney(s, amt, 'bnd_raid:heist') end) return ok and r end
local function dirtyTake(s, amt)
    if amt <= 0 then return end
    local have = 0
    pcall(function() have = exports['bnd_dirtymoney']:GetDirtyMoney(s) or 0 end)
    pcall(function() exports['bnd_dirtymoney']:RemoveDirtyMoney(s, math.min(amt, have), 'bnd_raid:heist_seize') end)
    return math.min(amt, have)
end

local function mainTotal(hid) local n = 0 for _, p in ipairs(HP[hid].loot) do if p.main then n = n + 1 end end return n end
local function strKeys(t) local o = {} for k in pairs(t) do o[tostring(k)] = true end return o end
local function publicState(run)
    local h, now = H[run.hid], os.time()
    local taken, mt = {}, 0
    for i in pairs(run.taken) do taken[tostring(i)] = true if (HP[run.hid].loot[i] or {}).main then mt = mt + 1 end end
    local inside = {}
    for s in pairs(run.inside) do inside[tostring(s)] = true end
    local left
    if run.stage == 2 and run.endsAt then left = math.max(0, run.endsAt - now)
    elseif run.stage == 3 and run.pursuitEnds then left = math.max(0, run.pursuitEnds - now) end
    return { hid = run.hid, id = run.id, doors = run.doors, stage = run.stage, unlocked = run.unlocked, taken = taken, inside = inside, left = left,
        lives = run.lives, crew = #crewList(run), mainTaken = mt, mainTotal = mainTotal(run.hid), name = h.name,
        held = h.delivery and strKeys(run.held) or nil, ground = h.delivery and run.ground or nil, vanBags = run.vanBags, vanNet = run.vanNet }
end
local function pushState(run)
    local st = publicState(run)
    for _, s in ipairs(crewList(run)) do if not run.caught[s] then TriggerClientEvent('bnd_raid:h:state', s, st) end end
end

local function takeBack(run)
    for s, got in pairs(run.got) do
        if GetPlayerName(s) then
            for item, n in pairs(got.items or {}) do take(s, item, math.min(n, count(s, item))) end
            dirtyTake(s, got.money or 0)
        end
    end
end

local function entOf(net)
    local e = net and NetworkGetEntityFromNetworkId(net)
    return e and e ~= 0 and DoesEntityExist(e) and e or nil
end
local function delNet(net) local e = entOf(net) if e then DeleteEntity(e) end end
-- 크루가 타고 온 차: 세션 안으로 같이 데려왔다가 끝나면 원래 세계로
local function freeCars(run, owner)
    for net, s in pairs(run.cars) do
        if not owner or s == owner then
            local e = entOf(net)
            if e then SetEntityRoutingBucket(e, 0) end
            run.cars[net] = nil
        end
    end
end
-- 경찰 NPC 추격조 치우기
local function clearCops(run)
    for _, n in ipairs(run.copNets or {}) do delNet(n) end
    run.copNets = nil
    if run.copsBy then GlobalState.bndHeistCops = false end
end
-- 추격전 동안 받은 검은돈 잠그기 (qb-inventory · bnd_trade · bnd_dirtymoney 가 봐요)
local function lockDirty(s, on) if GetPlayerName(s) then Player(s).state:set('dirtyLock', on == true, true) end end

local function endRun(run, reason, ok)
    if Runs[run.hid] ~= run then return end
    Runs[run.hid] = nil
    delNet(run.vanNet)
    clearCops(run)
    freeCars(run)
    if H[run.hid].delivery then for s in pairs(run.crew) do lockDirty(s, false) end end
    if run.getaway then
        local net = run.getaway
        SetTimeout(120000, function() local e = entOf(net) if e and GetPedInVehicleSeat(e, -1) == 0 then DeleteEntity(e) end end)
    end
    local street = HP[run.hid].street
    for s in pairs(run.inside) do
        if GetPlayerName(s) then
            SetPlayerRoutingBucket(s, 0)
            if not H[run.hid].walkIn then SetEntityCoords(GetPlayerPed(s), street.x + 0.0, street.y + 0.0, street.z + 0.0, false, false, false, false) end
        end
    end
    for _, net in ipairs(run.guardNets) do
        local e = NetworkGetEntityFromNetworkId(net)
        if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
    end
    if not ok and run.stage <= 2 then takeBack(run) end
    toCrew(run, 'bnd_raid:h:ended', ok == true)
    if reason then crewSay(run, reason, ok and 'success' or 'error', 9000) end
    for s in pairs(run.crew) do stopTrack(s) end
    local h = H[run.hid]
    ReadyAt[run.hid] = os.time() + (h.cooldown or 0)
    for _, cid in pairs(run.cids) do PlayerReady[cid] = os.time() + (h.playerCooldown or 0) end
    print(('[bnd_raid] %s #%d 끝 (%s)'):format(h.name, run.id, ok and '성공' or tostring(reason)))
end

--------------------------------------------------------------------------------
-- 강실장 작전: 조건 · 시작
--------------------------------------------------------------------------------
local function busyElsewhere(src)
    for _, run in pairs(Runs) do if run.crew[src] then return true end end
    local ok, a = pcall(function() return exports.bnd_raid:AgencyBusy(src) end)
    return ok and a == true
end

local function leaderOf(src)
    local ok, p = pcall(function() return exports.bnd_party:GetParty(src) end)
    return ok and type(p) == 'table' and tonumber(p.leader) or src
end

function HeistStatus(src, hid)
    local h = H[hid]
    if not h then return {} end
    local now, rows, members = os.time(), {}, partyOf(src)
    rows[#rows + 1] = { label = '다른 크루가 작전 중이 아님', ok = Runs[hid] == nil, text = Runs[hid] and '진행 중' or nil }
    rows[#rows + 1] = { label = '작전 대기 시간', ok = now >= (ReadyAt[hid] or 0), text = now < (ReadyAt[hid] or 0) and (math.ceil(((ReadyAt[hid] or 0) - now) / 60) .. '분 뒤') or nil }
    local r = repOf(src)
    rows[#rows + 1] = { label = ('파티장 평판 %d 이하'):format(h.maxRep), ok = r == nil or r <= h.maxRep, text = (r and r > h.maxRep) and '평판 부족' or nil }
    local cops = countPolice()
    rows[#rows + 1] = { label = ('출근한 경찰 %d명 이상'):format(h.minPolice), ok = cops >= h.minPolice, text = cops < h.minPolice and ('지금 %d명'):format(cops) or nil }
    rows[#rows + 1] = { label = ('크루(파티) %d~%d명'):format(h.minCrew, h.maxCrew), ok = #members >= h.minCrew and #members <= h.maxCrew, text = ('지금 %d명'):format(#members) }
    local wait = 0
    for _, m in ipairs(members) do
        local MP = QBCore.Functions.GetPlayer(tonumber(m) or -1)
        if MP then wait = math.max(wait, (PlayerReady[MP.PlayerData.citizenid] or 0) - now) end
    end
    rows[#rows + 1] = { label = '크루 개인 대기 시간', ok = wait <= 0, text = wait > 0 and (math.ceil(wait / 60) .. '분 뒤') or nil }
    return rows
end

function HeistAssign(src, hid, force)
    local h = H[hid]
    if not h then return false, '없는 작전이에요.' end
    if not QBCore.Functions.GetPlayer(src) then return false, '플레이어 정보를 찾을 수 없어요.' end
    if Runs[hid] then return false, '지금 다른 크루가 이 작전을 하고 있어요.' end
    local now = os.time()
    if not force then
        if now < (ReadyAt[hid] or 0) then return false, ('경비가 강화돼서 %d분 뒤에 다시 열려요.'):format(math.ceil((ReadyAt[hid] - now) / 60)) end
        local r = repOf(src)
        if r and r > h.maxRep then return false, ('파티장 평판이 %d 이하여야 해요.'):format(h.maxRep) end
        if countPolice() < h.minPolice then return false, ('출근한 경찰이 %d명 이상 있어야 해요.'):format(h.minPolice) end
    end
    local members = partyOf(src)
    if not force and (#members < h.minCrew or #members > h.maxCrew) then return false, ('크루는 %d~%d명이에요. (지금 파티 %d명)'):format(h.minCrew, h.maxCrew, #members) end
    local crew, cids = {}, {}
    for _, m in ipairs(members) do
        m = tonumber(m)
        local MP = m and QBCore.Functions.GetPlayer(m)
        if MP then
            local cid = MP.PlayerData.citizenid
            if not force and (PlayerReady[cid] or 0) > now then return false, ('%s 님은 %d분 뒤에 다시 할 수 있어요.'):format(nameOf(m), math.ceil((PlayerReady[cid] - now) / 60)) end
            if busyElsewhere(m) then return false, ('%s 님은 다른 습격을 하고 있어요.'):format(nameOf(m)) end
            crew[m], cids[m] = true, cid
        end
    end
    if mainTotal(hid) == 0 or not HP[hid].lock then return false, '아직 털 자리 · 잠금 자리가 정해지지 않았어요. (관리자 /heistpoint)' end
    NextId = NextId + 1
    local run = { hid = hid, id = NextId, bucket = (Config.HeistBucketBase or 7000) + NextId, crew = crew, cids = cids, stage = 1, inside = {}, entered = {},
        taken = {}, begin = {}, got = {}, doors = {}, cars = {}, carProps = {}, held = {}, ground = {}, bagSeq = 0, vanBags = 0, leader = leaderOf(src), guardNets = {}, guardsSpawned = false, unlocked = false, lives = h.lives or 2, caught = {}, startedAt = now }
    Runs[hid] = run
    SetRoutingBucketPopulationEnabled(run.bucket, false)
    SetRoutingBucketEntityLockdownMode(run.bucket, 'inactive')
    for m in pairs(crew) do
        TriggerClientEvent('bnd_raid:h:brief', m, hid)
        notify(m, ('[T%d · %s] 작전 시작! ' .. (h.walkIn and '지도에 찍힌 건물로 걸어서 들어가세요.' or '지도에 찍힌 초록 원으로 가서 잠입하세요.') .. ' (크루 %d명)'):format(h.tier, h.name, #crewList(run)), 'success', 10000)
    end
    pushState(run)
    print(('[bnd_raid] %s #%d 시작 · 크루 %d명 · 리더 %s'):format(h.name, run.id, #crewList(run), GetPlayerName(src) or src))
    return true
end

--------------------------------------------------------------------------------
-- 잠입 · 나가기
--------------------------------------------------------------------------------
local function zoneDist(src, W)   -- 건물 가운데에서 떨어진 거리 (위아래로 많이 벗어나면 밖)
    local c = GetEntityCoords(GetPlayerPed(src))
    if math.abs(c.z - W.z) > (W.height or 25.0) then return 9999.0 end
    return math.sqrt((c.x - W.x) ^ 2 + (c.y - W.y) ^ 2)
end
RegisterNetEvent('bnd_raid:h:enter', function(carNet, carProps)
    local src = source
    local run = runOf(src)
    if not run or run.inside[src] or run.stage > 2 then return end
    local P = HP[run.hid]
    local h = H[run.hid]
    local W = h.walkIn
    if W then
        if zoneDist(src, W) > W.enter + 6.0 or GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return end
    else
        if not near(src, P.street, 6.0) then return notify(src, '초록 원에서 잠입하세요.', 'error') end
        if GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return notify(src, '차에서 내려서 들어가요.', 'error') end
    end
    local again = run.entered[src]
    if not run.endsAt then run.endsAt = os.time() + h.timeLimit end
    run.stage, run.inside[src], run.entered[src] = 2, true, true
    SetPlayerRoutingBucket(src, run.bucket)
    if not W then
        SetEntityCoords(GetPlayerPed(src), P.spawn.x + 0.0, P.spawn.y + 0.0, P.spawn.z + 0.0, false, false, false, false)
        SetEntityHeading(GetPlayerPed(src), (P.spawn.w or 0.0) + 0.0)
        TriggerClientEvent('bnd_raid:h:snap', src)
    end
    if not run.guardsSpawned and #P.guards > 0 then
        run.guardsSpawned = true
        TriggerClientEvent('bnd_raid:h:spawnGuards', src, run.hid, P.guards)
    end
    if W and H[run.hid].delivery and tonumber(carNet) then   -- 근처에 세워 둔 내 차도 같은 세션으로 (빈 차만)
        local e = entOf(tonumber(carNet))
        if e and GetEntityType(e) == 2 and GetEntityRoutingBucket(e) == 0 and #(GetEntityCoords(e) - GetEntityCoords(GetPlayerPed(src))) < 150.0 then
            local empty = true
            for seat = -1, 6 do if (GetPedInVehicleSeat(e, seat) or 0) ~= 0 then empty = false end end
            if empty then
                SetEntityRoutingBucket(e, run.bucket)
                run.cars[tonumber(carNet)] = src
                run.carProps[tonumber(carNet)] = type(carProps) == 'table' and carProps or nil
            end
        end
    end
    if W then
        if not again then notify(src, ('작전 구역에 들어왔어요. 지금부터는 크루만 있는 따로 세션이에요. %s 을(를) 열고 %s (%d분)'):format(h.lock.label, h.delivery and '돈주머니를 밖에 나온 밴에 실어 운송하세요.' or '안쪽을 턴 뒤 건물 밖으로 빠져나가세요.', math.floor(h.timeLimit / 60)), 'primary', 10000) end
        return pushState(run)
    end
    notify(src, ('잠입 성공! %s 을(를) 열고 안쪽을 털어서 이 자리로 돌아와 빠져나가세요. (%d분)'):format(h.lock.label, math.floor(h.timeLimit / 60)), 'primary', 10000)
    pushState(run)
end)

local function gotMain(run, s)
    local g = run.got[s]
    return g and (g.main or 0) > 0
end

local function startPursuit(run, by)
    local h, P = H[run.hid], HP[run.hid]
    run.stage = 3
    run.pursuitEnds = os.time() + h.pursuit
    for s in pairs(run.inside) do
        if GetPlayerName(s) then
            SetPlayerRoutingBucket(s, 0)
            if not h.walkIn then SetEntityCoords(GetPlayerPed(s), P.street.x + 0.0, P.street.y + 0.0, P.street.z + 0.0, false, false, false, false) end
        end
    end
    run.inside = {}
    -- 습격 클리어: 잠입한 크루에게 바로 보상 (추격전 결과와 상관없어요)
    local team = {}
    for _, s in ipairs(crewList(run)) do if run.entered[s] then team[#team + 1] = s end end
    local each = math.floor((h.bonus or 0) / math.max(1, #team) / 10000) * 10000
    for _, s in ipairs(team) do
        if each > 0 then dirtyAdd(s, each) end
        notify(s, ('%s 성공! 검은돈 %s 을(를) 받았어요.'):format(h.name, won(each)), 'success', 12000)
        TriggerClientEvent('bnd_raid:client:celebrate', s, { title = '습격 성공', top = ('T%d 습격'):format(h.tier), big = '성공', cash = each, cashTop = '받은 검은돈', seconds = 11 })
    end
    for _, s in ipairs(crewList(run)) do
        addRep(s, -(h.repLoss or 0))
        track(s, h.name, ('%s 일당이 도주 중이에요'):format(h.short or h.name), h.pursuit)
    end
    crewSay(run, ('%s 님이 털어서 빠져나왔어요! 경보가 울렸어요. %d분 동안 경찰에게 잡히면 챙긴 것을 빼앗겨요!'):format(nameOf(by), math.floor(h.pursuit / 60)), 'error', 12000)
    pushState(run)
end

-- 걸어서 건물 밖으로: 금고를 턴 사람이면 클리어 · 아니면 원래 세계로 (다시 들어갈 수 있어요)
local function walkOut(run, src)
    if H[run.hid].delivery then
        if run.unlocked then return end      -- 금고를 연 뒤에는 운송이 끝날 때까지 세션을 유지해요
        freeCars(run, src)
    elseif run.unlocked and gotMain(run, src) then return startPursuit(run, src) end
    run.inside[src] = nil
    SetPlayerRoutingBucket(src, 0)
    notify(src, '작전 구역 밖으로 나왔어요. 다시 들어가면 이어서 할 수 있어요.', 'primary')
    pushState(run)
end

RegisterNetEvent('bnd_raid:h:exit', function()
    local src = source
    local run = runOf(src)
    local W = run and H[run.hid].walkIn
    if W then
        if run.inside[src] and zoneDist(src, W) > W.enter then walkOut(run, src) end
        return
    end
    if not run or not run.inside[src] or not near(src, HP[run.hid].spawn, 3.0) then return end
    if run.unlocked and gotMain(run, src) then return startPursuit(run, src) end
    run.inside[src] = nil
    SetPlayerRoutingBucket(src, 0)
    local st = HP[run.hid].street
    SetEntityCoords(GetPlayerPed(src), st.x + 0.0, st.y + 0.0, st.z + 0.0, false, false, false, false)
    notify(src, '밖으로 나왔어요. 아직 금고 · 무기고를 안 털었어요. 다시 잠입할 수 있어요.', 'primary')
    pushState(run)
end)

--------------------------------------------------------------------------------
-- 잠금 열기 · 털기 (시작 → 시간 → 끝, 서버가 시간을 확인)
--------------------------------------------------------------------------------
local function give(run, s, item, n)
    n = math.floor(n)
    if n <= 0 then return 0 end
    local ok = exports['qb-inventory']:AddItem(s, item, n, false, nil, 'bnd_raid:heist')
    if not ok then return 0 end
    local info = (QBCore.Shared.Items or {})[item]
    if info then TriggerClientEvent('qb-inventory:client:ItemBox', s, info, 'add', n) end
    run.got[s] = run.got[s] or { items = {}, money = 0, main = 0 }
    run.got[s].items[item] = (run.got[s].items[item] or 0) + n
    return n
end
local function roll(run, s, e)
    if e.money then
        local amt = math.floor((e.money + math.random(-(e.spread or 0), e.spread or 0)) / 10000) * 10000
        if amt > 0 and dirtyAdd(s, amt) then
            run.got[s] = run.got[s] or { items = {}, money = 0, main = 0 }
            run.got[s].money = run.got[s].money + amt
            return ('검은돈 %s'):format(won(amt))
        end
        return nil
    end
    local n = give(run, s, e.item, math.random(e.min or 1, e.max or 1))
    return n > 0 and ('%s %d개'):format(itemLabel(e.item), n) or nil
end

RegisterNetEvent('bnd_raid:h:begin', function(kind, idx)
    local src = source
    local run = runOf(src)
    if not run or not run.inside[src] then return end
    local h, P = H[run.hid], HP[run.hid]
    local secs
    if kind == 'lock' then
        if run.unlocked or not near(src, P.lock, 2.5) then return end
        if (h.lock.item or '') ~= '' and count(src, h.lock.item) <= 0 then return notify(src, ('%s 이(가) 있어야 열 수 있어요.'):format(itemLabel(h.lock.item)), 'error') end
        secs = h.lock.typing and 6 or h.lock.seconds   -- 미니게임은 최소 6초
    elseif kind == 'loot' then
        idx = tonumber(idx)
        local p = idx and P.loot[idx]
        if not p or run.taken[idx] or (p.main and not run.unlocked) or not near(src, p, 2.5) then return end
        if run.held[src] then return notify(src, '돈주머니를 들고 있어요. 밴에 싣거나 [X] 로 내려놓고 하세요.', 'error') end
        secs = h.lootSeconds
    else return end
    run.begin[src] = { kind = kind, idx = idx, at = os.time(), secs = secs }
    TriggerClientEvent('bnd_raid:h:progress', src, kind, idx, secs, kind == 'lock' and h.lock.label or nil)
end)

-- 자물쇠 따기에 성공한 문: 이 크루에게만 열려요 (세계의 문은 그대로 잠겨 있어요)
RegisterNetEvent('bnd_raid:h:door', function(id)
    local src = source
    local run = runOf(src)
    if not run or not run.inside[src] or not H[run.hid].pickDoors or (type(id) ~= 'number' and type(id) ~= 'string') then return end
    for _, d in ipairs(run.doors) do if d == id then return end end
    local ok, p = pcall(function() return exports['qb-doorlock']:DoorPos(id) end)
    if not ok or not p or not near(src, p, 6.0) or #run.doors >= 40 then return end
    run.doors[#run.doors + 1] = id
    crewSay(run, ('%s 님이 잠긴 문을 땄어요!'):format(nameOf(src)), 'success', 5000)
    pushState(run)
end)

RegisterNetEvent('bnd_raid:h:finish', function(kind, idx)
    local src = source
    local run = runOf(src)
    local b = run and run.begin[src]
    if not b or b.kind ~= kind or not run.inside[src] then return end
    run.begin[src] = nil
    if os.time() - b.at < b.secs - 1 then return end
    local h, P = H[run.hid], HP[run.hid]
    if kind == 'lock' and h.lock.typing and os.time() - b.at > (h.lock.typing.seconds or 45) + 10 then return end
    if kind == 'lock' then
        if run.unlocked or not near(src, P.lock, 3.0) then return end
        if (h.lock.item or '') ~= '' then
            if count(src, h.lock.item) <= 0 then return notify(src, ('%s 이(가) 없어요.'):format(itemLabel(h.lock.item)), 'error') end
            if h.lock.consume then take(src, h.lock.item, 1) end
        end
        run.unlocked = true
        if h.delivery then
            crewSay(run, ('%s 님이 금고를 열었어요! 은행 밖에 수송 트럭이 왔어요. 돈주머니를 들고 나와 트럭 뒤에 실으세요.'):format(nameOf(src)), 'success', 10000)
            if P.van then SpawnHeistVan(run, P.van) else TriggerClientEvent('bnd_raid:h:vanSpot', src, P.street) run.vanAsk = src end
            run.vanAt = os.time()
        else
            crewSay(run, ('%s 님이 잠금을 열었어요! 안쪽을 털 수 있어요.'):format(nameOf(src)), 'success', 9000)
        end
    else
        idx = tonumber(idx)
        local p = P.loot[idx]
        if idx ~= b.idx or not p or run.taken[idx] or (p.main and not run.unlocked) or not near(src, p, 3.0) or run.held[src] then return end
        run.taken[idx] = true
        local got = {}
        if p.main then
            for _, e in ipairs(h.main) do local t = not (h.delivery and e.money) and roll(run, src, e) if t then got[#got + 1] = t end end
            if h.reinforce and h.reinforce.max > 0 and not run.reinforced then
                run.reinforced = true
                TriggerClientEvent('bnd_raid:h:reinforce', src, P.backup or P.street)
                crewSay(run, '경비 증원이 오고 있어요! 은행 정문 쪽을 조심하세요!', 'error', 8000)
            end
            if h.delivery then run.held[src] = true got[#got + 1] = '돈주머니 1개 (밴에 실으세요 · [X] 내려놓기)' end
            run.got[src] = run.got[src] or { items = {}, money = 0, main = 0 }
            run.got[src].main = run.got[src].main + 1
        else
            local pool = {}
            for _, e in ipairs(h.extra) do if not (h.delivery and e.money) then pool[#pool + 1] = e end end
            local t = #pool > 0 and roll(run, src, pool[math.random(#pool)]) or nil
            if t then got[#got + 1] = t end
        end
        notify(src, #got > 0 and ('챙겼어요: ' .. table.concat(got, ', ')) or '가방이 가득 차서 못 챙겼어요.', #got > 0 and 'success' or 'error')
    end
    pushState(run)
end)

RegisterNetEvent('bnd_raid:h:guardNets', function(nets)
    local src = source
    local run = runOf(src)
    if not run or type(nets) ~= 'table' then return end
    for _, n in ipairs(nets) do if tonumber(n) then run.guardNets[#run.guardNets + 1] = tonumber(n) end end
    if #nets == 0 then run.guardsSpawned = false end   -- 다음에 들어오는 크루원이 다시 만들어요
end)

--------------------------------------------------------------------------------
-- 공용 목숨 · 포기 · 추격전
--------------------------------------------------------------------------------
local function dropBag(run, s)      -- 든 돈주머니를 그 자리에 내려놓기
    if not run.held[s] then return end
    run.held[s] = nil
    local c = GetEntityCoords(GetPlayerPed(s))
    run.bagSeq = run.bagSeq + 1
    run.ground[#run.ground + 1] = { id = run.bagSeq, x = c.x, y = c.y, z = c.z }
end
RegisterNetEvent('bnd_raid:h:bagDrop', function()
    local run = runOf(source)
    if not run or run.stage ~= 2 or not run.held[source] then return end
    dropBag(run, source)
    pushState(run)
end)
RegisterNetEvent('bnd_raid:h:bagPick', function(id)
    local src = source
    local run = runOf(src)
    if not run or run.stage ~= 2 or not run.inside[src] or run.held[src] then return end
    for i, b in ipairs(run.ground) do
        if b.id == tonumber(id) and near(src, b, 3.0) then
            table.remove(run.ground, i)
            run.held[src] = true
            return pushState(run)
        end
    end
end)
RegisterNetEvent('bnd_raid:h:bagLoad', function()
    local src = source
    local run = runOf(src)
    local van = run and entOf(run.vanNet)
    if not van or run.stage ~= 2 or not run.held[src] or #(GetEntityCoords(van) - GetEntityCoords(GetPlayerPed(src))) > 8.0 then return end
    run.held[src] = nil
    run.vanBags = run.vanBags + 1
    local total = mainTotal(run.hid)
    crewSay(run, ('돈주머니를 실었어요. (%d/%d)%s'):format(run.vanBags, total, run.vanBags >= total and ' 모두 실었어요! 트럭을 몰고 목표 지점으로 가세요.' or ''), 'success', 5000)
    pushState(run)
end)

-- 수송 트럭 (서버가 크루 세션에 만들어요)
local function heistCar(model, x, y, z, w, plate, bucket, crew, kind, fuel)
    local veh = CreateVehicleServerSetter(type(model) == 'number' and model or joaat(model), kind or 'automobile', x + 0.0, y + 0.0, z + 0.0, (w or 0.0) + 0.0)
    local t = GetGameTimer() + 5000
    while (not veh or veh == 0 or not DoesEntityExist(veh)) and GetGameTimer() < t do Wait(10) end
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    SetEntityRoutingBucket(veh, bucket)
    SetVehicleNumberPlateText(veh, plate)
    Entity(veh).state:set('fuel', fuel or 100.0, true)
    for _, s in ipairs(crew) do pcall(function() exports['qb-vehiclekeys']:GiveKeys(s, plate) end) end
    return NetworkGetNetworkIdFromEntity(veh)
end
-- 도주 차량으로 쓸 크루 차 고르기: 파티장 차 → 운전한 사람 차 → 아무 크루 차
local function pickCar(run, driver)
    local best, score = nil, 0
    for net, s in pairs(run.cars) do
        if entOf(net) then
            local n = s == run.leader and 3 or s == driver and 2 or 1
            if n > score then best, score = net, n end
        end
    end
    return best
end
-- 크루가 타고 온 차를 (x, y, z) 로: 멀리 있는 차는 서버가 못 옮겨서, 같은 차(모델 · 번호판 · 튜닝 · 연료)로 다시 만들고 원래 차는 지워요
local function bringCar(run, net, x, y, z, w, crew)
    local e = entOf(net)
    if not e then return nil end
    for seat = -1, 6 do if (GetPedInVehicleSeat(e, seat) or 0) ~= 0 then return nil, true end end      -- 누가 타고 있으면 그대로 둬요
    if #(GetEntityCoords(e) - vector3(x, y, z)) < 60.0 then return nil, true end                       -- 이미 근처에 있어요
    local model, plate, props = GetEntityModel(e), GetVehicleNumberPlateText(e), run.carProps[net]
    local okT, kind = pcall(function() return GetVehicleType(e) end)
    local fuel = tonumber(Entity(e).state.fuel) or 60.0
    local new = heistCar(model, x, y, z, w, plate, 0, crew, okT and kind or 'automobile', fuel)
    if not new then return nil end
    DeleteEntity(e)
    TriggerEvent('qb-garages:server:UpdateOutsideVehicle', (tostring(plate):gsub('^%s+', ''):gsub('%s+$', '')), new)      -- 차고 기록도 새 차로
    if props then TriggerClientEvent('bnd_raid:h:carProps', crew[1], new, props) end
    return new, nil, plate
end
function SpawnHeistVan(run, p)
    local D = H[run.hid].delivery
    if run.vanNet or run.vanMaking or not D then return end
    run.vanMaking = true
    local net = heistCar(D.van, p.x, p.y, p.z + 0.5, p.w, D.plate, run.bucket, crewList(run))
    run.vanMaking = nil
    if Runs[run.hid] ~= run then return delNet(net) end
    if not net then return end      -- 못 만들면 tick 이 다시 해요
    run.vanNet, run.vanFrom = net, vector3(p.x + 0.0, p.y + 0.0, p.z + 0.0)
    pushState(run)
end

-- 트럭 출발 확인 → delay 초 뒤 운전하는 사람 게임이 경찰 NPC 추격조를 만들어요
--   출발 = 다 싣고 운전석에 앉음 · 덜 실었어도 처음 자리에서 60m 넘게 가면
local function watchCops(run, now)
    local h = H[run.hid]
    local C = h.delivery and h.delivery.cops
    if not C or C.enabled == false or run.copsSent or run.vanBags <= 0 then return end
    local van = entOf(run.vanNet)
    if not van then return end
    local seat, driver = GetPedInVehicleSeat(van, -1), nil
    if seat and seat ~= 0 then for s in pairs(run.inside) do if GetPlayerPed(s) == seat then driver = s end end end
    if not run.departAt then
        if driver and (run.vanBags >= mainTotal(run.hid) or #(GetEntityCoords(van) - run.vanFrom) > 60.0) then run.departAt = now end
        return
    end
    if now - run.departAt < (C.delay or 30) then return end
    local who, bd = driver, 200.0
    if not who then      -- 운전석이 비었으면 트럭에서 가장 가까운 크루
        for s in pairs(run.inside) do
            local d = #(GetEntityCoords(GetPlayerPed(s)) - GetEntityCoords(van))
            if d < bd then who, bd = s, d end
        end
    end
    if not who then return end
    run.copsSent, run.copsBy = true, who
    GlobalState.bndHeistCops = true
    TriggerClientEvent('bnd_raid:h:cops', who, run.vanNet)
end
RegisterNetEvent('bnd_raid:h:copNets', function(nets)
    local run = runOf(source)
    if not run or run.copsBy ~= source or type(nets) ~= 'table' then return end
    run.copNets = run.copNets or {}
    for _, n in ipairs(nets) do if tonumber(n) and #run.copNets < 40 then run.copNets[#run.copNets + 1] = tonumber(n) end end
    if run.stage ~= 2 then return clearCops(run) end      -- 그사이 운송이 끝났으면 바로 치워요
    if #nets == 0 and (run.copTry or 0) < 5 then run.copTry, run.copsSent = (run.copTry or 0) + 1, false return end
    if #nets > 0 then crewSay(run, '경찰 추격조가 따라붙었어요! 트럭을 지키면서 목표 지점까지 가세요!', 'error', 8000) end
end)
RegisterNetEvent('bnd_raid:h:vanSpot', function(p)      -- 은행 앞 도로 자리 (해킹한 사람 게임이 찾아요)
    local run = runOf(source)
    if not run or run.vanAsk ~= source or type(p) ~= 'table' then return end
    local x, y, z, w = tonumber(p.x), tonumber(p.y), tonumber(p.z), tonumber(p.w) or 0.0
    local st = HP[run.hid].street
    if not (x and y and z) or #(vector3(x, y, z) - vector3(st.x, st.y, st.z)) > 80.0 then x, y, z, w = st.x, st.y, st.z, st.w end
    SpawnHeistVan(run, { x = x, y = y, z = z, w = w })
end)

-- 운송 완료 → 원래 세계로 · 보상 · 평판 · 경찰 추격전
RegisterNetEvent('bnd_raid:h:deliver', function()
    local src = source
    local run = runOf(src)
    local h = run and H[run.hid]
    local van = run and entOf(run.vanNet)
    if not van or not h.delivery or run.stage ~= 2 or not run.inside[src] then return end
    local D, drop, total = h.delivery, HP[run.hid].dropoff, mainTotal(run.hid)
    if GetPedInVehicleSeat(van, -1) ~= GetPlayerPed(src) then return notify(src, '수송 트럭을 운전해서 와야 해요.', 'error') end
    local c = GetEntityCoords(van)
    local a, dx, dy = math.rad(drop.w or 0.0), c.x - drop.x, c.y - drop.y      -- 주차 칸 안인지 (칸이 향하는 방향으로 돌려서)
    if math.abs(dx * math.cos(a) + dy * math.sin(a)) > D.zone.w / 2 + 1.5 or math.abs(-dx * math.sin(a) + dy * math.cos(a)) > D.zone.l / 2 + 1.5 or math.abs(c.z - drop.z) > 8.0 then
        return notify(src, '트럭을 표시된 네모 안에 세워 주세요.', 'error')
    end
    if run.vanBags < total then return notify(src, ('돈주머니를 모두 실어야 해요. (%d/%d)'):format(run.vanBags, total), 'error', 8000) end
    run.stage = 3
    run.pursuitEnds = os.time() + h.pursuit
    local heading, net = GetEntityHeading(van), run.vanNet
    run.vanNet, run.held, run.ground = nil, {}, {}
    delNet(net)
    clearCops(run)
    local mine = pickCar(run, src)      -- 타고 온 차 1대
    freeCars(run)
    for s in pairs(run.inside) do if GetPlayerName(s) then SetPlayerRoutingBucket(s, 0) end end
    run.inside = {}

    local team = {}
    for _, s in ipairs(crewList(run)) do if run.entered[s] then team[#team + 1] = s end end
    local boss = team[1]      -- 파티장 (안 왔거나 나갔으면 온 사람 중 첫 번째)
    for _, s in ipairs(team) do if s == run.leader then boss = s end end
    local dirty = D.dirty
    for _, s in ipairs(team) do
        local MP = QBCore.Functions.GetPlayer(s)
        if MP then MP.Functions.AddMoney('bank', D.bank, 'bnd_raid:heist_delivery') end
        addRep(s, -(h.repLoss or 0))
        notify(s, ('운송 성공! %s이 계좌로 들어왔어요. (평판 -%d)'):format(won(D.bank), h.repLoss or 0), 'success', 12000)
        TriggerClientEvent('bnd_raid:client:celebrate', s, { title = '운송 성공', top = '운송', big = '성공', cash = D.bank, cashTop = '계좌로 받은 돈', seconds = 11 })
        track(s, h.name, ('%s 일당이 도주 중이에요'):format(h.short or h.name), h.pursuit)
    end
    if boss then
        if dirtyAdd(boss, dirty) then
            run.got[boss] = run.got[boss] or { items = {}, money = 0, main = 0 }
            run.got[boss].money = run.got[boss].money + dirty
            lockDirty(boss, true)
            crewSay(run, ('%s 님이 검은돈 %s을 받았어요. 추격전이 끝날 때까지 버리거나 건넬 수 없어요. 지켜 주세요!'):format(nameOf(boss), won(dirty)), 'success', 12000)
        else
            notify(boss, '가방에 검은돈을 넣지 못했어요. 관리자에게 알려 주세요.', 'error', 12000)
            print(('[bnd_raid] 검은돈 지급 실패: %s · %s'):format(nameOf(boss), won(dirty)))
        end
    end
    crewSay(run, ('경보가 울렸어요! %d분 동안 경찰에게 잡히면 검은돈과 챙긴 것을 빼앗겨요!'):format(math.floor(h.pursuit / 60)), 'error', 12000)
    print(('[bnd_raid] %s #%d 운송 성공 · 주머니 %d개 · 검은돈 %s'):format(h.name, run.id, run.vanBags, won(dirty)))
    pushState(run)
    -- 도주 차량: 트럭이 지나온 쪽에 · 크루가 타고 온 차 1대 (없으면 기본 차)
    local r = math.rad(heading)
    local gx, gy, gz = c.x + math.sin(r) * 8.0, c.y - math.cos(r) * 8.0, c.z + 0.3
    if mine then
        table.sort(team, function(a, b) return a == src and b ~= src end)      -- 트럭을 몬 사람 게임이 튜닝을 입혀요
        local own, here, plate = bringCar(run, mine, gx, gy, gz, heading, team)
        if own then return crewSay(run, ('타고 온 차(%s)가 뒤에 준비돼 있어요. 타고 도망치세요!'):format((tostring(plate):gsub('%s+$', ''))), 'primary', 9000) end
        if here then return crewSay(run, '타고 온 차가 근처에 있어요. 타고 도망치세요!', 'primary', 9000) end
    end
    local g = heistCar(D.getaway, gx, gy, gz, heading, D.getawayPlate, 0, team)
    if Runs[run.hid] == run then run.getaway = g if g then crewSay(run, ('도주 차량(%s)이 뒤에 준비돼 있어요. 타고 도망치세요!'):format(D.getawayPlate), 'primary', 9000) end
    else delNet(g) end
end)

local function reviveHere(s, msg) if GetResourceState('bnd_death') == 'started' then pcall(function() exports['bnd_death']:Revive(s, { msg = msg }) end) end end
AddEventHandler('bnd_death:server:downed', function(s)
    s = tonumber(s)
    local run = s and runOf(s)
    if not run or run.stage >= 3 then return end
    if run.held[s] then dropBag(run, s) pushState(run) end
    local id = run.id
    if not run.kitUsed and GetResourceState('bnd_pandora') == 'started' then
        local okK, used = pcall(function() return exports['bnd_pandora']:UseReviveKit(s) end)
        if okK and used then
            run.kitUsed = true
            crewSay(run, ('%s 님이 긴급 소생 팩으로 바로 일어나요! (이번 작전에서는 더 못 써요)'):format(nameOf(s)), 'success', 8000)
            SetTimeout(500, function() reviveHere(s, '긴급 소생 팩으로 다시 일어났어요.') end)
            return
        end
    end
    if run.lives > 0 then
        run.lives = run.lives - 1
        local left = run.lives
        crewSay(run, ('%s 님이 쓰러졌어요! 공용 목숨을 1개 써서 다시 일어나요. (남은 목숨 %d개)'):format(nameOf(s), left), left > 0 and 'primary' or 'error', 8000)
        pushState(run)
        SetTimeout(3000, function() if Runs[run.hid] and Runs[run.hid].id == id then reviveHere(s, ('공용 목숨으로 다시 일어났어요. (남은 목숨 %d개)'):format(left)) end end)
    else
        endRun(run, ('%s 님이 쓰러졌어요. 공용 목숨을 다 써서 작전 실패.'):format(nameOf(s)), false)
        SetTimeout(3000, function() reviveHere(s, '작전 실패. 원래 세계로 돌아왔어요.') end)
    end
end)

RegisterNetEvent('bnd_raid:server:quit', function()   -- F5 (에이전시와 같은 이벤트 · 내가 이 습격 크루일 때만)
    local src = source
    local run = runOf(src)
    if not run then return end
    if run.stage >= 3 then
        takeBack(run)
        return endRun(run, ('%s 님이 도주를 포기했어요. 이번에 챙긴 것은 사라져요. (%s)'):format(nameOf(src), H[run.hid].delivery and '받은 검은돈도 사라지고, 계좌로 받은 돈만 그대로예요' or '클리어 보상은 그대로예요'), false)
    end
    endRun(run, ('%s 님이 작전을 포기했어요. 작전 실패. 이번에 챙긴 것은 사라져요.'):format(nameOf(src)), false)
end)

local function freeNow(s)
    local MP = GetPlayerName(s) and QBCore.Functions.GetPlayer(s)
    if not MP then return false end
    local m = MP.PlayerData.metadata or {}
    return not (m.isdead or m.inlaststand or m.ishandcuffed or (tonumber(m.bnd_jail) or 0) > 0)
end

local function payPolice(nearSrc, value, title)
    if value <= 0 then return end
    local all, close = {}, {}
    local c = GetEntityCoords(GetPlayerPed(nearSrc))
    for o, P in pairs(QBCore.Functions.GetQBPlayers()) do
        if isPoliceP(P) and P.PlayerData.job.onduty ~= false then
            all[#all + 1] = P
            if #(GetEntityCoords(GetPlayerPed(o)) - c) <= (Config.SeizeShareRadius or 80.0) then close[#close + 1] = P end
        end
    end
    local list = #close > 0 and close or all
    if #list == 0 then return end
    local each = math.floor(value / #list)
    for _, P in ipairs(list) do
        P.Functions.AddMoney('bank', each, 'bnd_raid:heist_seize')
        notify(P.PlayerData.source, ('%s 일당 검거! 압수 포상금 %s 을(를) 계좌로 받았어요.'):format(title, won(each)), 'success', 9000)
    end
end

local function seize(run, s)
    local value, got = 0, {}
    local g = run.got[s] or { items = {} }
    for item, n in pairs(g.items or {}) do
        local t = take(s, item, math.min(n, count(s, item)))
        if t > 0 then value = value + t * (Config.HeistSell[item] or 0) got[#got + 1] = ('%s %d'):format(itemLabel(item), t) end
    end
    local m = dirtyTake(s, g.money or 0) or 0
    if m > 0 then value = value + math.floor(m * 0.1) got[#got + 1] = '검은돈 ' .. won(m) end   -- 검은돈은 10% 만 포상금
    if #got > 0 then
        notify(s, '경찰에게 잡혀서 압수당했어요: ' .. table.concat(got, ', '), 'error', 9000)
        payPolice(s, value, H[run.hid].short or H[run.hid].name)
    end
end

-- 추격전 끝: 보상은 빠져나올 때 이미 줬어요. 안 잡힌 사람은 챙긴 것을 지킨 거예요
local function finishPursuit(run)
    local h, winners = H[run.hid], 0
    for _, s in ipairs(crewList(run)) do
        if run.entered[s] and not run.caught[s] and freeNow(s) then
            winners = winners + 1
            notify(s, ('경찰을 따돌렸어요! %s에서 챙긴 것을 모두 지켰어요.'):format(h.short or h.name), 'success', 12000)
            TriggerClientEvent('bnd_raid:client:celebrate', s, { title = '도주 성공', top = ('T%d 습격'):format(h.tier), big = '완료', seconds = 11 })
        end
    end
    if winners == 0 then return endRun(run, '크루 모두 경찰에게 잡혔어요. 챙긴 것을 지키지 못했어요.', false) end
    endRun(run, nil, true)
end

local function tick()
    local now = os.time()
    for _, run in pairs(Runs) do
        for s in pairs(run.crew) do if not GetPlayerName(s) then run.crew[s] = nil run.inside[s] = nil end end
        local W = H[run.hid].walkIn
        if run.vanNet and run.stage == 2 then
            local van = entOf(run.vanNet)
            if not van or GetVehicleEngineHealth(van) <= -3500.0 then endRun(run, '수송 트럭이 부서져서 돈을 잃었어요. 작전 실패.', false) end
        end
        if H[run.hid].delivery and run.unlocked and run.stage == 2 and not run.vanNet and not run.vanMaking and now - (run.vanAt or 0) >= 8 then   -- 트럭이 안 왔으면 다시
            run.vanAt = now
            local P, who = HP[run.hid], next(run.inside)
            if P.van then CreateThread(function() SpawnHeistVan(run, P.van) end)
            elseif who then run.vanAsk = who TriggerClientEvent('bnd_raid:h:vanSpot', who, P.street) end
        end
        if run.vanNet and run.stage == 2 and Runs[run.hid] == run then watchCops(run, now) end
        if W and run.stage == 2 and Runs[run.hid] == run then      -- 순간이동 등으로 나가면 여기서 정리
            for _, s in ipairs(crewList(run)) do
                if run.stage == 2 and run.inside[s] and zoneDist(s, W) > W.leave + 15.0 then walkOut(run, s) end
            end
        end
        if not next(run.crew) then endRun(run, nil, false)
        elseif run.stage == 1 and now - run.startedAt > 3600 then endRun(run, '작전 시간이 지나 계약이 취소됐어요.', false)
        elseif run.stage == 2 and run.endsAt and now > run.endsAt then endRun(run, '시간이 다 됐어요. 경비 지원이 도착했어요. 작전 실패.', false)
        elseif run.stage == 3 then
            if now >= run.pursuitEnds then finishPursuit(run)
            else
                local free = 0
                for s in pairs(run.crew) do
                    if run.entered[s] and not run.caught[s] and not freeNow(s) then
                        run.caught[s] = true
                        lockDirty(s, false)
                        seize(run, s)
                        stopTrack(s)
                        TriggerClientEvent('bnd_raid:h:ended', s, false)
                        crewSay(run, ('%s 님이 경찰에게 잡혔어요!'):format(nameOf(s)), 'error', 8000)
                    end
                    if run.entered[s] and not run.caught[s] then free = free + 1 end
                end
                if free == 0 then endRun(run, '크루 모두 경찰에게 잡혔어요. 챙긴 것을 지키지 못했어요.', false) end
            end
        end
        if Runs[run.hid] == run then pushState(run) end
    end
end
AddEventHandler('bnd_raid:htick', tick)   -- 시험용
CreateThread(function() while true do Wait(3000) tick() end end)

AddEventHandler('bnd_police:server:pursuitGivenUp', function(srcs)
    if type(srcs) ~= 'table' then return end
    for _, s in ipairs(srcs) do
        local run = runOf(tonumber(s) or -1)
        if run and run.stage == 3 then crewSay(run, '경찰이 추격을 포기했어요! 도주 성공!', 'success', 9000) return finishPursuit(run) end
    end
end)
AddEventHandler('playerDropped', function()
    local run = runOf(source)
    if run and run.held[source] then dropBag(run, source) end
    if run then run.crew[source] = nil run.inside[source] = nil end
end)

-- 경찰 추격전 중인지 (은행 · 무기고)
exports('HeistPursuit', function(src)
    src = tonumber(src) or -1
    local run = runOf(src)
    return run ~= nil and run.stage == 3 and not run.caught[src]
end)
exports('HeistActive', function(src) return runOf(tonumber(src) or -1) ~= nil end)

--------------------------------------------------------------------------------
-- 관리자: /heiststart bank|military · /heiststop · /heistpoint
--------------------------------------------------------------------------------
local ALIAS = { bank = 'op_bank', military = 'op_military', t3 = 'op_bank', t4 = 'op_military' }
local function hidOf(a) a = tostring(a or ''):lower() return ALIAS[a] or (H[a] and a) or nil end

QBCore.Commands.Add('heiststart', '은행(T3) · 군사기지(T4) 습격 바로 시작 (관리자 테스트 · 조건 무시)', { { name = '습격', help = 'bank · military' } }, false, function(src, args)
    local hid = hidOf(args[1])
    if not hid then return notify(src, '예: /heiststart bank · /heiststart military', 'primary') end
    ReadyAt[hid] = 0
    local ok, err = HeistAssign(src, hid, true)
    if not ok then notify(src, err, 'error') end
end, 'admin')
QBCore.Commands.Add('heiststop', '진행 중인 은행 · 군사기지 습격 끝내기 (관리자)', { { name = '습격', help = 'bank · military (비우면 모두)' } }, false, function(src, args)
    local hid, n = hidOf(args[1]), 0
    for k, run in pairs(Runs) do if not hid or k == hid then endRun(run, '관리자가 습격을 끝냈어요.', false) ReadyAt[k] = 0 n = n + 1 end end
    notify(src, n > 0 and ('습격 %d개를 끝냈어요.'):format(n) or '진행 중인 습격이 없어요.')
end, 'admin')

QBCore.Commands.Add('heistpoint', '은행 · 군사기지 습격 자리 저장 (관리자): [bank|military] street · spawn · lock · loot [main] · guard · undo loot|guard · clear loot|guard · go 자리', {
    { name = '습격', help = 'bank · military' }, { name = '종류', help = 'street · spawn · lock · van · drop · backup · loot · guard · undo · clear · go · list' }, { name = '옵션', help = 'loot main · undo/clear loot|guard · go street|spawn|lock' },
}, false, function(src, args)
    local hid = hidOf(args[1])
    local kind, opt = tostring(args[2] or ''), tostring(args[3] or '')
    if not hid then return notify(src, '예: /heistpoint bank lock · /heistpoint military loot main · /heistpoint bank go lock', 'primary', 9000) end
    local P = HP[hid]
    local ped = GetPlayerPed(src)
    local c, hd = GetEntityCoords(ped), GetEntityHeading(ped)
    local here = { x = math.floor(c.x * 100) / 100, y = math.floor(c.y * 100) / 100, z = math.floor(c.z * 100) / 100, w = math.floor(hd) }
    if kind == 'street' or kind == 'spawn' or kind == 'lock' or kind == 'van' or kind == 'drop' or kind == 'backup' then
        P[kind == 'drop' and 'dropoff' or kind] = here saveHP()
        return notify(src, ('%s %s 자리를 저장했어요.'):format(H[hid].short, kind), 'success')
    elseif kind == 'loot' then
        here.main = opt == 'main' or nil
        P.loot[#P.loot + 1] = here saveHP()
        return notify(src, ('털 자리 #%d 저장%s'):format(#P.loot, here.main and ' (잠금 연 뒤 · 금고/무기고)' or ' (서랍 · 보급품)'), 'success')
    elseif kind == 'guard' then
        P.guards[#P.guards + 1] = here saveHP()
        return notify(src, ('경비 자리 #%d 저장'):format(#P.guards), 'success')
    elseif (kind == 'undo' or kind == 'clear') and (opt == 'loot' or opt == 'guard') then
        local key = opt == 'loot' and 'loot' or 'guards'
        if kind == 'clear' then P[key] = {} elseif #P[key] > 0 then table.remove(P[key]) end
        saveHP()
        return notify(src, ('남은 %s 자리 %d개'):format(opt == 'loot' and '털' or '경비', #P[key]), 'success')
    elseif kind == 'go' then
        local p = P[opt == 'drop' and 'dropoff' or opt ~= '' and opt or 'street']
        if not p then return notify(src, 'go street · spawn · lock · van · drop', 'primary') end
        SetEntityCoords(ped, p.x + 0.0, p.y + 0.0, p.z + 0.0, false, false, false, false)
        return
    elseif kind == 'list' then
        return notify(src, ('%s: 털 자리 %d개 (금고/무기고 %d) · 경비 %d명 · 잠금 %s'):format(H[hid].short, #P.loot, mainTotal(hid), #P.guards, P.lock and '있음' or '없음'), 'primary', 9000)
    end
    notify(src, '종류: street · spawn · lock · loot [main] · guard · undo loot|guard · clear loot|guard · go · list', 'primary', 9000)
end, 'admin')
-- 은행 경비 · 장물 자리: 서 있는 자리에 추가 · 가까운 것 지우기 (돈주머니 자리는 안 건드려요)
local function bankSpots(kind)
    local P = HP.op_bank
    return kind == 'guard' and P.guards or P.loot, kind == 'guard' and '경비' or '장물'
end
local function spotCount(kind)
    local n = 0
    for _, p in ipairs((bankSpots(kind))) do if not p.main then n = n + 1 end end
    return n
end
local function addSpot(kind)
    return function(src)
        local list, name = bankSpots(kind)
        if spotCount(kind) >= 40 then return notify(src, ('%s 자리는 40곳까지예요.'):format(name), 'error') end
        local c, h = GetEntityCoords(GetPlayerPed(src)), GetEntityHeading(GetPlayerPed(src))
        list[#list + 1] = { x = math.floor(c.x * 100) / 100, y = math.floor(c.y * 100) / 100, z = math.floor(c.z * 100) / 100, w = math.floor(h) }
        saveHP()
        notify(src, ('은행 %s 자리를 저장했어요. (모두 %d곳 · 다음 습격부터)'):format(name, spotCount(kind)), 'success')
    end
end
local function delSpot(kind)
    return function(src, args)
        if Runs.op_bank then return notify(src, '은행 습격이 진행 중일 때는 지울 수 없어요. (/heiststop)', 'error') end
        local list, name = bankSpots(kind)
        local c, bi, bd = GetEntityCoords(GetPlayerPed(src)), nil, 5.0
        for i = #list, 1, -1 do
            if not list[i].main then
                if args and args[1] == '전부' then table.remove(list, i)
                else
                    local d = #(c - vector3(list[i].x + 0.0, list[i].y + 0.0, list[i].z + 0.0))
                    if d <= bd then bi, bd = i, d end
                end
            end
        end
        if not (args and args[1] == '전부') then
            if not bi then return notify(src, ('5m 안에 %s 자리가 없어요. /heistshow 로 찾아보세요.'):format(name), 'error') end
            table.remove(list, bi)
        end
        saveHP()
        notify(src, ('은행 %s 자리를 지웠어요. (남은 %d곳)'):format(name, spotCount(kind)), 'success')
    end
end
local ALL = { { name = '전부', help = '비우면 5m 안 가장 가까운 한 곳 · 전부 = 모두 지우기' } }
QBCore.Commands.Add('은행경비추가', '서 있는 자리를 은행 경비 자리로 저장 (관리자)', {}, false, addSpot('guard'), 'admin')
QBCore.Commands.Add('은행경비삭제', '가까운 은행 경비 자리 지우기 (관리자)', ALL, false, delSpot('guard'), 'admin')
QBCore.Commands.Add('은행장물추가', '서 있는 자리를 은행 장물 자리로 저장 (관리자)', {}, false, addSpot('loot'), 'admin')
QBCore.Commands.Add('은행장물삭제', '가까운 은행 장물 자리 지우기 (관리자)', ALL, false, delSpot('loot'), 'admin')

QBCore.Commands.Add('heistshow', '은행 · 군사기지 습격 자리 표시 켜고 끄기 (관리자)', {}, false, function(src)
    TriggerClientEvent('bnd_raid:h:toggleShow', src, HP)
end, 'admin')

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, run in pairs(Runs) do
        delNet(run.vanNet)
        clearCops(run)
        freeCars(run)
        for s in pairs(run.crew) do lockDirty(s, false) end
    end
end)
