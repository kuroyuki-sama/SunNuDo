local QBCore = exports['qb-core']:GetCoreObject()
local RES = GetCurrentResourceName()

local function notify(src, msg, kind, ms) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', ms or 6000) end
local function itemLabel(item) return ((QBCore.Shared.Items or {})[item] or {}).label or item end

--------------------------------------------------------------------------------
-- 자리: points.json (관리자가 저장한 것) → 없으면 config 의 Street · Inside
--------------------------------------------------------------------------------
local Saved = {}
do
    local raw = LoadResourceFile(RES, 'points.json')
    local ok, t = pcall(function() return raw and json.decode(raw) end)
    if ok and type(t) == 'table' then Saved = t end
end
local function plain(v) return { x = v.x + 0.0, y = v.y + 0.0, z = v.z + 0.0, w = (v.w or 0.0) + 0.0 } end
local function pts(id)
    local s, c = Saved[id] or {}, Config.Sites[id]
    return { street = s.street or plain(c.Street), inside = s.inside or plain(c.Inside), loot = s.loot or {}, guards = s.guards or {} }
end
local function allPoints()
    local out = {}
    for id in pairs(Config.Sites) do out[id] = pts(id) end
    return out
end
local function savePoints()
    SaveResourceFile(RES, 'points.json', json.encode(Saved, { indent = true }), -1)
    TriggerClientEvent('bnd_sweep:client:points', -1, allPoints())
end
RegisterNetEvent('bnd_sweep:server:sync', function() TriggerClientEvent('bnd_sweep:client:points', source, allPoints()) end)

local function dist(src, p) return #(GetEntityCoords(GetPlayerPed(src)) - vector3(p.x, p.y, p.z)) end
local function teleport(src, p)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end
    SetEntityCoords(ped, p.x, p.y, p.z, false, false, false, false)
    SetEntityHeading(ped, p.w or 0.0)
end

--------------------------------------------------------------------------------
-- 작전 상태 (장소마다 한 크루) · stage 1 들어가기 전 · 2 건물 안
--------------------------------------------------------------------------------
local Runs, NextId, Ready = {}, 0, {}   -- Ready[장소][citizenid] = 다시 할 수 있는 시각

local function runOf(src) for _, r in pairs(Runs) do if r.crew[src] then return r end end end
local function crewList(run)
    local l = {}
    for s in pairs(run.crew) do l[#l + 1] = s end
    table.sort(l)
    return l
end
local function crewSay(run, msg, kind, ms) for s in pairs(run.crew) do notify(s, msg, kind, ms) end end
local function nameOf(s)
    local P = QBCore.Functions.GetPlayer(s)
    local c = P and P.PlayerData.charinfo
    if c and (c.lastname or c.firstname) then return (c.lastname or '') .. (c.firstname or '') end
    return GetPlayerName(s) or '크루'
end
local function countKeys(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

local function push(run)
    local p, taken, inside = pts(run.site), {}, {}
    for i in pairs(run.taken) do taken[tostring(i)] = true end
    for s in pairs(run.inside) do inside[tostring(s)] = true end
    local st = {
        site = run.site, stage = run.stage, taken = taken, inside = inside, cleared = run.cleared,
        left = run.endsAt and math.max(0, run.endsAt - os.time()) or nil,
        guards = run.alive or #p.guards, guardTotal = #p.guards, lootTaken = countKeys(run.taken), lootTotal = #p.loot,
        lives = run.lives, crew = countKeys(run.crew),
    }
    for s in pairs(run.crew) do TriggerClientEvent('bnd_sweep:client:state', s, st) end
end

local function deleteGuards(run)
    for _, net in ipairs(run.nets) do
        local e = NetworkGetEntityFromNetworkId(net)
        if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
    end
    run.nets, run.seen, run.spawner, run.alive = {}, {}, nil, nil
end

-- 갓 끝난 크루를 건물 밖으로 내보내요
local function putOut(run, s)
    run.inside[s] = nil
    if not GetPlayerName(s) then return end
    SetPlayerRoutingBucket(s, 0)
    teleport(s, pts(run.site).street)
end

local function endRun(run, reason, ok)
    if Runs[run.site] ~= run then return end
    Runs[run.site] = nil
    for _, s in ipairs(crewList(run)) do if run.inside[s] then putOut(run, s) end end
    deleteGuards(run)
    if not ok then
        -- 실패하면 이번에 챙긴 재료는 사라져요 (가방에 남은 만큼)
        for s, items in pairs(run.got) do
            if GetPlayerName(s) then
                for item, n in pairs(items) do
                    local have = tonumber(exports['qb-inventory']:GetItemCount(s, item)) or 0
                    n = math.min(n, have)
                    if n > 0 then exports['qb-inventory']:RemoveItem(s, item, n, false, 'bnd_sweep:fail') end
                end
            end
        end
    end
    -- 건물에 들어간 적이 있을 때만 대기 시간 (들어가기 전에 그만두면 바로 다시)
    if run.stage == 2 then
        Ready[run.site] = Ready[run.site] or {}
        for _, cid in pairs(run.cids) do Ready[run.site][cid] = os.time() + Config.PlayerCooldown end
    end
    for s in pairs(run.crew) do TriggerClientEvent('bnd_sweep:client:ended', s, ok == true) end
    if reason then crewSay(run, reason, ok and 'success' or 'error', 9000) end
    print(('[bnd_sweep] %s #%d 끝 (%s)'):format(run.site, run.id, ok and '성공' or tostring(reason)))
end

--------------------------------------------------------------------------------
-- 시작 (언더그라운드 강실장 · bnd_hideout 작전 id = sweep_장소)
--------------------------------------------------------------------------------
local function owns(src, S)
    local P = QBCore.Functions.GetPlayer(src)
    local g = P and P.PlayerData.gang and P.PlayerData.gang.name
    if not g or g == 'none' then return false end
    if S.Gangs and S.Gangs[g] then return true end
    if GetResourceState('bnd_illegal') ~= 'started' then return false end
    local ok, owner = pcall(function() return exports['bnd_illegal']:OwnerOf(S.Business) end)
    return ok and owner == g
end

local function partyOf(src)
    if GetResourceState('bnd_party') == 'started' then
        local ok, list = pcall(function() return exports.bnd_party:GetPartyMembers(src) end)
        if ok and type(list) == 'table' and #list > 0 then return list end
    end
    return { src }
end

-- 조건 목록 (강실장 창에 보여 주고, 시작할 때도 똑같이 확인해요)
local function conditions(src, id)
    local S, p, now = Config.Sites[id], pts(id), os.time()
    local members, wait, busy = partyOf(src), 0, false
    for _, m in ipairs(members) do
        m = tonumber(m)
        local MP = m and QBCore.Functions.GetPlayer(m)
        if MP then
            wait = math.max(wait, ((Ready[id] or {})[MP.PlayerData.citizenid] or 0) - now)
            busy = busy or runOf(m) ~= nil
        end
    end
    return {
        { label = ('%s를 가진 갱단'):format(S.BusinessName), ok = owns(src, S), text = owns(src, S) and '우리 갱단' or '아님' },
        { label = '다른 크루가 작전 중이 아님', ok = Runs[id] == nil, text = Runs[id] and '진행 중' or nil },
        { label = '크루가 다른 소탕 작전 중이 아님', ok = not busy, text = busy and '작전 중' or nil },
        { label = ('크루(파티) %d명 이하'):format(Config.MaxCrew), ok = #members <= Config.MaxCrew, text = ('지금 %d명'):format(#members) },
        { label = '크루 개인 대기 시간', ok = wait <= 0, text = wait > 0 and (math.ceil(wait / 60) .. '분 뒤') or nil },
        { label = '재료 상자 자리', ok = #p.loot > 0, text = #p.loot == 0 and '준비 중 (관리자 /sweeppoint loot)' or nil },
    }, members
end

local function start(src, id, skipCheck)
    local S = Config.Sites[id]
    if not S then return false, '없는 작전이에요.' end
    if not QBCore.Functions.GetPlayer(src) then return false, '플레이어 정보를 찾을 수 없어요.' end
    local rows, members = conditions(src, id)
    for i, r in ipairs(rows) do
        -- 관리자 테스트: 사업체(1) · 대기 시간(5) 조건은 건너뛰어요
        if not r.ok and not (skipCheck and (i == 1 or i == 5)) then return false, ('조건이 맞지 않아요: %s%s'):format(r.label, r.text and (' (' .. r.text .. ')') or '') end
    end
    local crew, cids = {}, {}
    for _, m in ipairs(members) do
        m = tonumber(m)
        local MP = m and QBCore.Functions.GetPlayer(m)
        if MP then crew[m] = true cids[m] = MP.PlayerData.citizenid end
    end
    NextId = NextId + 1
    local run = { id = NextId, site = id, bucket = Config.BucketBase + NextId % 400, crew = crew, cids = cids, stage = 1, startedAt = os.time(),
        inside = {}, taken = {}, begin = {}, got = {}, nets = {}, seen = {}, spawnAt = 0, cleared = false, lives = Config.Lives.Count }
    Runs[id] = run
    SetRoutingBucketPopulationEnabled(run.bucket, false)
    SetRoutingBucketEntityLockdownMode(run.bucket, 'inactive')
    local st = pts(id).street
    for m in pairs(crew) do TriggerClientEvent('bnd_sweep:client:brief', m, id, st) end
    crewSay(run, ('[%s] 작전 시작! 지도에 찍힌 건물 앞 초록 원으로 가세요. (크루 %d명)'):format(S.label, countKeys(crew)), 'success', 9000)
    push(run)
    print(('[bnd_sweep] %s #%d 시작 · 크루 %d명 · %s'):format(id, run.id, countKeys(crew), GetPlayerName(src) or src))
    return true
end

local function siteOfOp(op) return type(op) == 'string' and op:match('^sweep_(.+)$') or nil end
exports('AssignHeistContract', function(src, op) return start(src, siteOfOp(op)) end)
-- 강실장 목록에 보일지: 그 사업체를 가진 갱단 소속만 (bnd_hideout)
exports('CanSeeContract', function(src, op)
    local S = Config.Sites[siteOfOp(op) or '']
    return S ~= nil and owns(src, S)
end)
exports('ContractStatus', function(src, op)
    local id = siteOfOp(op)
    if not id or not Config.Sites[id] then return {} end
    return (conditions(src, id))
end)

--------------------------------------------------------------------------------
-- 들어가기 · 나가기
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_sweep:server:enter', function()
    local src = source
    local run = runOf(src)
    if not run or run.inside[src] then return end
    local p = pts(run.site)
    if dist(src, p.street) > 5.0 then return end
    if GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return notify(src, '차에서 내려서 들어가요.', 'error') end
    if run.stage == 1 then
        run.stage = 2
        run.endsAt = os.time() + Config.TimeLimit
        run.cleared = #p.guards == 0
    end
    run.inside[src] = true
    SetPlayerRoutingBucket(src, run.bucket)
    teleport(src, p.inside)
    notify(src, run.cleared and '재료 상자를 뒤지세요. 나갈 땐 들어온 자리로 가면 돼요.' or '경비를 모두 소탕하면 재료 상자를 뒤질 수 있어요.', 'primary', 8000)
    push(run)
end)

RegisterNetEvent('bnd_sweep:server:exit', function()
    local src = source
    local run = runOf(src)
    if not run or not run.inside[src] or dist(src, pts(run.site).inside) > 3.5 then return end
    putOut(run, src)
    if next(run.inside) then return push(run) end
    if run.cleared and next(run.taken) then return endRun(run, '소탕 완료! 챙긴 재료로 제작대에서 만들 수 있어요.', true) end
    if not run.cleared then
        deleteGuards(run)   -- 아무도 없으면 경비를 치우고, 다시 들어오면 처음부터
        notify(src, '밖으로 나왔어요. 다시 들어가면 경비가 처음부터 다시 나와요.')
    end
    push(run)
end)

--------------------------------------------------------------------------------
-- 경비: 안에 있는 크루원 한 명의 게임이 만들고, 살아 있는 수는 서버가 세요
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_sweep:server:guardNets', function(nets)
    local src = source
    local run = runOf(src)
    if not run or type(nets) ~= 'table' then return end
    local late = run.spawner ~= src or not run.inside[src] or #run.nets > 0
    for i = 1, math.min(#nets, 60) do
        local n = tonumber(nets[i])
        local e = n and NetworkGetEntityFromNetworkId(n) or 0
        local mine = e ~= 0 and DoesEntityExist(e) and GetEntityType(e) == 1 and not IsPedAPlayer(e) and GetEntityRoutingBucket(e) == run.bucket
        if late then
            if mine then DeleteEntity(e) end   -- 만드는 사이에 나가 버렸어요
        elseif n then
            run.nets[#run.nets + 1] = n
        end
    end
    if not late then run.spawnedAt = os.time() end
end)

local function guardTick(run, now)
    local p = pts(run.site)
    if run.cleared or not next(run.inside) then return end
    if #p.guards == 0 then run.cleared = true return push(run) end
    if #run.nets == 0 then
        -- 아직 없음: 안에 있는 사람에게 만들어 달라고 해요 (30초 안에 답이 없으면 다시)
        if run.spawner and run.inside[run.spawner] and now - run.spawnAt < 30 then return end
        run.spawner, run.spawnAt = next(run.inside), now
        TriggerClientEvent('bnd_sweep:client:spawnGuards', run.spawner, run.site, p.guards)
        return
    end
    local alive = 0
    for _, net in ipairs(run.nets) do
        local e = NetworkGetEntityFromNetworkId(net)
        local hp = (e and e ~= 0 and DoesEntityExist(e)) and GetEntityHealth(e) or 0
        if hp > 100 then run.seen[net] = true alive = alive + 1
        elseif not run.seen[net] and now - (run.spawnedAt or now) < 15 then alive = alive + 1 end   -- 막 만들어서 체력이 아직 안 온 경비
    end
    if alive ~= run.alive then
        run.alive = alive
        if alive == 0 then
            run.cleared = true
            crewSay(run, '경비를 모두 소탕했어요! 이제 재료 상자를 뒤지세요.', 'success', 8000)
        end
        push(run)
    end
end

--------------------------------------------------------------------------------
-- 재료 상자
--------------------------------------------------------------------------------
local function roll(list)
    local sum = 0
    for _, l in ipairs(list) do sum = sum + l.weight end
    local r = math.random() * sum
    for _, l in ipairs(list) do r = r - l.weight if r <= 0 then return l, math.random(l.min, l.max) end end
    return list[#list], list[#list].min
end

local function lootOk(run, src, i)
    local b = run and i and pts(run.site).loot[i]
    return b and run.inside[src] and run.cleared and not run.taken[i] and dist(src, b) <= 3.0
end

RegisterNetEvent('bnd_sweep:server:begin', function(i)
    local src = source
    local run = runOf(src)
    i = tonumber(i)
    if not lootOk(run, src, i) then return end
    for s, b in pairs(run.begin) do
        if s ~= src and b.i == i and os.time() - b.at <= Config.LootSeconds + 3 then return notify(src, '다른 크루원이 뒤지고 있어요.', 'error') end
    end
    run.begin[src] = { i = i, at = os.time() }
    TriggerClientEvent('bnd_sweep:client:progress', src, Config.LootSeconds)
end)

RegisterNetEvent('bnd_sweep:server:cancel', function()
    local run = runOf(source)
    if run then run.begin[source] = nil end
end)

RegisterNetEvent('bnd_sweep:server:finish', function()
    local src = source
    local run = runOf(src)
    local b = run and run.begin[src]
    if not b then return end
    run.begin[src] = nil
    if os.time() - b.at < Config.LootSeconds - 1 or not lootOk(run, src, b.i) then return end
    local l, n = roll(Config.Sites[run.site].Loot)
    if not exports['qb-inventory']:AddItem(src, l.item, n, false, nil, 'bnd_sweep:loot') then
        return notify(src, '가방이 가득 찼어요. 비우고 다시 뒤지세요.', 'error')
    end
    run.taken[b.i] = true
    run.got[src] = run.got[src] or {}
    run.got[src][l.item] = (run.got[src][l.item] or 0) + n
    TriggerClientEvent('qb-inventory:client:ItemBox', src, (QBCore.Shared.Items or {})[l.item], 'add', n)
    notify(src, ('챙겼어요: %s %d개'):format(itemLabel(l.item), n), 'success')
    push(run)
end)

--------------------------------------------------------------------------------
-- 쓰러짐: 긴급 소생 팩 → 공용 목숨 → 실패 (에이전시 털기와 같아요)
--------------------------------------------------------------------------------
local function revive(s, msg)
    if GetResourceState('bnd_death') == 'started' then pcall(function() exports['bnd_death']:Revive(s, { msg = msg }) end) end
end
AddEventHandler('bnd_death:server:downed', function(s)
    s = tonumber(s)
    local run = s and runOf(s)
    if not run or not run.inside[s] then return end
    if not run.kitUsed and GetResourceState('bnd_pandora') == 'started' then
        local ok, used = pcall(function() return exports['bnd_pandora']:UseReviveKit(s) end)
        if ok and used then
            run.kitUsed = true
            crewSay(run, ('%s 님이 긴급 소생 팩으로 바로 일어나요! (이번 작전에서는 더 못 써요)'):format(nameOf(s)), 'success', 8000)
            SetTimeout(500, function() revive(s, '긴급 소생 팩으로 다시 일어났어요.') end)
            return
        end
    end
    if run.lives > 0 then
        run.lives = run.lives - 1
        local left = run.lives
        crewSay(run, ('%s 님이 쓰러졌어요! 공용 목숨을 1개 써요. (남은 목숨 %d개)'):format(nameOf(s), left), left > 0 and 'primary' or 'error', 8000)
        push(run)
        SetTimeout(Config.Lives.ReviveDelay * 1000, function()
            if Runs[run.site] == run then revive(s, ('공용 목숨으로 다시 일어났어요. (남은 목숨 %d개)'):format(left)) end
        end)
    else
        endRun(run, ('%s 님이 쓰러졌어요. 공용 목숨을 다 써서 작전 실패. 이번에 챙긴 재료는 사라져요.'):format(nameOf(s)), false)
        SetTimeout(3000, function() revive(s, '작전 실패. 건물 밖으로 나왔어요.') end)
    end
end)

RegisterNetEvent('bnd_sweep:server:quit', function()
    local run = runOf(source)
    if run then endRun(run, ('%s 님이 작전을 포기했어요. 이번에 챙긴 재료는 사라져요.'):format(nameOf(source)), false) end
end)

--------------------------------------------------------------------------------
-- 시간 · 접속 확인
--------------------------------------------------------------------------------
local function dropped(run, s)
    run.crew[s], run.inside[s], run.begin[s] = nil, nil, nil
    if not next(run.crew) then return endRun(run, nil, false) end
    if not next(run.inside) and not run.cleared then deleteGuards(run) end
    push(run)
end

local function tick()
    local now = os.time()
    for _, run in pairs(Runs) do
        for s in pairs(run.crew) do if not GetPlayerName(s) then dropped(run, s) end end
        if Runs[run.site] == run then
            if run.stage == 1 and now - run.startedAt > Config.StartLimit then endRun(run, '시간이 지나 작전이 취소됐어요.', false)
            elseif run.stage == 2 and now > run.endsAt then endRun(run, '시간이 다 됐어요. 작전 실패. 이번에 챙긴 재료는 사라져요.', false)
            else guardTick(run, now) end
        end
    end
end
AddEventHandler('bnd_sweep:tick', tick)   -- 시험용
CreateThread(function() while true do Wait(1000) tick() end end)

-- 작전이 아닌데 건물 안에 있는 사람 (안에서 접속을 끊었다가 들어온 사람) 은 밖으로 · 관리자는 자리를 맞추느라 있을 수 있어서 그대로
local function isAdmin(src) return QBCore.Functions.HasPermission(src, 'admin') or QBCore.Functions.HasPermission(src, 'god') end
local function rescue()
    for src in pairs(QBCore.Functions.GetQBPlayers()) do
        if not runOf(src) and GetPlayerRoutingBucket(src) == 0 then
            local ped = GetPlayerPed(src)
            local c = ped and ped ~= 0 and GetEntityCoords(ped)
            for id in pairs(Config.Sites) do
                local p = pts(id)
                if c and math.abs(c.z - p.inside.z) < 12.0 and #(c - vector3(p.inside.x, p.inside.y, p.inside.z)) < 45.0 and not isAdmin(src) then teleport(src, p.street) break end
            end
        end
    end
end
AddEventHandler('bnd_sweep:rescue', rescue)   -- 시험용
CreateThread(function() while true do Wait(10000) rescue() end end)

AddEventHandler('playerDropped', function()
    local run = runOf(source)
    if run then dropped(run, source) end
end)
AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    for _, run in pairs(Runs) do for _, s in ipairs(crewList(run)) do if run.inside[s] then putOut(run, s) end end deleteGuards(run) end
end)

--------------------------------------------------------------------------------
-- 관리자
--------------------------------------------------------------------------------
local function siteArg(a)
    a = tostring(a or '')
    for id, S in pairs(Config.Sites) do if a == id or a == S.Alias then return id end end
end
-- 이름을 안 쓰면 지금 있는 건물 (안쪽 150m)
local function siteHere(src)
    local best, bd = nil, 150.0
    for id in pairs(Config.Sites) do
        local d = dist(src, pts(id).inside)
        if d < bd then best, bd = id, d end
    end
    return best
end
local function here(src)
    local ped = GetPlayerPed(src)
    local c = GetEntityCoords(ped)
    local function r(v) return math.floor(v * 100 + 0.5) / 100 end
    return { x = r(c.x), y = r(c.y), z = r(c.z), w = r(GetEntityHeading(ped)) }
end

local LIST = { loot = 'loot', guard = 'guards' }
local KO = { loot = '재료 상자', guard = '경비' }
QBCore.Commands.Add('sweeppoint', '소탕 자리 저장 (관리자): loot · guard [무기] [체력] · inside · street · undo · clear', {
    { name = '종류', help = 'loot · guard · inside · street · undo loot · clear guard' },
    { name = '옵션', help = '장소(약국 · 총기) · guard 는 무기와 체력 (예: guard weapon_smg 300)' },
}, false, function(src, args)
    local kind, id, rest = tostring(args[1] or ''), nil, {}
    for i = 2, #args do
        local s = siteArg(args[i])
        if s then id = s else rest[#rest + 1] = args[i] end
    end
    if kind == 'street' and not id then return notify(src, '길에서는 장소 이름을 써 주세요. 예: /sweeppoint street 약국', 'error') end
    id = id or siteHere(src)
    if not id then return notify(src, '건물 안에서 하거나 장소 이름을 써 주세요. (약국 · 총기 · 이동은 /sweepgo 약국)', 'error') end
    local label = Config.Sites[id].label
    local S = Saved[id] or {}
    Saved[id] = S
    if kind == 'street' or kind == 'inside' then
        S[kind] = here(src)
        savePoints()
        return notify(src, ('[%s] %s 자리를 저장했어요.'):format(label, kind == 'street' and '건물 앞' or '들어오는'), 'success')
    elseif LIST[kind] then
        local key, p = LIST[kind], here(src)
        if kind == 'guard' then
            for _, a in ipairs(rest) do
                local n = tonumber(a)
                if n then p.health = math.max(101, math.min(5000, math.floor(n)))
                else
                    local w = a:lower()
                    if not w:find('^weapon_') then w = 'weapon_' .. w end
                    if not (QBCore.Shared.Items or {})[w] then return notify(src, ('없는 무기예요: %s (예: weapon_smg)'):format(a), 'error') end
                    p.weapon = w
                end
            end
        end
        S[key] = S[key] or {}
        S[key][#S[key] + 1] = p
        savePoints()
        return notify(src, ('[%s] %s #%d 저장%s'):format(label, KO[kind], #S[key],
            (p.weapon or p.health) and (' (%s · 체력 %s)'):format(p.weapon and itemLabel(p.weapon) or '기본 무기', p.health or '기본') or ''), 'success')
    elseif (kind == 'undo' or kind == 'clear') and LIST[rest[1] or ''] then
        local key = LIST[rest[1]]
        S[key] = S[key] or {}
        if kind == 'clear' then S[key] = {} else table.remove(S[key]) end
        savePoints()
        return notify(src, ('[%s] %s 자리를 지웠어요. (남은 %d개)'):format(label, KO[rest[1]], #S[key]), 'success')
    end
    notify(src, '예: /sweeppoint loot · /sweeppoint guard weapon_smg 300 · /sweeppoint inside · /sweeppoint undo guard', 'primary', 9000)
end, 'admin')

QBCore.Commands.Add('sweepgo', '소탕 건물로 이동 (관리자): /sweepgo 약국 · /sweepgo 총기 밖', { { name = '장소', help = '약국 · 총기' }, { name = '밖', help = '밖 = 건물 앞으로' } }, false, function(src, args)
    local id = siteArg(args[1])
    if not id then return notify(src, '예: /sweepgo 약국 · /sweepgo 총기 · /sweepgo 총기 밖', 'error') end
    teleport(src, args[2] and pts(id).street or pts(id).inside)
end, 'admin')
-- 제작이 되는지 확인용: 소탕에서 나오는 재료 + 제작에 드는 다른 재료를 종류마다 n개씩
QBCore.Commands.Add('재료지급', '제작 재료 지급 (관리자): /재료지급 약국 [개수] [ID] · /재료지급 총기 10', {
    { name = '종류', help = '약국 (판도라) · 총기 (제작소)' }, { name = '개수', help = '종류마다 몇 개 (기본 10 · 최대 100)' }, { name = 'ID', help = '받을 사람 (안 쓰면 나)' },
}, false, function(src, args)
    local id = siteArg(args[1])
    if not id then return notify(src, '예: /재료지급 약국 · /재료지급 총기 10 · /재료지급 총기 10 3', 'error') end
    local n = math.max(1, math.min(100, math.floor(tonumber(args[2]) or 10)))
    local to = tonumber(args[3]) or src
    if not QBCore.Functions.GetPlayer(to) then return notify(src, '그 ID 의 플레이어가 없어요.', 'error') end
    local S, items, full = Config.Sites[id], {}, {}
    for _, l in ipairs(S.Loot) do items[#items + 1] = l.item end
    for _, i in ipairs(S.TestExtra or {}) do items[#items + 1] = i end
    for _, i in ipairs(items) do
        if exports['qb-inventory']:AddItem(to, i, n, false, nil, 'bnd_sweep:admin') then
            TriggerClientEvent('qb-inventory:client:ItemBox', to, (QBCore.Shared.Items or {})[i], 'add', n)
        else full[#full + 1] = itemLabel(i) end
    end
    print(('[bnd_sweep] 관리자 %s 님이 %s 님에게 %s 재료 %d개씩 지급'):format(GetPlayerName(src) or src, GetPlayerName(to), S.BusinessName, n))
    if #full > 0 then return notify(src, '가방이 꽉 차서 못 준 재료: ' .. table.concat(full, ', '), 'error', 9000) end
    notify(src, ('%s 재료를 %d개씩 지급했어요.'):format(S.BusinessName, n), 'success')
end, 'admin')

QBCore.Commands.Add('sweepshow', '소탕 자리 표시 켜고 끄기 (관리자)', {}, false, function(src) TriggerClientEvent('bnd_sweep:client:show', src, allPoints()) end, 'admin')
QBCore.Commands.Add('sweepstart', '소탕 작전 바로 시작 (관리자 테스트): /sweepstart 약국', { { name = '장소', help = '약국 · 총기' } }, false, function(src, args)
    local ok, err = start(src, siteArg(args[1]), true)
    if not ok then notify(src, err, 'error') end
end, 'admin')
QBCore.Commands.Add('sweepstop', '진행 중인 소탕 작전 모두 끝내기 (관리자)', {}, false, function(src)
    local n = 0
    for _, run in pairs(Runs) do n = n + 1 endRun(run, '관리자가 작전을 끝냈어요.', false) end
    notify(src, n > 0 and ('%d개 작전을 끝냈어요.'):format(n) or '진행 중인 작전이 없어요.')
end, 'admin')
