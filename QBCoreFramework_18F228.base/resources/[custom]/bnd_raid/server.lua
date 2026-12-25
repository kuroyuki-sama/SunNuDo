local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands', 'Shared' })

local function notify(src, msg, kind, ms) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', ms or 6000) end
local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end
local function isAdmin(src) return QBCore.Functions.HasPermission(src, 'admin') or QBCore.Functions.HasPermission(src, 'god') or IsPlayerAceAllowed(src, 'command') end
local function itemLabel(item) return ((QBCore.Shared.Items or {})[item] or {}).label or item end

--------------------------------------------------------------------------------
-- 자리 (points.json → 없으면 config 기본값)
--------------------------------------------------------------------------------
local Points = {}
local function loadPoints()
    local raw = LoadResourceFile(GetCurrentResourceName(), 'points.json')
    local saved = raw and json.decode(raw) or {}
    Points = {}
    for k, v in pairs(Config.DefaultPoints) do Points[k] = v end
    for k, v in pairs(saved or {}) do Points[k] = v end
    Points.loot = Points.loot or {}
    Points.guards = Points.guards or {}
    if not Points.agents or #Points.agents == 0 then Points.agents = Config.Agents end
end
local function savePoints()
    SaveResourceFile(GetCurrentResourceName(), 'points.json', json.encode(Points, { indent = true }), -1)
    TriggerClientEvent('bnd_raid:client:points', -1, Points)
end
loadPoints()

local function v3(p) return vector3(p.x + 0.0, p.y + 0.0, p.z + 0.0) end
local function near(src, p, r)
    if not p then return false end
    return #(GetEntityCoords(GetPlayerPed(src)) - v3(p)) <= (r or 3.0)
end

RegisterNetEvent('bnd_raid:server:sync', function() TriggerClientEvent('bnd_raid:client:points', source, Points) end)

-- 노트북 자리: '기밀' 자리 · 없으면 사무실 첫 자리
local function laptopIndex()
    for i, p in ipairs(Points.loot) do if p.quest then return i end end
    for i, p in ipairs(Points.loot) do if (p.zone or 'office') == 'office' then return i end end
    return nil
end

--------------------------------------------------------------------------------
-- 습격 상태 (한 번에 한 크루)
--   stage 1 잠입 전 · 2 건물 안 (해킹 · 털기) · 3 에이전트에게 USB 전달 · 4 경찰 추격전
--------------------------------------------------------------------------------
local Run = nil
local NextRun = 0
local ReadyAt = 0
local PlayerReady = {}
local finishPursuit, autoSeize, finishHack

local function crewList(run)
    local l = {}
    for s in pairs(run.crew) do l[#l + 1] = s end
    table.sort(l)
    return l
end
local function toCrew(run, ev, ...) for _, s in ipairs(crewList(run)) do TriggerClientEvent(ev, s, ...) end end
local function crewSay(run, msg, kind, ms) for _, s in ipairs(crewList(run)) do notify(s, msg, kind, ms) end end

local function nameOf(s)
    local P = QBCore.Functions.GetPlayer(s)
    local c = P and P.PlayerData.charinfo
    if c and (c.lastname or c.firstname) then return (c.lastname or '') .. (c.firstname or '') end
    return GetPlayerName(s) or '크루'
end

local function isPoliceP(P)
    local j = P and P.PlayerData.job or {}
    for _, n in ipairs(Config.PoliceJobs or { 'police' }) do if j.name == n then return true end end
    return j.type == 'leo'
end

local function countPolice()
    local n = 0
    for _, P in pairs(QBCore.Functions.GetQBPlayers()) do
        if isPoliceP(P) and P.PlayerData.job.onduty then n = n + 1 end
    end
    return n
end

local function addRep(s, d) if GetResourceState('bnd_underground') == 'started' then pcall(function() exports['bnd_underground']:AddRep(s, d) end) end end
local function stopTrack(s) if GetResourceState('bnd_police') == 'started' then pcall(function() exports['bnd_police']:StopTrack(s) end) end end
local function track(s, title, msg, secs)
    if GetResourceState('bnd_police') == 'started' then pcall(function() exports['bnd_police']:TrackSuspect(s, title, msg, secs) end) end
end
local function count(s, item)
    local ok, n = pcall(function() return exports['qb-inventory']:GetItemCount(s, item) end)
    return ok and tonumber(n) or 0
end
local function take(s, item, n)
    if n <= 0 then return 0 end
    local ok, r = pcall(function() return exports['qb-inventory']:RemoveItem(s, item, n, false, 'bnd_raid') end)
    if not ok or not r then return 0 end
    local info = (QBCore.Shared.Items or {})[item]
    if info then TriggerClientEvent('qb-inventory:client:ItemBox', s, info, 'remove', n) end
    return n
end

local function publicState(run)
    if not run then return nil end
    local inside, mine = {}, {}
    for s, z in pairs(run.inside) do inside[tostring(s)] = z end
    local taken = {}
    for i in pairs(run.taken) do taken[tostring(i)] = true end
    local now = os.time()
    local left
    if run.stage == 2 and run.endsAt then left = math.max(0, run.endsAt - now)
    elseif run.stage == 3 and run.deliverEnds then left = math.max(0, run.deliverEnds - now)
    elseif run.stage == 4 and run.pursuitEnds then left = math.max(0, run.pursuitEnds - now) end
    return {
        id = run.id, stage = run.stage, taken = taken, laptop = laptopIndex(), hacked = run.hacked, usbBy = run.usbBy,
        vaultOpen = run.vaultOpen, vaultTaken = run.vaultTaken, inside = inside, left = left,
        agent = run.agent, crew = #crewList(run), lives = run.lives, lootTotal = #Points.loot - (laptopIndex() and 1 or 0),
        lootTaken = (function() local n = 0 for i in pairs(run.taken) do if i ~= laptopIndex() then n = n + 1 end end return n end)(),
    }
end
local function pushState(run)
    local st = publicState(run)
    for _, s in ipairs(crewList(run)) do
        if not (run.caught and run.caught[s]) then TriggerClientEvent('bnd_raid:client:state', s, st) end   -- 잡힌 사람은 작전 화면이 끝나요
    end
end

-- 실패하면 이번에 챙긴 장물 · USB 를 거둬 가요 (가방에 남은 만큼)
local function takeBack(run)
    for s, items in pairs(run.got or {}) do
        if GetPlayerName(s) then
            for item, n in pairs(items) do take(s, item, math.min(n, count(s, item))) end
        end
    end
end

local function endRun(reason, ok, noRep)
    local run = Run
    if not run then return end
    Run = nil
    for s in pairs(run.inside) do
        if GetPlayerName(s) then
            SetPlayerRoutingBucket(s, 0)
            local p = Points.street
            SetEntityCoords(GetPlayerPed(s), p.x, p.y, p.z, false, false, false, false)
        end
    end
    for _, net in ipairs(run.guardNets) do
        local e = NetworkGetEntityFromNetworkId(net)
        if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
    end
    if not ok and (run.stage or 0) <= 3 then takeBack(run) end
    -- USB 는 작전이 끝나면 쓸모없어요
    for s in pairs(run.crew) do if GetPlayerName(s) then take(s, Config.Usb.item, count(s, Config.Usb.item)) end end
    toCrew(run, 'bnd_raid:client:ended', ok == true)
    if reason then crewSay(run, reason, ok and 'success' or 'error', 9000) end
    for s in pairs(run.crew) do stopTrack(s) end
    ReadyAt = os.time() + (Config.Cooldown or 0)
    -- 끝나면 (성공 · 실패 · 중단) 그 크루 모두 개인 대기 시간
    for _, cid in pairs(run.cids or {}) do PlayerReady[cid] = os.time() + (Config.PlayerCooldown or 0) end
    print(('[bnd_raid] 습격 #%d 끝 (%s)'):format(run.id, ok and '성공' or tostring(reason)))
end

--------------------------------------------------------------------------------
-- 시작: 거점 작전관이 계약을 넘겨줘요  exports.bnd_raid:AssignHeistContract(src)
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

local function partyOf(src)
    local members = { src }
    if GetResourceState('bnd_party') == 'started' then
        local ok, list = pcall(function() return exports.bnd_party:GetPartyMembers(src) end)
        if ok and type(list) == 'table' and #list > 0 then members = list end
    end
    return members
end

local function assign(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return false, '플레이어 정보를 찾을 수 없어요.' end
    if Run then return false, '지금 다른 크루가 작전 중이에요.' end
    if not repOk(src) then return false, ('파티장 평판이 %d 이하여야 해요.'):format(Config.MaxRep) end
    local now = os.time()
    if now < ReadyAt then return false, ('경비가 강화돼서 %d분 뒤에 다시 열려요.'):format(math.ceil((ReadyAt - now) / 60)) end
    if countPolice() < Config.MinPolice then return false, ('출근한 경찰이 %d명 이상 있어야 해요.'):format(Config.MinPolice) end
    local members = partyOf(src)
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
    if not laptopIndex() then return false, '아직 노트북 · 털 자리가 정해지지 않았어요. (관리자 /raidpoint loot quest)' end
    if #Points.agents == 0 then return false, '에이전트 자리가 없어요. (관리자 /raidpoint agent)' end
    local a = Points.agents[math.random(#Points.agents)]
    NextRun = NextRun + 1
    Run = { id = NextRun, bucket = Config.BucketBase + NextRun, crew = crew, cids = cids, stage = 1, inside = {}, taken = {}, begin = {},
        got = {}, spawned = {}, guardNets = {}, vaultOpen = false, vaultTaken = false, startedAt = now, endsAt = nil,
        hacked = false, hacking = nil, hackRetryAt = 0, usbBy = nil, caught = {}, lives = (Config.Lives and Config.Lives.Count) or 2,
        agent = { name = a.name or '에이전트', x = a.x, y = a.y, z = a.z, w = a.w or 0.0 } }
    SetRoutingBucketPopulationEnabled(Run.bucket, false)
    SetRoutingBucketEntityLockdownMode(Run.bucket, 'inactive')   -- 'relaxed' 는 스크립트가 만든 경비 · 차량을 막아요 (자연 생성은 위에서 꺼요)
    for m in pairs(crew) do
        TriggerClientEvent('bnd_raid:client:brief', m, Points.street, Config.Name)
        notify(m, ('[%s] 작전 시작! 지도에 찍힌 건물 앞 초록 원으로 가서 잠입하세요. (크루 %d명)'):format(Config.Name, #crewList(Run)), 'success', 9000)
    end
    pushState(Run)
    print(('[bnd_raid] 습격 #%d 시작 · 크루 %d명 · 리더 %s'):format(Run.id, #crewList(Run), GetPlayerName(src) or src))
    return true
end
-- op = 강실장 작전 id · op_bank / op_military 는 heist_server.lua (T3 · T4), 나머지는 에이전시
exports('AssignHeistContract', function(src, op)
    if op and Config.Heists and Config.Heists[op] then return HeistAssign(src, op) end
    return assign(src)
end)
-- 경찰 추격전 중인지 (언더그라운드 출입 막기 · bnd_hideout) · 잡힌 사람은 추격이 끝난 거예요
exports('AgencyPursuit', function(src)
    src = tonumber(src)
    return Run ~= nil and Run.stage == 4 and Run.crew[src] == true and not Run.caught[src]
end)
exports('AgencyBusy', function(src) return Run ~= nil and Run.crew[tonumber(src)] == true end)

-- 강실장 작전 창에 보여 줄 조건 (bnd_hideout): { { label, ok, text }, ... }
exports('ContractStatus', function(src, op)
    if op and Config.Heists and Config.Heists[op] then return HeistStatus(src, op) end
    local now = os.time()
    local rows = {}
    local members = partyOf(src)
    rows[#rows + 1] = { label = '다른 크루가 작전 중이 아님', ok = Run == nil, text = Run and '진행 중' or nil }
    if (Config.Cooldown or 0) > 0 then
        rows[#rows + 1] = { label = '작전 대기 시간', ok = now >= ReadyAt, text = now < ReadyAt and (math.ceil((ReadyAt - now) / 60) .. '분 뒤') or nil }
    end
    if Config.MaxRep then
        local r = repOf(src)
        rows[#rows + 1] = { label = ('파티장 평판 %d 이하'):format(Config.MaxRep), ok = r == nil or r <= Config.MaxRep, text = (r and r > Config.MaxRep) and '평판 부족' or nil }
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

-- 관리자 테스트
QBCore.Commands.Add('raidstart', '에이전시 본부 털기 바로 시작 (관리자 테스트)', {}, false, function(src)
    ReadyAt = 0
    local P = QBCore.Functions.GetPlayer(src)
    if P then PlayerReady[P.PlayerData.citizenid] = 0 end
    local ok, err = assign(src)
    if not ok then notify(src, err, 'error') end
end, 'admin')
QBCore.Commands.Add('raidstop', '진행 중인 습격 끝내기 (관리자)', {}, false, function(src)
    if not Run then return notify(src, '진행 중인 습격이 없어요.') end
    endRun('관리자가 습격을 끝냈어요.', false)
    ReadyAt = 0
end, 'admin')

-- F5 작전 포기 (크루 누구나 · 크루 전체 실패 · 평판은 그대로 · 이번에 챙긴 장물은 사라져요)
RegisterNetEvent('bnd_raid:server:quit', function()
    local src = source
    if not Run or not Run.crew[src] then return end
    if (Run.stage or 0) >= 4 then
        takeBack(Run)
        return endRun(('%s 님이 도주를 포기했어요. 이번에 챙긴 장물은 사라져요. (이미 받은 돈은 그대로예요)'):format(nameOf(src)), false, true)
    end
    endRun(('%s 님이 작전을 포기했어요. 작전 실패. 이번에 챙긴 장물은 사라져요.'):format(nameOf(src)), false, true)
end)

-- 공용 목숨 (bnd_death 가 쓰러진 걸 알려줘요)
local function reviveHere(s, msg)
    if GetResourceState('bnd_death') ~= 'started' then return end
    pcall(function() exports['bnd_death']:Revive(s, { msg = msg }) end)
end
AddEventHandler('bnd_death:server:downed', function(s)
    local run = Run
    s = tonumber(s)
    if not run or not s or not run.crew[s] or (run.stage or 0) >= 4 then return end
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

local function member(src) return Run and Run.crew[src] end
local function insideRun(src) return Run and Run.inside[src] end

--------------------------------------------------------------------------------
-- 들어가기 · 층 옮기기 · 나오기
--------------------------------------------------------------------------------
local function teleport(src, p)
    SetEntityCoords(GetPlayerPed(src), p.x + 0.0, p.y + 0.0, p.z + 0.0, false, false, false, false)
    if p.w then SetEntityHeading(GetPlayerPed(src), p.w + 0.0) end
end

local function zoneGuards(zone)
    local list = {}
    for i, g in ipairs(Points.guards) do if (g.zone or 'office') == zone then list[#list + 1] = { i = i, x = g.x, y = g.y, z = g.z, w = g.w or 0.0 } end end
    return list
end

local function enterZone(src, zone)
    Run.inside[src] = zone
    if not Run.spawned[zone] then
        local list = zoneGuards(zone)
        if #list > 0 then
            Run.spawned[zone] = true
            TriggerClientEvent('bnd_raid:client:spawnGuards', src, list, Run.bucket, zone)
        else
            print(('[bnd_raid] %s 구역에 경비 자리가 없어요. 관리자 /raidpoint guard 로 정해 주세요.'):format(zone == 'garage' and '지하' or '사무실'))
        end
    end
    pushState(Run)
end

RegisterNetEvent('bnd_raid:server:enter', function()
    local src = source
    if not member(src) or insideRun(src) or (Run.stage or 0) > 2 then return end
    if not near(src, Points.street, 6.0) then return notify(src, '건물 앞에서 잠입하세요.', 'error') end
    if GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return notify(src, '차에서 내려서 들어가요.', 'error') end
    if not Run.endsAt then Run.endsAt = os.time() + Config.TimeLimit end
    Run.entered = Run.entered or {}
    Run.entered[src] = true   -- 실제로 들어온 사람 (추격전에서 '남은 사람' 으로 세요)
    Run.stage = 2
    SetPlayerRoutingBucket(src, Run.bucket)
    teleport(src, Points.garage)   -- 잠입하면 지하에서 시작
    enterZone(src, 'garage')
    notify(src, ('잠입 성공! 지하로 들어왔어요. 엘리베이터로 사무실에 올라가 노트북을 해킹해 기밀 USB 를 챙기세요. 나갈 땐 이 자리로 돌아와요. (%d분)'):format(math.floor(Config.TimeLimit / 60)), 'primary', 9000)
end)

RegisterNetEvent('bnd_raid:server:move', function(to)
    local src = source
    local zone = insideRun(src)
    if not zone then return end
    if to == 'garage' and zone == 'office' and near(src, Points.down, 3.0) then
        teleport(src, Points.below or Points.up or Points.garage) enterZone(src, 'garage')   -- 지하 엘리베이터에 도착
    elseif to == 'office' and zone == 'garage' and near(src, Points.up, 3.0) then
        if Points.inside and Points.inside.z < 20.0 then
            print('[bnd_raid] 사무실 도착 자리(inside)가 지하에 저장돼 있어요. 관리자: /raidgo office 로 사무실에 가서 엘리베이터 자리에서 /raidpoint inside (또는 /raidpoint reset inside)')
        end
        teleport(src, Points.inside) enterZone(src, 'office')
    end
end)

RegisterNetEvent('bnd_raid:server:exit', function()
    local src = source
    if insideRun(src) ~= 'garage' or not near(src, Points.garage, 3.0) then return end   -- 들어온 지하 자리로 나가요
    Run.inside[src] = nil
    SetPlayerRoutingBucket(src, 0)
    teleport(src, Points.street)
    if Run.stage == 2 and count(src, Config.Usb.item) > 0 then
        -- USB 를 들고 나오면 3단계: 에이전트에게 전달
        Run.stage = 3
        Run.deliverEnds = os.time() + Config.DeliverSeconds
        crewSay(Run, ('%s 님이 기밀 USB 를 들고 빠져나왔어요! [%s] 의 에이전트에게 전달하세요. (%d분 안)'):format(nameOf(src), Run.agent.name, math.floor(Config.DeliverSeconds / 60)), 'success', 10000)
    else
        notify(src, Run.stage >= 3 and '건물 밖으로 나왔어요. 에이전트에게 가세요.' or '건물 밖으로 나왔어요. 기밀 USB 가 아직 없어요.', 'primary')
    end
    pushState(Run)
end)

--------------------------------------------------------------------------------
-- 털기: 시작 → (시간) → 끝. 찾은 사람이 바로 가져요
--------------------------------------------------------------------------------
local function give(src, item, n)
    n = math.floor(n)
    if n <= 0 then return 0 end
    local ok = exports['qb-inventory']:AddItem(src, item, n, false, nil, 'bnd_raid:loot')
    if not ok then return 0 end
    local info = (QBCore.Shared.Items or {})[item]
    if info then TriggerClientEvent('qb-inventory:client:ItemBox', src, info, 'add', n) end
    Run.got[src] = Run.got[src] or {}
    Run.got[src][item] = (Run.got[src][item] or 0) + n
    return n
end

RegisterNetEvent('bnd_raid:server:begin', function(kind, idx)
    local src = source
    local zone = insideRun(src)
    if not zone then return end
    if kind == 'loot' then
        idx = tonumber(idx)
        local p = idx and Points.loot[idx]
        if not p or idx == laptopIndex() or Run.taken[idx] or (p.zone or 'office') ~= zone or not near(src, p, 2.5) then return end
    elseif kind == 'vault' then
        if zone ~= 'garage' or Run.vaultTaken or not near(src, Points.vault, 3.0) then return end
        if not Run.vaultOpen and Config.VaultItem ~= '' then
            local has = exports['qb-inventory']:HasItem(src, Config.VaultItem, 1)
            if not has then return notify(src, ('금고를 열려면 %s 이(가) 필요해요.'):format(itemLabel(Config.VaultItem)), 'error') end
        end
    else return end
    Run.begin[src] = { kind = kind, idx = idx, at = os.time() }
    TriggerClientEvent('bnd_raid:client:doProgress', src, kind, idx, kind == 'vault' and not Run.vaultOpen and Config.VaultSeconds or Config.LootSeconds)
end)

RegisterNetEvent('bnd_raid:server:finish', function(kind, idx)
    local src = source
    local zone = insideRun(src)
    local b = Run and Run.begin[src]
    if not zone or not b or b.kind ~= kind then return end
    Run.begin[src] = nil
    local need = kind == 'hack' and Config.Hack.Seconds or ((kind == 'vault' and not Run.vaultOpen) and Config.VaultSeconds or Config.LootSeconds)
    if os.time() - b.at < need - 1 then return end
    if kind == 'hack' then return finishHack(src) end
    if kind == 'loot' then
        idx = tonumber(idx)
        local p = Points.loot[idx]
        if idx ~= b.idx or not p or idx == laptopIndex() or Run.taken[idx] or not near(src, p, 3.0) then return end
        Run.taken[idx] = true
        local roll = Config.LootTable[math.random(#Config.LootTable)]
        local n = give(src, roll.item, math.random(roll.min, roll.max))
        notify(src, n > 0 and ('챙겼어요: %s %d개 (언더그라운드 [장물 팔기] 에서 팔 수 있어요)'):format(itemLabel(roll.item), n) or '가방이 가득 차서 못 챙겼어요.', n > 0 and 'success' or 'error')
    elseif kind == 'vault' then
        if Run.vaultTaken or not near(src, Points.vault, 3.5) then return end
        if not Run.vaultOpen then
            if Config.VaultItem ~= '' and Config.ConsumeVaultItem then exports['qb-inventory']:RemoveItem(src, Config.VaultItem, 1, false, 'bnd_raid:vault') end
            Run.vaultOpen = true
            crewSay(Run, '지하 금고 문이 열렸어요!', 'success')
            pushState(Run)
            return
        end
        Run.vaultTaken = true
        local got = {}
        for _, t in ipairs(Config.VaultTable) do
            local n = give(src, t.item, math.random(t.min, t.max))
            if n > 0 then got[#got + 1] = ('%s %d개'):format(itemLabel(t.item), n) end
        end
        notify(src, '금고를 털었어요: ' .. table.concat(got, ', '), 'success')
    end
    pushState(Run)
end)

--------------------------------------------------------------------------------
-- 기밀 노트북 해킹 → 기밀 USB
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_raid:server:hackStart', function()
    local src = source
    local zone = insideRun(src)
    local li = laptopIndex()
    if not zone or not li or Run.hacked then return end
    local p = Points.loot[li]
    if (p.zone or 'office') ~= zone or not near(src, p, 2.5) then return end
    local now = os.time()
    if Run.hacking and Run.hacking.src ~= src and now - Run.hacking.at <= Config.Hack.Seconds + 5 then return notify(src, '다른 크루원이 해킹하고 있어요.', 'error') end
    Run.hacking = { src = src, at = now }
    Run.begin[src] = { kind = 'hack', idx = li, at = now }
    TriggerClientEvent('bnd_raid:client:doProgress', src, 'hack', li, Config.Hack.Seconds)
end)

finishHack = function(src)
    local li = laptopIndex()
    if Run.hacked or not li or not near(src, Points.loot[li], 3.0) then return end
    Run.hacking = nil
    Run.hacked = true
    Run.taken[li] = true
    if give(src, Config.Usb.item, 1) > 0 then
        Run.usbBy = src
        crewSay(Run, ('%s 님이 노트북을 해킹해서 %s 를 챙겼어요! 건물을 빠져나가세요.'):format(nameOf(src), Config.Usb.label), 'success', 9000)
    else
        Run.hacked = false
        Run.taken[li] = nil
        notify(src, '가방이 가득 차서 USB 를 못 챙겼어요. 비우고 다시 해킹하세요.', 'error')
    end
    pushState(Run)
end

--------------------------------------------------------------------------------
-- 에이전트에게 USB 전달 → 미션 완료 화면 → 경찰 추격전
--------------------------------------------------------------------------------
local GRADES = { '플래티넘', '골드', '실버', '브론즈' }
local function ranks(run)
    local list = {}
    for _, s in ipairs(crewList(run)) do
        local n = 0
        for _, c in pairs(run.got[s] or {}) do n = n + c end
        if s == run.usbBy then n = n + 100 end
        list[#list + 1] = { s = s, n = n }
    end
    table.sort(list, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.s < b.s end)
    local out = {}
    for i, x in ipairs(list) do out[i] = { name = nameOf(x.s), grade = GRADES[math.min(i, #GRADES)] } end
    return out
end
local function celebrate(s, data)
    data.seconds = 11
    TriggerClientEvent('bnd_raid:client:celebrate', s, data)
end

-- 습격 클리어 보상: 크루 인원수로 똑같이 (추격전 결과와 상관없어요)
local function payReward(run)
    local R, list = Config.Reward, crewList(run)
    local cash = math.floor(R.Cash / math.max(1, #list))
    for _, s in ipairs(list) do
        local paid = false
        if R.CashType == 'dirty' and GetResourceState('bnd_dirtymoney') == 'started' then
            local ok, r = pcall(function() return exports['bnd_dirtymoney']:AddDirtyMoney(s, cash, 'bnd_raid:reward') end)
            paid = ok and r
        end
        local MP = QBCore.Functions.GetPlayer(s)
        if not paid and MP then MP.Functions.AddMoney('cash', cash, 'bnd_raid:reward') end
        notify(s, ('습격 성공! 돈 %s 을(를) 받았어요.'):format(won(cash)), 'success', 12000)
    end
    return cash
end

RegisterNetEvent('bnd_raid:server:deliver', function()
    local src = source
    local run = Run
    if not run or not run.crew[src] or run.stage ~= 3 or run.inside[src] then return end
    if not near(src, run.agent, 5.0) then return end
    if count(src, Config.Usb.item) <= 0 then return notify(src, ('%s 를 가진 크루원이 넘겨야 해요.'):format(Config.Usb.label), 'error') end
    take(src, Config.Usb.item, 1)
    if run.got[src] then run.got[src][Config.Usb.item] = nil end
    run.stage = 4
    -- 아직 건물 안에 있던 크루도 밖으로 (같이 도망쳐요)
    for s2 in pairs(run.inside) do
        if GetPlayerName(s2) then SetPlayerRoutingBucket(s2, 0) teleport(s2, Points.street) end
    end
    run.inside = {}
    local now = os.time()
    run.pursuitEnds = now + Config.PursuitSeconds
    local cash = payReward(run)
    for _, s in ipairs(crewList(run)) do
        addRep(s, -Config.RepLoss)
        celebrate(s, { title = '습격 성공', top = '습격', big = '성공', ranks = ranks(run), cash = cash, cashTop = '받은 돈' })
        track(s, '에이전시 본부 침입 · 기밀 유출', '에이전시 본부에서 기밀을 빼돌린 일당이 도주 중이에요', Config.PursuitSeconds)
    end
    crewSay(run, ('에이전트에게 기밀 USB 를 넘겼어요! 경찰이 쫓아와요. %d분 동안 잡히면 장물을 빼앗겨요!'):format(math.floor(Config.PursuitSeconds / 60)), 'error', 12000)
    pushState(run)
end)

local function freeNow(s)
    local MP = GetPlayerName(s) and QBCore.Functions.GetPlayer(s)
    if not MP then return false end
    local m = MP.PlayerData.metadata or {}
    return not (m.isdead or m.inlaststand or m.ishandcuffed or (tonumber(m.bnd_jail) or 0) > 0)
end

-- 추격전 끝: 돈은 습격을 클리어했을 때 이미 줬어요. 안 잡힌 사람은 장물을 지킨 거예요
finishPursuit = function(run)
    local winners = 0
    for _, s in ipairs(crewList(run)) do
        if freeNow(s) and not run.caught[s] then
            winners = winners + 1
            notify(s, '경찰을 따돌렸어요! 챙긴 장물을 지켰어요. 언더그라운드 [장물 팔기] 에서 팔 수 있어요.', 'success', 12000)
            celebrate(s, { title = '도주 성공', top = '도주', big = '성공', ranks = ranks(run) })
        end
    end
    if winners == 0 then return endRun('크루 모두 경찰에게 잡혔어요. 장물을 지키지 못했어요.', false) end
    endRun(nil, true)
end

--------------------------------------------------------------------------------
-- 경찰: 잡힌 습격범의 장물 압수 → 근처 출근 경찰 포상금
--------------------------------------------------------------------------------
local function payPolice(nearSrc, value)
    if value <= 0 then return end
    local cops, nearList = {}, {}
    local c = GetEntityCoords(GetPlayerPed(nearSrc))
    for o, P in pairs(QBCore.Functions.GetQBPlayers()) do
        if isPoliceP(P) and P.PlayerData.job.onduty ~= false then
            cops[#cops + 1] = P
            if #(GetEntityCoords(GetPlayerPed(o)) - c) <= (Config.SeizeShareRadius or 80.0) then nearList[#nearList + 1] = P end
        end
    end
    local list = (#nearList > 0) and nearList or cops
    if #list == 0 then return end
    local each = math.floor(value / #list)
    for _, P in ipairs(list) do
        P.Functions.AddMoney('bank', each, 'bnd_raid:seize')
        notify(P.PlayerData.source, ('에이전시 습격범 검거! 장물 압수 포상금 %s 을(를) 계좌로 받았어요.%s'):format(won(each), #list > 1 and (' (' .. #list .. '명이 나눔)') or ''), 'success', 9000)
    end
end

autoSeize = function(s)
    local value, got = 0, {}
    for item, price in pairs(Config.Sell) do
        local n = take(s, item, count(s, item))
        if n > 0 then value = value + n * price got[#got + 1] = ('%s %d'):format(itemLabel(item), n) end
    end
    if value > 0 then
        notify(s, '경찰에게 잡혀서 장물을 압수당했어요: ' .. table.concat(got, ', '), 'error', 9000)
        payPolice(s, value)
    end
end

--------------------------------------------------------------------------------
-- 시간 · 크루 확인
--------------------------------------------------------------------------------
local function tick()
    local run = Run
    if not run then return end
    for s in pairs(run.crew) do if not GetPlayerName(s) then run.crew[s] = nil run.inside[s] = nil end end
    if not next(run.crew) then return endRun(nil, false) end
    local now = os.time()
    if run.stage == 4 then
        if now >= run.pursuitEnds then return finishPursuit(run) end
        -- 한 번 잡히거나 쓰러지면 그 사람은 '잡힘' (풀려나도 그대로) · 잡히는 순간 장물 압수
        local free = 0
        local anyEntered = run.entered and next(run.entered) ~= nil
        for s in pairs(run.crew) do
            if not run.caught[s] and not freeNow(s) then
                run.caught[s] = true
                crewSay(run, ('%s 님이 경찰에게 잡혔어요!'):format(nameOf(s)), 'error', 8000)
                autoSeize(s)
                -- 잡힌 사람은 여기서 작전 끝 (마약 밀수와 같아요): 경찰 추적 · 작전 화면 끄기
                stopTrack(s)
                TriggerClientEvent('bnd_raid:client:ended', s, false)
                notify(s, '경찰에게 잡혀서 작전에서 빠졌어요. 가진 장물은 압수됐어요. (이미 받은 돈은 그대로예요)', 'error', 10000)
            end
            -- 남은 사람: 안 잡혔고, 실제로 건물에 들어왔던 크루 (파티만 같이 하고 안 온 사람은 빼요)
            if not run.caught[s] and (not anyEntered or run.entered[s]) then free = free + 1 end
        end
        if free == 0 then return endRun('크루 모두 경찰에게 잡혔어요. 장물을 지키지 못했어요.', false) end
    elseif run.stage == 3 then
        if run.deliverEnds and now > run.deliverEnds then return endRun('에이전트가 기다리다 떠났어요. 작전 실패.', false) end
    elseif run.stage == 2 then
        if run.endsAt and now > run.endsAt and next(run.inside) then
            return endRun('시간이 다 됐어요. 경비 지원이 도착해서 건물 밖으로 도망쳤어요. 작전 실패.', false)
        end
        local anyIn, allDown = false, true
        for s in pairs(run.inside) do
            anyIn = true
            local P = QBCore.Functions.GetPlayer(s)
            local m = P and P.PlayerData.metadata or {}
            if not (m.isdead or m.inlaststand) then allDown = false end
        end
        if anyIn and allDown and GetResourceState('bnd_death') ~= 'started' then return endRun('크루가 모두 쓰러졌어요. 작전 실패.', false) end
        -- 아무도 안에 없는데 USB 도 없으면 (다 나와 버림) → 다시 들어가면 돼요. 시간은 그대로 흘러요
        if run.endsAt and now > run.endsAt then return endRun('시간이 다 됐어요. 작전 실패.', false) end
    elseif run.stage == 1 then
        if now - run.startedAt > 3600 then return endRun('작전 시간이 지나 계약이 취소됐어요.', false) end
    end
    if Run == run and run.hacking and now - run.hacking.at > run.hacking.limit then run.hacking = nil end
end
AddEventHandler('bnd_raid:tick', tick)   -- 시험용
CreateThread(function() while true do Wait(3000) tick() end end)

RegisterNetEvent('bnd_raid:server:guardNets', function(nets, zone)
    local src = source
    if not member(src) or type(nets) ~= 'table' then return end
    for _, n in ipairs(nets) do if tonumber(n) then Run.guardNets[#Run.guardNets + 1] = tonumber(n) end end
    if #nets == 0 and (zone == 'office' or zone == 'garage') then
        Run.spawned[zone] = nil
        print(('[bnd_raid] 경비를 만들지 못했어요 (%s). 다음에 들어오면 다시 해요.'):format(zone))
    end
end)

-- 경찰이 경찰청 앱에서 추격을 포기하면: 추격전을 바로 끝내요 (장물을 지킨 채로)
AddEventHandler('bnd_police:server:pursuitGivenUp', function(srcs, cop)
    local run = Run
    if not run or run.stage ~= 4 or type(srcs) ~= 'table' then return end
    local hit = false
    for _, s in ipairs(srcs) do if run.crew[tonumber(s)] then hit = true end end
    if not hit then return end
    crewSay(run, ('경찰(%s)이 추격을 포기했어요! 도주 성공!'):format(tostring(cop or '경찰')), 'success', 9000)
    finishPursuit(run)
end)

AddEventHandler('playerDropped', function()
    local src = source
    if Run and Run.crew[src] then Run.crew[src] = nil Run.inside[src] = nil end
end)

--------------------------------------------------------------------------------
-- 관리자: 자리 정하기  /raidpoint 종류
--------------------------------------------------------------------------------
local SINGLE = { street = true, inside = true, down = true, garage = true, up = true, below = true, vault = true }
QBCore.Commands.Add('raidpoint', '습격 자리 저장 (관리자): street · garage(지하 시작·나가기) · up(지하 엘리베이터) · inside(사무실 엘리베이터 도착) · down(사무실 다른 엘리베이터) · below(지하 도착) · vault · loot [quest] · guard · agent [이름] · clear · undo', {
    { name = '종류', help = 'street · garage · up · inside · down · below · vault · loot · guard · agent · clear · undo' },
    { name = '옵션', help = 'loot quest (노트북 자리) · agent 뒤에 장소 이름 · clear/undo 뒤에 loot · guard · agent' },
}, false, function(src, args)
    local kind, opt = tostring(args[1] or ''), tostring(args[2] or '')
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local here = { x = math.floor(c.x * 100) / 100, y = math.floor(c.y * 100) / 100, z = math.floor(c.z * 100) / 100, w = math.floor(h) }
    local function zoneHere()
        local di = #(c - v3(Points.inside))
        local dg = #(c - v3(Points.garage))
        return dg < di and 'garage' or 'office'
    end
    local LIST = { loot = 'loot', guard = 'guards', agent = 'agents' }
    local NAME = { loot = '털', guard = '경비', agent = '에이전트' }
    if SINGLE[kind] then
        Points[kind] = here
        savePoints()
        return notify(src, ('%s 자리를 저장했어요.'):format(kind), 'success')
    elseif kind == 'loot' then
        here.zone = zoneHere()
        if opt == 'quest' then here.quest = true end
        Points.loot[#Points.loot + 1] = here
        savePoints()
        return notify(src, ('털 자리 #%d 저장 (%s%s)'):format(#Points.loot, here.zone == 'garage' and '지하' or '사무실', here.quest and ' · 노트북' or ''), 'success')
    elseif kind == 'guard' then
        here.zone = zoneHere()
        Points.guards[#Points.guards + 1] = here
        savePoints()
        return notify(src, ('경비 자리 #%d 저장 (%s)'):format(#Points.guards, here.zone == 'garage' and '지하' or '사무실'), 'success')
    elseif kind == 'agent' then
        if Points.agents == Config.Agents then
            local copy = {}
            for i, a in ipairs(Config.Agents) do copy[i] = a end
            Points.agents = copy
        end
        local nm = table.concat(args, ' ', 2)
        here.name = nm ~= '' and nm or ('에이전트 자리 ' .. (#Points.agents + 1))
        Points.agents[#Points.agents + 1] = here
        savePoints()
        return notify(src, ('에이전트 자리 #%d [%s] 저장 (지금 %d곳)'):format(#Points.agents, here.name, #Points.agents), 'success')
    elseif (kind == 'clear' or kind == 'undo') and LIST[opt] then
        local key = LIST[opt]
        if kind == 'clear' then
            Points[key] = {}
        else
            local t = Points[key]
            if t == Config.Agents then t = {} for i, a in ipairs(Config.Agents) do t[i] = a end Points[key] = t end
            if #t > 0 then table.remove(t) end
        end
        savePoints()
        if key == 'agents' and #Points.agents == 0 then Points.agents = Config.Agents end
        return notify(src, ('%s 자리를 %s. (남은 %d개%s)'):format(NAME[opt], kind == 'clear' and '모두 지웠어요' or '하나 지웠어요', #Points[key], key == 'agents' and Points.agents == Config.Agents and ' · 기본 자리 사용' or ''), 'success')
    end
    -- 한 자리를 처음 값으로 되돌리기: /raidpoint reset inside (사무실 도착 자리를 지하에 잘못 찍었을 때 등)
    if kind == 'reset' and SINGLE[opt] then
        Points[opt] = Config.DefaultPoints[opt]
        savePoints()
        return notify(src, ('%s 자리를 처음 값으로 되돌렸어요.'):format(opt), 'success')
    end
    if kind == 'list' then
        local function zs(p) return p and (p.z < 20.0 and '지하' or '사무실 층') or '없음' end
        notify(src, ('garage %s · up %s · inside %s · down %s · below %s'):format(zs(Points.garage), zs(Points.up), zs(Points.inside), zs(Points.down), Points.below and zs(Points.below) or 'up 과 같음'), 'primary', 12000)
        return notify(src, ('털 자리 %d개 (노트북 %s) · 경비 %d명 · 에이전트 %d곳 · 금고 %s'):format(#Points.loot, laptopIndex() and ('#' .. laptopIndex()) or '없음', #Points.guards, #Points.agents, Points.vault and '있음' or '없음'), 'primary', 9000)
    end
    notify(src, '예: /raidpoint street · /raidpoint loot quest · /raidpoint guard · /raidpoint agent 레기온 광장 · /raidpoint undo agent', 'primary', 9000)
end, 'admin')

-- 잠입 위치 바꾸기: 건물 앞 원하는 자리에 서서 /raidentry (= /raidpoint street)
QBCore.Commands.Add('raidentry', '에이전시 털기 잠입 위치를 지금 서 있는 곳으로 (관리자)', {}, false, function(src)
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    Points.street = { x = math.floor(c.x * 100) / 100, y = math.floor(c.y * 100) / 100, z = math.floor(c.z * 100) / 100, w = math.floor(h) }
    savePoints()
    notify(src, '잠입 위치를 여기로 바꿨어요. (다음 작전부터 · 초록 원이 여기 생겨요)', 'success')
end, 'admin')

QBCore.Commands.Add('raidshow', '습격 자리 표시 켜고 끄기 (관리자)', {}, false, function(src)
    TriggerClientEvent('bnd_raid:client:toggleShow', src, Points)
end, 'admin')
QBCore.Commands.Add('raidgo', '습격 자리로 이동 (관리자): inside · garage · street · agent', { { name = '자리', help = 'inside · garage · street · agent' } }, false, function(src, args)
    local k = tostring(args[1] or 'inside')
    local p = k == 'agent' and Points.agents[1] or (k == 'office' and Config.DefaultPoints.inside) or Points[k]   -- office = 원래 고층 사무실 (처음 값)
    if not p then return notify(src, '예: /raidgo inside · /raidgo garage · /raidgo agent', 'primary') end
    teleport(src, p)
end, 'admin')
