-- 선누도 폐차 수리 (서버): 의뢰 · 차 만들기 · 도착 · 고칠 곳 · 보상은 모두 서버가 정해요
local QBCore = exports['qb-core']:GetCoreObject()

local function notify(src, msg, kind, ms) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', ms or 7000) end
local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end
local function shuffle(t) for i = #t, 2, -1 do local j = math.random(i) t[i], t[j] = t[j], t[i] end return t end

local Jobs, Ready, Seq = {}, {}, 0   -- Jobs[src] = 지금 의뢰 · Ready[citizenid] = 다시 받을 수 있는 시각
-- job.stage: 1 = 가져오는 중 · 2 = 정비소에서 수리 중

local function isStaff(src)
    local ok, id = pcall(function() return exports.bnd_group:BusinessOf(src) end)
    return ok and id == Config.Business
end
-- job.place: 'repair' = 수리 구역 (엔진 · 타이어 · 문 · 유리) → 'paint' = 도색 구역 (녹 제거 · 도색) · 'all' = 도색 구역이 없어서 한곳에서 다
local function placeOf(t) return (t.kind == 'rust' or t.kind == 'paint') and 'paint' or 'repair' end
local function canHere(j, t) return j.place == 'all' or j.place == placeOf(t) end
local function target(j) return BndZones(j.place == 'paint' and 'paint' or 'repair') end

--------------------------------------------------------------------------------
-- 랜덤한 폐차 상태
--------------------------------------------------------------------------------
local TIRES = { { 0, '운전석 앞' }, { 1, '조수석 앞' }, { 4, '운전석 뒤' }, { 5, '조수석 뒤' } }
local SIDES = { [0] = '운전석', [1] = '조수석' }

local function pickGrade()
    local total = 0
    for _, g in ipairs(Config.Grades) do total = total + g.chance end
    local x = math.random() * total
    for _, g in ipairs(Config.Grades) do
        x = x - g.chance
        if x < 0 then return g end
    end
    return Config.Grades[1]
end

local function makeTasks(n)
    local tires = shuffle({ table.unpack(TIRES) })
    local side, gside = math.random(0, 1), math.random(0, 1)
    -- 폐차는 늘 녹슬어 있어요: 엔진 + 녹 제거는 항상, 나머지는 랜덤
    local pool = shuffle({
        { kind = 'tire', idx = tires[1][1], label = tires[1][2] .. ' 타이어 교체' },
        { kind = 'tire', idx = tires[2][1], label = tires[2][2] .. ' 타이어 교체' },
        math.random(2) == 1 and { kind = 'door_attach', idx = side, label = SIDES[side] .. ' 문 달기' }
            or { kind = 'door_swap', idx = side, label = SIDES[side] .. ' 문 교체' },
        { kind = 'glass', idx = gside, label = SIDES[gside] .. ' 유리 교체' },
        { kind = 'paint', label = '도색' },
    })
    local out = { math.random(2) == 1 and { kind = 'engine_fix', label = '엔진 수리' } or { kind = 'engine_swap', label = '엔진 교체' }, { kind = 'rust', label = '녹 제거' } }
    local paint
    for i = 1, math.min(#pool, math.max(1, n - 2)) do
        if pool[i].kind == 'paint' then paint = pool[i] else out[#out + 1] = pool[i] end
    end
    if paint then
        paint.color = Config.PaintColors[math.random(#Config.PaintColors)]
        paint.label = ('도색 (%s)'):format(paint.color.name)
        out[#out + 1] = paint   -- 도색은 항상 마지막
    end
    for i, t in ipairs(out) do t.id = i end
    return out
end

local function average(job)
    local sum, n = 0, 0
    for _, t in ipairs(job.tasks) do sum, n = sum + (t.score or 0), n + 1 end
    return n > 0 and sum / n or 0
end
local function rewardOf(job)
    local share = Config.MinShare + (1 - Config.MinShare) * average(job) / 100
    local r = math.floor(job.grade.reward * share / Config.Round + 0.5) * Config.Round
    return math.max(0, math.min(Config.MaxReward, r))
end

--------------------------------------------------------------------------------
-- 상태 보내기 · 끝내기
--------------------------------------------------------------------------------
local function push(src)
    local j = Jobs[src]
    if not j then return TriggerClientEvent('bnd_salvage:client:state', src, nil) end
    TriggerClientEvent('bnd_salvage:client:state', src, {
        id = j.id, stage = j.stage, net = j.net, name = j.name, grade = j.grade.label, spot = j.spot, tasks = j.tasks, rust = j.rust, rusty = j.rusty, clean = j.clean, hits = j.hits, raised = j.raised,
        place = j.place, zones = target(j), left = math.max(0, j.endsAt - os.time()), max = j.grade.reward,
    })
end

-- 안전말목 (의뢰한 사람 게임이 만든 물체) 치우기
local function clearStands(j)
    for _, net in ipairs(j.stands or {}) do
        local e = NetworkGetEntityFromNetworkId(net)
        if e and e ~= 0 and DoesEntityExist(e) and GetEntityModel(e) == joaat(Config.StandModel) then DeleteEntity(e) end
    end
    j.stands = nil
end

local function finish(src, msg, kind)
    local j = Jobs[src]
    if not j then return end
    Jobs[src] = nil
    Ready[j.cid] = os.time() + Config.CooldownMinutes * 60
    if j.veh and DoesEntityExist(j.veh) then DeleteEntity(j.veh) end
    clearStands(j)
    pcall(function() exports['qb-vehiclekeys']:RemoveKeys(src, j.plate) end)
    TriggerClientEvent('bnd_salvage:client:state', src, nil)
    if msg then notify(src, msg, kind or 'error', 10000) end
end

local function cooldown(cid) return math.max(0, (Ready[cid] or 0) - os.time()) end

--------------------------------------------------------------------------------
-- 의뢰 받기 (사업체 MDT 에서 · bnd_group 이 불러요)
--------------------------------------------------------------------------------
local function freeSpot()
    local cars = GetAllVehicles()
    local list = {}
    for _, s in ipairs(Config.Spots) do list[#list + 1] = s end
    for _, s in ipairs(shuffle(list)) do
        local at, free = vector3(s.pos.x, s.pos.y, s.pos.z), true
        for _, v in ipairs(cars) do if #(GetEntityCoords(v) - at) < 3.5 then free = false break end end
        if free then return s end
    end
end

-- 차 만들기 (번호판 · 주인 표시까지)
local function makeCar(model, x, y, z, w, plate, cid)
    local veh = CreateVehicleServerSetter(joaat(model), 'automobile', x, y, z, w)
    local t = GetGameTimer() + 5000
    while (not veh or veh == 0 or not DoesEntityExist(veh)) and GetGameTimer() < t do Wait(10) end
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    SetVehicleNumberPlateText(veh, plate)
    Entity(veh).state:set('salvageOwner', cid, true)      -- 이 사람만 운전할 수 있어요
    Entity(veh).state:set('fuel', 45.0, true)
    return veh
end

local Starting = {}
local function start(src)
    src = tonumber(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P or not isStaff(src) then return { ok = false, error = '튜닝샵 직원만 할 수 있어요.' } end
    if Jobs[src] or Starting[src] then return { ok = false, error = '이미 폐차 수리 의뢰를 하고 있어요.' } end
    local cid = P.PlayerData.citizenid
    local cd = cooldown(cid)
    if cd > 0 then return { ok = false, error = ('%d분 %02d초 뒤에 다시 받을 수 있어요.'):format(cd // 60, cd % 60) } end
    local md = P.PlayerData.metadata or {}
    if md.isdead or md.inlaststand or md.ishandcuffed then return { ok = false, error = '지금은 할 수 없어요.' } end
    if GetResourceState('bnd_work') == 'started' then
        local ok, why = pcall(function() return exports.bnd_work:BlockReason(src, 'salvage') end)
        if ok and why then return { ok = false, error = why } end
    end
    if #BndZones('repair') == 0 then return { ok = false, error = '수리 구역이 없어요. 관리자에게 말해 주세요.' } end
    local spot = freeSpot()
    if not spot then return { ok = false, error = '지금은 빈 주차장이 없어요. 잠시 후 다시 해 주세요.' } end

    Starting[src] = true
    local ok, res = pcall(function()
        local g = pickGrade()
        local model = g.models[math.random(#g.models)]
        local plate = ('SLV%05d'):format(math.random(0, 99999))
        local veh = makeCar(model, spot.pos.x, spot.pos.y, spot.pos.z, spot.pos.w, plate, cid)
        if not veh then return { ok = false, error = '차를 준비하지 못했어요. 다시 해 주세요.' } end
        if not QBCore.Functions.GetPlayer(src) then DeleteEntity(veh) return { ok = false, error = '나갔어요.' } end
        Seq = Seq + 1
        local info = (QBCore.Shared.Vehicles or {})[(Config.RustyModels or {})[model] or model] or {}   -- 녹슨 모델은 차 목록에 없어서 깨끗한 모델 이름으로
        local hits = {}
        for i = 1, 7 do hits[i] = { x = (math.random() - 0.5) * 1.8, y = (math.random() - 0.5) * 4.0, z = math.random() * 0.6 } end
        Jobs[src] = {
            id = Seq, cid = cid, stage = 1, place = #BndZones('paint') > 0 and 'repair' or 'all', grade = g, model = model, name = ((info.brand or '') .. ' ' .. (info.name or model)):gsub('^ ', ''),
            veh = veh, net = NetworkGetNetworkIdFromEntity(veh), plate = plate, tasks = makeTasks(g.parts), hits = hits,
            rust = Config.RustColors[math.random(#Config.RustColors)], rusty = (Config.RustyModels or {})[model] ~= nil,
            clean = Config.CleanColors[math.random(#Config.CleanColors)],
            spot = { name = spot.name, x = spot.pos.x, y = spot.pos.y, z = spot.pos.z }, endsAt = os.time() + Config.DriveMinutes * 60,
        }
        pcall(function() exports['qb-vehiclekeys']:GiveKeys(src, plate) end)
        return { ok = true }
    end)
    Starting[src] = nil
    if not ok then print('^1[bnd_salvage] ' .. tostring(res) .. '^7') return { ok = false, error = '오류가 났어요. 다시 해 주세요.' } end
    if not res.ok then return res end
    local j = Jobs[src]
    push(src)
    notify(src, ('%s에 폐차 직전인 %s (%s)이(가) 있어요. 조심해서 수리 구역으로 몰고 오세요.'):format(j.spot.name, j.name, j.grade.label), 'success', 12000)
    print(('[bnd_salvage] %s(%s) 의뢰: %s %s · %s'):format(GetPlayerName(src) or src, cid, j.grade.label, j.model, j.spot.name))
    return { ok = true }
end
exports('Start', start)

local function quit(src)
    src = tonumber(src)
    if not Jobs[src] then return { ok = false, error = '하고 있는 의뢰가 없어요.' } end
    finish(src, ('폐차 수리를 그만뒀어요. %d분 뒤에 다시 받을 수 있어요.'):format(Config.CooldownMinutes))
    return { ok = true }
end
exports('Quit', quit)
RegisterNetEvent('bnd_salvage:server:quit', function() quit(source) end)

-- MDT 화면용
exports('Info', function(src)
    src = tonumber(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return { ok = false } end
    local j, grades, total = Jobs[src], {}, 0
    for _, g in ipairs(Config.Grades) do total = total + g.chance end
    for i, g in ipairs(Config.Grades) do
        grades[i] = { label = g.label, chance = math.floor(g.chance / total * 100 + 0.5), parts = g.parts, max = math.min(Config.MaxReward, g.reward),
            min = math.floor(g.reward * Config.MinShare / Config.Round) * Config.Round }
    end
    local job
    if j then
        local tasks = {}
        for i, t in ipairs(j.tasks) do tasks[i] = { label = t.label, done = t.done == true, score = t.score } end
        job = { name = j.name, grade = j.grade.label, stage = j.stage, place = j.place, spot = j.spot.name, left = math.max(0, j.endsAt - os.time()), tasks = tasks }
    end
    return { ok = true, cooldown = cooldown(P.PlayerData.citizenid), cooldownMin = Config.CooldownMinutes, grades = grades, job = job }
end)
exports('IsWorking', function(src) return Jobs[tonumber(src)] ~= nil end)

--------------------------------------------------------------------------------
-- 정비소 도착 → 부위마다 수리
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_salvage:server:ready', function()   -- 의뢰한 사람 게임이 차를 망가뜨려 놨어요 → 이제부터 엔진을 봐요
    local j = Jobs[source]
    if j then j.ready = true end
end)

RegisterNetEvent('bnd_salvage:server:arrive', function()
    local src = source
    local j = Jobs[src]
    if not j or j.stage ~= 1 or not DoesEntityExist(j.veh) then return end
    if GetPedInVehicleSeat(j.veh, -1) ~= GetPlayerPed(src) then return end
    local at, shop, name = GetEntityCoords(j.veh), nil, nil
    for _, z in ipairs(target(j)) do
        if BndInZone(z, at) then shop, name = z.key, z.name break end
    end
    if not shop then return notify(src, '네모 구역 안에 차를 세워 주세요.', 'error') end
    for _, o in pairs(Jobs) do
        if o ~= j and o.stage == 2 and o.shop == shop then return notify(src, '다른 직원이 이 구역을 쓰고 있어요. 다른 구역으로 가거나 잠시 기다려 주세요.', 'error') end
    end
    j.stage, j.shop, j.endsAt = 2, shop, os.time() + Config.RepairMinutes * 60
    push(src)
    notify(src, ('%s에 도착했어요. 차에서 내려 표시된 곳을 고치세요.'):format(name), 'success')
end)

-- 녹을 벗기면 깨끗한 모델로 바꿔요 (녹슨 모델로 나온 차만 · 못 만들면 그대로 두고 계속)
local function swapClean(src, j)
    if not j.rusty then return end
    local c, h, old = GetEntityCoords(j.veh), GetEntityHeading(j.veh), j.veh
    local veh = makeCar(Config.RustyModels[j.model], c.x, c.y, c.z, h, j.plate, j.cid)
    if not veh then return end
    if Jobs[src] ~= j then DeleteEntity(veh) return end   -- 만드는 사이에 의뢰가 끝났어요
    FreezeEntityPosition(veh, true)
    j.veh, j.net, j.rusty = veh, NetworkGetNetworkIdFromEntity(veh), false
    if DoesEntityExist(old) then DeleteEntity(old) end
end

local function taskOf(j, id)
    for _, t in ipairs(j.tasks) do if t.id == id then return t end end
end
local function nearCar(src, j)
    return DoesEntityExist(j.veh) and #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(j.veh)) <= 8.0
end

-- 안전말목 설치 (타이어를 갈아야 할 때만)
RegisterNetEvent('bnd_salvage:server:raise', function()
    local src = source
    local j = Jobs[src]
    if not j or j.stage ~= 2 or j.raised or not nearCar(src, j) then return end
    for _, t in ipairs(j.tasks) do
        if t.kind == 'tire' and not t.done then
            if not BndHasStand(src) then return notify(src, '안전말목 세트가 필요해요. 차량 부품 상점에서 사 오세요.', 'error') end
            j.raised = true
            push(src)
            return notify(src, '안전말목을 설치했어요. 이제 타이어를 뺄 수 있어요.', 'success')
        end
    end
end)
RegisterNetEvent('bnd_salvage:server:stands', function(nets)
    local j = Jobs[source]
    if not j or not j.raised or type(nets) ~= 'table' then return end
    j.stands = j.stands or {}
    for i = 1, math.min(#nets, 4) do if tonumber(nets[i]) and #j.stands < 8 then j.stands[#j.stands + 1] = tonumber(nets[i]) end end
end)

RegisterNetEvent('bnd_salvage:server:begin', function(id)
    local src = source
    local j = Jobs[src]
    local t = j and j.stage == 2 and taskOf(j, tonumber(id))
    if not t or t.done or not canHere(j, t) or not nearCar(src, j) then return end
    if t.kind == 'paint' then
        for _, o in ipairs(j.tasks) do if o ~= t and not o.done then return notify(src, '도색은 다른 곳을 다 고친 뒤 마지막에 해요.', 'error') end end
    end
    if t.kind == 'tire' then
        if not j.raised then return notify(src, '먼저 안전말목으로 차를 띄워 주세요.', 'error') end
        if not t.step then
            local ok, why = BndTireRoom(src, Config.Tire.OldItem)
            if not ok then return notify(src, why, 'error') end
        elseif t.step == 'off' then
            if BndTireCount(src, Config.Tire.NewItem) < 1 or not BndTireTake(src, Config.Tire.NewItem) then
                return notify(src, '새 타이어가 필요해요. 차량 부품 상점에서 사 오세요.', 'error')
            end
            t.step = 'mount'   -- 끼워 놨어요: 나사 조이기를 못 끝내도 타이어를 또 살 필요는 없어요
            push(src)
        end
    end
    if (t.kind == 'door_attach' or t.kind == 'door_swap') and Config.Door.Item and not t.step then
        if BndTireCount(src, Config.Door.Item) < 1 or not BndTireTake(src, Config.Door.Item) then
            return notify(src, '새 문이 필요해요. 차량 부품 상점에서 사 오세요.', 'error')
        end
        t.step = 'fit'   -- 문을 가져다 댔어요: 도중에 끊겨도 문을 또 살 필요는 없어요
        push(src)
    end
    if t.kind == 'engine_swap' and t.step == 'out' then   -- 새 엔진 · 부품을 모두 가져왔는지
        local miss = {}
        for _, p in ipairs(Config.Engine.Parts) do
            if BndTireCount(src, p.item) < 1 then miss[#miss + 1] = (QBCore.Shared.Items[p.item] or {}).label or p.item end
        end
        if #miss > 0 then return notify(src, '부품이 모자라요: ' .. table.concat(miss, ', ') .. ' (차량 부품 상점)', 'error', 9000) end
        for _, p in ipairs(Config.Engine.Parts) do BndTireTake(src, p.item) end
        t.step = 'in'   -- 부품은 여기서 써요: 도중에 끊겨도 또 살 필요는 없어요
        push(src)
    end
    j.now = { id = t.id, at = GetGameTimer() }
    TriggerClientEvent('bnd_salvage:client:game', src, t)
end)

RegisterNetEvent('bnd_salvage:server:score', function(id, score)
    local src = source
    local j = Jobs[src]
    if not j or j.stage ~= 2 or not j.now or j.now.id ~= tonumber(id) then return end
    local began = j.now.at
    j.now = nil
    if GetGameTimer() - began < Config.MinGameSeconds * 1000 or not nearCar(src, j) then return notify(src, '제대로 고치지 못했어요. 다시 해 주세요.', 'error') end
    local t = taskOf(j, tonumber(id))
    score = tonumber(score) or 0
    if score ~= score then score = 0 end
    score = math.floor(math.max(0, math.min(100, score)) + 0.5)
    if t.kind == 'tire' and not t.step then   -- 나사를 다 풀었어요 → 폐타이어가 나와요
        if not BndTireGive(src, Config.Tire.OldItem) then return notify(src, '가방이 꽉 차서 타이어를 뺄 수 없어요.', 'error') end
        t.step, t.first = 'off', score
        push(src)
        return notify(src, '폐타이어를 뺐어요. 차량 부품 상점에서 팔고 새 타이어를 사 오세요.', 'success', 9000)
    end
    if t.kind == 'engine_swap' and not t.step then   -- 낡은 엔진을 들어냈어요
        t.step, t.first = 'out', score
        push(src)
        return notify(src, '낡은 엔진을 들어냈어요. 차량 부품 상점에서 새 엔진과 부품을 사 오세요.', 'success', 9000)
    end
    t.score, t.done = t.first and math.floor((t.first + score) / 2 + 0.5) or score, true
    if t.kind == 'tire' then
        j.raised = false
        for _, o in ipairs(j.tasks) do if o.kind == 'tire' and not o.done then j.raised = true end end   -- 타이어를 다 갈면 차를 내려요
        if not j.raised then clearStands(j) end
    end
    if t.kind == 'rust' then
        swapClean(src, j)
        if Jobs[src] ~= j then return end
    end
    local left = 0
    local here = 0
    for _, o in ipairs(j.tasks) do if not o.done then left = left + 1 if canHere(j, o) then here = here + 1 end end end
    if left > 0 and here == 0 then   -- 수리는 끝 → 도색 구역으로 몰고 가기
        if #BndZones('paint') > 0 then
            j.stage, j.place, j.shop, j.endsAt = 1, 'paint', nil, os.time() + Config.DriveMinutes * 60
            push(src)
            return notify(src, '수리가 끝났어요! 이제 차를 도색 구역으로 몰고 가서 녹을 벗기고 칠하세요.', 'success', 10000)
        end
        j.place = 'all'   -- 그사이 도색 구역이 없어졌으면 여기서 마저 해요
    end
    push(src)
    if left > 0 then return end

    -- 다 고쳤어요: 먼저 의뢰를 끝내고 돈을 줘요 (두 번 못 받게)
    local P = QBCore.Functions.GetPlayer(src)
    local pay, avg = rewardOf(j), math.floor(average(j) + 0.5)
    local veh = j.veh
    j.veh = nil
    finish(src)
    SetTimeout(4000, function() if DoesEntityExist(veh) then DeleteEntity(veh) end end)   -- 다 고친 차를 잠깐 구경
    if P then P.Functions.AddMoney('bank', pay, 'bnd-salvage') end
    notify(src, ('수리 완료! %s (%s) · 평균 %d점 → %s이 은행으로 들어왔어요.'):format(j.name, j.grade.label, avg, won(pay)), 'success', 12000)
    print(('[bnd_salvage] %s(%s) 완료: %s %s · %d점 · %s'):format(GetPlayerName(src) or src, j.cid, j.grade.label, j.model, avg, won(pay)))
end)

--------------------------------------------------------------------------------
-- 지켜보기: 시간 초과 · 차가 완전히 고장
--------------------------------------------------------------------------------
function BndSalvageCheck()
    for src, j in pairs(Jobs) do
        if os.time() >= j.endsAt then
            finish(src, '시간이 다 돼서 폐차 수리에 실패했어요.')
        elseif not j.veh or not DoesEntityExist(j.veh) then
            finish(src, '폐차가 사라져서 의뢰가 취소됐어요.')
        elseif j.stage == 1 and j.ready and GetVehicleEngineHealth(j.veh) <= Config.DeadEngine then
            finish(src, '차가 완전히 고장 나서 폐차 수리에 실패했어요.')
        end
    end
end
CreateThread(function() while true do Wait(3000) BndSalvageCheck() end end)

AddEventHandler('playerDropped', function() finish(source) end)
AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    for _, j in pairs(Jobs) do
        if j.veh and DoesEntityExist(j.veh) then DeleteEntity(j.veh) end
        clearStands(j)
    end
end)
