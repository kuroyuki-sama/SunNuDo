local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands', 'Shared' })

local function notify(src, msg, kind, ms) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', ms or 6000) end
local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end
local function isAdmin(src) return QBCore.Functions.HasPermission(src, 'admin') or QBCore.Functions.HasPermission(src, 'god') or IsPlayerAceAllowed(src, 'command') end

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

--------------------------------------------------------------------------------
-- 습격 상태 (한 번에 한 크루)
--------------------------------------------------------------------------------
local Run = nil              -- 지금 진행 중
local NextRun = 0
local ReadyAt = 0            -- 전체 쿨다운
local PlayerReady = {}       -- [citizenid] = 다시 할 수 있는 시각

local function crewList(run)
    local l = {}
    for s in pairs(run.crew) do l[#l + 1] = s end
    return l
end
local function toCrew(run, ev, ...) for _, s in ipairs(crewList(run)) do TriggerClientEvent(ev, s, ...) end end
local function crewSay(run, msg, kind) for _, s in ipairs(crewList(run)) do notify(s, msg, kind) end end

local function countPolice()
    local n = 0
    local set = {}
    for _, j in ipairs(Config.PoliceJobs) do set[j] = true end
    for _, P in pairs(QBCore.Functions.GetQBPlayers()) do
        local j = P.PlayerData.job or {}
        if j.onduty and (set[j.name] or j.type == 'leo') then n = n + 1 end
    end
    return n
end

local function publicState(run)
    if not run then return nil end
    -- 진행 화면용: 남은 초 · 누가 장물을 들었는지 · 누가 넘겼는지
    local carry, done = {}, {}
    for s, items in pairs(run.got or {}) do if next(items) then carry[tostring(s)] = true end end
    for s in pairs(run.done or {}) do done[tostring(s)] = true end
    return { id = run.id, taken = run.taken, vaultOpen = run.vaultOpen, vaultTaken = run.vaultTaken, endsAt = run.endsAt,
             left = run.endsAt and math.max(0, run.endsAt - os.time()) or nil, inside = run.inside, carry = carry, done = done }
end
local function pushState(run) toCrew(run, 'bnd_raid:client:state', publicState(run)) end

local function stopTrack(src) if GetResourceState('bnd_police') == 'started' then pcall(function() exports['bnd_police']:StopTrack(src) end) end end

local function endRun(reason, ok)
    local run = Run
    if not run then return end
    Run = nil
    -- 안에 남은 사람은 밖으로
    for s in pairs(run.inside) do
        if GetPlayerName(s) then
            SetPlayerRoutingBucket(s, 0)
            local p = Points.street
            SetEntityCoords(GetPlayerPed(s), p.x, p.y, p.z, false, false, false, false)
        end
    end
    -- 경비 지우기
    for _, net in ipairs(run.guardNets) do
        local e = NetworkGetEntityFromNetworkId(net)
        if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
    end
    toCrew(run, 'bnd_raid:client:ended', ok == true)
    if reason then crewSay(run, reason, ok and 'success' or 'error') end
    ReadyAt = os.time() + Config.Cooldown
    print(('[bnd_raid] 습격 #%d 끝 (%s)'):format(run.id, ok and '성공' or tostring(reason)))
end

--------------------------------------------------------------------------------
-- 시작: 거점 작전관이 계약을 넘겨줘요  exports.bnd_raid:AssignHeistContract(src)
--------------------------------------------------------------------------------
local function assign(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return false, '플레이어 정보를 찾을 수 없어요.' end
    if Run then return false, '지금 다른 크루가 작전 중이에요.' end
    local now = os.time()
    if now < ReadyAt then return false, ('경비가 강화돼서 %d분 뒤에 다시 열려요.'):format(math.ceil((ReadyAt - now) / 60)) end
    if countPolice() < Config.MinPolice then return false, ('출근한 경찰이 %d명 이상 있어야 해요.'):format(Config.MinPolice) end
    -- 크루 = 파티 (최대 Config.MaxCrew)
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
    if #Points.loot == 0 then return false, '아직 털 자리가 정해지지 않았어요. (관리자 /raidpoint loot)' end
    NextRun = NextRun + 1
    Run = { id = NextRun, bucket = Config.BucketBase + NextRun, crew = crew, cids = cids, inside = {}, taken = {}, begin = {},
        got = {}, spawned = {}, guardNets = {}, vaultOpen = false, vaultTaken = false, alerted = {}, done = {}, startedAt = now, endsAt = nil }
    SetRoutingBucketPopulationEnabled(Run.bucket, false)
    SetRoutingBucketEntityLockdownMode(Run.bucket, 'inactive')   -- 'relaxed' 는 스크립트가 만든 경비 · 차량을 막아요 (자연 생성은 위에서 꺼요)
    for m in pairs(crew) do
        PlayerReady[cids[m]] = now + Config.PlayerCooldown
        TriggerClientEvent('bnd_raid:client:brief', m, Points.street, Config.Name)
        notify(m, ('[%s] 작전 시작! GPS 에 찍힌 건물 앞으로 가서 잠입하세요. (크루 %d명)'):format(Config.Name, #crewList(Run)), 'success', 9000)
    end
    pushState(Run)
    print(('[bnd_raid] 습격 #%d 시작 · 크루 %d명 · 리더 %s'):format(Run.id, #crewList(Run), GetPlayerName(src) or src))
    return true
end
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
    rows[#rows + 1] = { label = '작전 대기 시간', ok = now >= ReadyAt, text = now < ReadyAt and (math.ceil((ReadyAt - now) / 60) .. '분 뒤') or nil }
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


-- 관리자 테스트: /raidstart (내 파티로 바로 시작, 쿨다운 무시)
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
end, 'admin')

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
    if not member(src) or insideRun(src) then return end
    if not near(src, Points.street, 6.0) then return notify(src, '건물 앞에서 잠입하세요.', 'error') end
    if GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return notify(src, '차에서 내려서 들어가요.', 'error') end
    if not Run.endsAt then Run.endsAt = os.time() + Config.TimeLimit end
    SetPlayerRoutingBucket(src, Run.bucket)
    teleport(src, Points.inside)
    enterZone(src, 'office')
    notify(src, ('잠입 성공! 우리 크루만 있는 공간이에요. %d분 안에 털고 나오세요.'):format(math.floor(Config.TimeLimit / 60)), 'primary')
end)

RegisterNetEvent('bnd_raid:server:move', function(to)
    local src = source
    local zone = insideRun(src)
    if not zone then return end
    if to == 'garage' and zone == 'office' and near(src, Points.down, 3.0) then
        teleport(src, Points.garage) enterZone(src, 'garage')
    elseif to == 'office' and zone == 'garage' and near(src, Points.up, 3.0) then
        teleport(src, Points.inside) enterZone(src, 'office')
    end
end)

RegisterNetEvent('bnd_raid:server:exit', function()
    local src = source
    if insideRun(src) ~= 'office' or not near(src, Points.inside, 3.0) then return end
    Run.inside[src] = nil
    SetPlayerRoutingBucket(src, 0)
    teleport(src, Points.street)
    -- 장물을 들고 나오면 경찰에 신고 + 위치 추적
    if next(Run.got[src] or {}) and not Run.alerted[src] then
        Run.alerted[src] = true
        if GetResourceState('bnd_police') == 'started' then
            pcall(function() exports['bnd_police']:TrackSuspect(src, '에이전시 본부 침입 · 절도', '록포드 힐스 에이전시 본부에서 무장 절도범이 장물을 들고 도주 중', Config.PursuitSeconds) end)
        end
        notify(src, ('⚠️ 경보가 울렸어요! %d분 동안 경찰이 내 위치를 쫓아요. 거점으로 장물을 가져가세요.'):format(math.floor(Config.PursuitSeconds / 60)), 'error', 9000)
        TriggerClientEvent('bnd_raid:client:gotoHandin', src, Points.handin)
    else
        notify(src, '건물 밖으로 나왔어요.', 'primary')
    end
    pushState(Run)
end)

--------------------------------------------------------------------------------
-- 털기: 시작 → (시간) → 끝. 서버가 시간 · 자리 · 이미 털렸는지 확인
--------------------------------------------------------------------------------
local function give(src, item, count)
    count = math.floor(count)
    if count <= 0 then return 0 end
    local ok = exports['qb-inventory']:AddItem(src, item, count, false, nil, 'bnd_raid:loot')
    if not ok then return 0 end
    TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[item], 'add', count)
    Run.got[src] = Run.got[src] or {}
    Run.got[src][item] = (Run.got[src][item] or 0) + count
    return count
end

RegisterNetEvent('bnd_raid:server:begin', function(kind, idx)
    local src = source
    local zone = insideRun(src)
    if not zone then return end
    if kind == 'loot' then
        idx = tonumber(idx)
        local p = idx and Points.loot[idx]
        if not p or Run.taken[idx] or (p.zone or 'office') ~= zone or not near(src, p, 2.5) then return end
    elseif kind == 'vault' then
        if zone ~= 'garage' or Run.vaultTaken or not near(src, Points.vault, 3.0) then return end
        if not Run.vaultOpen and Config.VaultItem ~= '' then
            local has = exports['qb-inventory']:HasItem(src, Config.VaultItem, 1)
            if not has then return notify(src, ('금고를 뚫으려면 %s 이(가) 필요해요.'):format((QBCore.Shared.Items[Config.VaultItem] or {}).label or Config.VaultItem), 'error') end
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
    local need = (kind == 'vault' and not Run.vaultOpen) and Config.VaultSeconds or Config.LootSeconds
    if os.time() - b.at < need - 1 then return end
    if kind == 'loot' then
        idx = tonumber(idx)
        local p = Points.loot[idx]
        if idx ~= b.idx or not p or Run.taken[idx] or not near(src, p, 3.0) then return end
        Run.taken[idx] = true
        local got = {}
        if p.quest then
            local n = give(src, Config.QuestItem.item, Config.QuestItem.count)
            if n > 0 then got[#got + 1] = ('%s %d개'):format(Config.QuestItem.label, n) end
        end
        local roll = Config.LootTable[math.random(#Config.LootTable)]
        local n = give(src, roll.item, math.random(roll.min, roll.max))
        if n > 0 then got[#got + 1] = ('%s %d개'):format((QBCore.Shared.Items[roll.item] or {}).label or roll.item, n) end
        notify(src, #got > 0 and ('챙겼어요: ' .. table.concat(got, ', ')) or '가방이 가득 차서 못 챙겼어요.', #got > 0 and 'success' or 'error')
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
            if n > 0 then got[#got + 1] = ('%s %d개'):format((QBCore.Shared.Items[t.item] or {}).label or t.item, n) end
        end
        notify(src, '금고를 털었어요: ' .. table.concat(got, ', '), 'success')
    end
    pushState(Run)
end)

--------------------------------------------------------------------------------
-- 거점에 장물 넘기기: 검은돈 + 평판 하락 + 추적 끝
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_raid:server:handin', function()
    local src = source
    if not Run or not Run.crew[src] or Run.inside[src] then return end
    if not near(src, Points.handin, 4.0) then return end
    local total, sold = 0, {}
    for item, price in pairs(Config.Sell) do
        local mine = (Run.got[src] or {})[item] or 0   -- 이번 습격에서 챙긴 만큼만
        if mine > 0 then
            local have = exports['qb-inventory']:GetItemCount(src, item) or 0
            local n = math.min(mine, have)
            if n > 0 and exports['qb-inventory']:RemoveItem(src, item, n, false, 'bnd_raid:handin') then
                total = total + n * price
                sold[#sold + 1] = ('%s %d'):format((QBCore.Shared.Items[item] or {}).label or item, n)
                Run.got[src][item] = mine - n
            end
        end
    end
    if total <= 0 then return notify(src, '넘길 장물이 없어요.', 'error') end
    local paid = false
    local info = Config.DirtyMoneyItem ~= '' and QBCore.Shared.Items[Config.DirtyMoneyItem]
    if info and GetResourceState('bnd_dirtymoney') == 'started' then
        -- 검은돈은 10만 원 다발로 받아요 (bnd_dirtymoney)
        local ok, r = pcall(function() return exports['bnd_dirtymoney']:AddDirtyMoney(src, total, 'bnd_raid:handin') end)
        paid = ok and r
    elseif info then paid = exports['qb-inventory']:AddItem(src, Config.DirtyMoneyItem, total, false, nil, 'bnd_raid:handin') end
    if not paid then local P = QBCore.Functions.GetPlayer(src) if P then P.Functions.AddMoney('cash', total, 'bnd_raid:handin') end end
    if GetResourceState('bnd_underground') == 'started' then pcall(function() exports['bnd_underground']:AddRep(src, -Config.RepLoss) end) end
    stopTrack(src)
    Run.done[src] = true
    notify(src, ('장물을 넘겼어요: %s → %s %s · 평판 -%d'):format(table.concat(sold, ', '), info and '검은돈' or '현금', won(total), Config.RepLoss), 'success', 9000)
    -- 크루 모두 넘겼거나 밖에서 더 넘길 게 없으면 성공으로 끝
    local left = false
    for s in pairs(Run.crew) do
        if Run.inside[s] then left = true end
        for _, n in pairs(Run.got[s] or {}) do if n > 0 then left = true end end
    end
    if not left then endRun(('[%s] 작전 성공! 수고했어요.'):format(Config.Name), true) else pushState(Run) end
end)

--------------------------------------------------------------------------------
-- 시간 초과 · 전멸 · 나간 사람
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        Wait(5000)
        local run = Run
        if run then
            for s in pairs(run.crew) do if not GetPlayerName(s) then run.crew[s] = nil run.inside[s] = nil end end
            if not next(run.crew) then endRun(nil, false)
            elseif run.endsAt and os.time() > run.endsAt and next(run.inside) then
                endRun('시간이 다 됐어요. 경비 지원이 도착해서 건물 밖으로 도망쳤어요.', false)
            else
                -- 안에 있는 크루가 모두 쓰러지면 실패 (밖으로)
                local anyIn, allDown = false, true
                for s in pairs(run.inside) do
                    anyIn = true
                    local P = QBCore.Functions.GetPlayer(s)
                    local m = P and P.PlayerData.metadata or {}
                    if not (m.isdead or m.inlaststand) then allDown = false end
                end
                if anyIn and allDown then endRun('크루가 모두 쓰러졌어요. 작전 실패.', false) end
            end
            -- 시작하고 1시간 넘게 아무도 안 들어가면 정리
            if Run == run and not run.endsAt and os.time() - run.startedAt > 3600 then endRun('작전 시간이 지나 계약이 취소됐어요.', false) end
        end
    end
end)

RegisterNetEvent('bnd_raid:server:guardNets', function(nets, zone)
    local src = source
    if not member(src) or type(nets) ~= 'table' then return end
    for _, n in ipairs(nets) do if tonumber(n) then Run.guardNets[#Run.guardNets + 1] = tonumber(n) end end
    -- 하나도 못 만들었으면 다음에 그 구역에 들어오는 사람이 다시 만들어요
    if #nets == 0 and (zone == 'office' or zone == 'garage') then
        Run.spawned[zone] = nil
        print(('[bnd_raid] 경비를 만들지 못했어요 (%s). 다음에 들어오면 다시 해요.'):format(zone))
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    if Run and Run.crew[src] then Run.crew[src] = nil Run.inside[src] = nil end
end)

--------------------------------------------------------------------------------
-- 관리자: 자리 정하기  /raidpoint 종류
--------------------------------------------------------------------------------
local SINGLE = { street = true, inside = true, down = true, garage = true, up = true, vault = true, handin = true }
QBCore.Commands.Add('raidpoint', '습격 자리 저장 (관리자): street · inside · down · garage · up · vault · handin · loot [quest] · guard · clear loot|guard · undo loot|guard', {
    { name = '종류', help = 'street · inside · down · garage · up · vault · handin · loot · guard · clear · undo' },
    { name = '옵션', help = 'loot quest (기밀 노트북 자리) · clear/undo 뒤에 loot 또는 guard' },
}, false, function(src, args)
    local kind, opt = tostring(args[1] or ''), tostring(args[2] or '')
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local here = { x = math.floor(c.x * 100) / 100, y = math.floor(c.y * 100) / 100, z = math.floor(c.z * 100) / 100, w = math.floor(h) }
    -- 사무실 층 / 지하 중 가까운 쪽으로 구역을 정해요
    local function zoneHere()
        local di = #(c - v3(Points.inside))
        local dg = #(c - v3(Points.garage))
        return dg < di and 'garage' or 'office'
    end
    if SINGLE[kind] then
        Points[kind] = here
        savePoints()
        return notify(src, ('%s 자리를 저장했어요.'):format(kind), 'success')
    elseif kind == 'loot' then
        here.zone = zoneHere()
        if opt == 'quest' then here.quest = true end
        Points.loot[#Points.loot + 1] = here
        savePoints()
        return notify(src, ('털 자리 #%d 저장 (%s%s)'):format(#Points.loot, here.zone == 'garage' and '지하' or '사무실', here.quest and ' · 기밀' or ''), 'success')
    elseif kind == 'guard' then
        here.zone = zoneHere()
        Points.guards[#Points.guards + 1] = here
        savePoints()
        return notify(src, ('경비 자리 #%d 저장 (%s)'):format(#Points.guards, here.zone == 'garage' and '지하' or '사무실'), 'success')
    elseif kind == 'clear' and (opt == 'loot' or opt == 'guard') then
        Points[opt == 'loot' and 'loot' or 'guards'] = {}
        savePoints()
        return notify(src, ('%s 자리를 모두 지웠어요.'):format(opt == 'loot' and '털' or '경비'), 'success')
    elseif kind == 'undo' and (opt == 'loot' or opt == 'guard') then
        local t = Points[opt == 'loot' and 'loot' or 'guards']
        if #t > 0 then table.remove(t) savePoints() end
        return notify(src, ('마지막 %s 자리를 지웠어요. (남은 %d개)'):format(opt == 'loot' and '털' or '경비', #t), 'success')
    end
    notify(src, '예: /raidpoint street · /raidpoint loot · /raidpoint loot quest · /raidpoint guard · /raidpoint undo loot', 'primary', 9000)
end, 'admin')

-- 관리자: 자리 보기 (내 화면에 번호 표시) · 세팅하러 들어가기
QBCore.Commands.Add('raidshow', '습격 자리 표시 켜고 끄기 (관리자)', {}, false, function(src)
    TriggerClientEvent('bnd_raid:client:toggleShow', src, Points)
end, 'admin')
QBCore.Commands.Add('raidgo', '습격 자리로 이동 (관리자): inside · garage · street · handin', { { name = '자리', help = 'inside · garage · street · handin' } }, false, function(src, args)
    local p = Points[tostring(args[1] or 'inside')]
    if not p then return notify(src, '예: /raidgo inside · /raidgo garage', 'primary') end
    teleport(src, p)
end, 'admin')
