local QBCore = exports['qb-core']:GetCoreObject()
local C = Config.Construction

local Quotas = {}   -- [파티 키] = 할당량 정보
local Carry = {}    -- [src] = 파티 키

local function notifyP(src, msg, t, len)
    TriggerClientEvent('QBCore:Notify', src, msg, t or 'primary', len or 4000)
end

local function won(n)
    local s = tostring(math.floor(n or 0))
    local r = s:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
    return r .. '원'
end

local function charName(P)
    local ci = P.PlayerData.charinfo or {}
    return (ci.lastname or '') .. (ci.firstname or '')
end

local function keyOf(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return nil end
    local ok, party = pcall(function() return exports['bnd_party']:GetParty(src) end)
    if ok and party and party.id then return 'party:' .. tostring(party.id) end
    return 'solo:' .. P.PlayerData.citizenid
end

local function isLeader(src)
    local key = keyOf(src) or ''
    if key:sub(1, 5) == 'solo:' then return true end
    local ok, r = pcall(function() return exports['bnd_party']:IsPartyLeader(src) end)
    return ok and r == true
end

local function membersOf(key)
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if id and keyOf(id) == key then list[#list + 1] = id end
    end
    return list
end

local function nearHub(src, r)
    local ped = GetPlayerPed(src)
    local hub = WorkPlace('construction').hub
    return ped ~= 0 and hub ~= nil and #(GetEntityCoords(ped) - vector3(hub.x, hub.y, hub.z)) <= r
end

local function nearPos(src, pos, r)
    local ped = GetPlayerPed(src)
    return ped ~= 0 and #(GetEntityCoords(ped) - pos) <= r
end

local function newQuota()
    return {
        stage = 1, done1 = 0, done2 = 0, inHand = 0, spotCount = { 0, 0, 0, 0 },
        contrib = {}, names = {}, props = {}, endsAt = os.time() + C.TimeLimit,
        shownStage = 1, shown1 = 0, shown2 = 0,      -- 화면에 보여 주는 값 (딜레이 후 반영)
    }
end

local function snapshot(q)
    local arr = {}
    for cid, n in pairs(q.contrib) do arr[#arr + 1] = { name = q.names[cid] or '?', n = n } end
    table.sort(arr, function(a, b) return a.n > b.n end)
    local work = math.max(q.done1 + q.done2, 1)
    local top = {}
    for i = 1, math.min(3, #arr) do
        top[#top + 1] = { name = arr[i].name, pct = math.floor(arr[i].n / work * 1000 + 0.5) / 10 }
    end
    return {
        stage = q.shownStage, done1 = q.shown1, done2 = q.shown2, total = C.Quota,
        pct = math.floor((q.shown1 + q.shown2) / (C.Quota * 2) * 1000 + 0.5) / 10,
        left = math.max(0, q.endsAt - os.time()), top = top,
    }
end

local function broadcast(key)
    local q = Quotas[key]
    local data = q and snapshot(q) or nil
    for _, id in ipairs(membersOf(key)) do
        TriggerClientEvent('bnd_work:client:quota', id, data)
    end
end

local function clearProps(q)
    for _, e in ipairs(q.props) do
        CreateThread(function()
            -- 방금 만든 오브젝트는 존재할 때까지 잠깐 기다렸다가 삭제해요
            local t = GetGameTimer() + 3000
            while not DoesEntityExist(e) and GetGameTimer() < t do Wait(50) end
            if DoesEntityExist(e) then DeleteEntity(e) end
        end)
    end
    q.props = {}
end

-- 오브젝트 생성 (내려놓기/설치가 끝난 뒤에만 호출)
local function placeProp(q, x, y, z, h)
    local ent = CreateObject(joaat(C.Model), x, y, z, true, true, false)
    if not ent or ent == 0 then return false end
    q.props[#q.props + 1] = ent
    -- 오브젝트가 서버에 완전히 생길 때까지 잠깐 기다린 뒤에 네트워크 번호를 보내요
    CreateThread(function()
        local t = GetGameTimer() + 3000
        while not DoesEntityExist(ent) and GetGameTimer() < t do Wait(50) end
        if DoesEntityExist(ent) then
            TriggerClientEvent('bnd_work:client:fixProp', -1, NetworkGetNetworkIdFromEntity(ent), h or 0.0)
        end
    end)
    return true
end

local function endQuota(key, msg)
    local q = Quotas[key]
    local members = membersOf(key)
    if q then clearProps(q) end
    Quotas[key] = nil
    for _, id in ipairs(members) do
        Carry[id] = nil
        TriggerClientEvent('bnd_work:client:quota', id, nil)
        if msg then notifyP(id, msg[1], msg[2], 6000) end
    end
end

local function complete(key)
    local q = Quotas[key]
    local members = membersOf(key)
    local share = math.floor(C.Bonus / math.max(#members, 1))

    -- 1) 설치된 오브젝트 전부 삭제
    if q then clearProps(q) end

    -- 2) 보너스 지급
    for _, id in ipairs(members) do
        local P = QBCore.Functions.GetPlayer(id)
        if P and share > 0 then P.Functions.AddMoney('cash', share, 'bnd-work-construction-bonus') end
    end

    -- 3) 할당량 종료 + 각 플레이어에게 완료 알림 (클라이언트 상태 정리용)
    Quotas[key] = nil
    for _, id in ipairs(members) do
        Carry[id] = nil
        TriggerClientEvent('bnd_work:client:finished', id)
        TriggerClientEvent('bnd_work:client:quota', id, nil)
        notifyP(id, ('벽체 시공 완료! 보너스 %s을 나눠 받았어요.'):format(won(share)), 'success', 7000)
    end
end

local function cancelCarry(src)
    local key = Carry[src]
    if not key then return end
    Carry[src] = nil
    local q = Quotas[key]
    if q then
        q.inHand = math.max(0, q.inHand - 1)
        broadcast(key)
    end
end

-- 2초마다: 제한 시간 확인 + 패널 갱신
CreateThread(function()
    while true do
        Wait(2000)
        local ok, err = pcall(function()
            local now = os.time()
            for key, q in pairs(Quotas) do
                if now >= q.endsAt then
                    endQuota(key, { '벽체 시공 제한 시간이 끝났어요. 지급은 없어요.', 'error' })
                else
                    broadcast(key)
                end
            end
        end)
        if not ok then print('[bnd_work] 갱신 루프 오류: ' .. tostring(err)) end
    end
end)

-- NPC에서 시작
RegisterNetEvent('bnd_work:server:start', function()
    local src = source
    local key = keyOf(src)
    if not key or not nearPos(src, C.NpcPos, 6.0) then return end
    if Quotas[key] then return notifyP(src, '이미 진행 중인 노가다가 있어요.', 'primary') end
    if WorkTired and WorkTired(src, false, 'construction') then return end
    Quotas[key] = newQuota()
    notifyP(src, '노가다를 시작했어요. 자재 보관소에서 자재를 가져오세요.', 'success', 5000)
    broadcast(key)
end)

-- 자재 가져오기 (1단계: 보관소 / 2단계: 설치용 가져오기)
QBCore.Functions.CreateCallback('bnd_work:server:cPickup', function(src, cb)
    if Carry[src] then return cb(false, '이미 자재를 들고 있어요.') end
    local tired, why = WorkTired(src, true, 'construction')
    if tired then return cb(false, why) end
    if WorkMark then WorkMark(src, 'construction') end
    local key = keyOf(src)
    local q = key and Quotas[key]
    if not q then return cb(false, 'NPC에게 먼저 노가다를 시작하세요.') end

    if q.stage == 1 then
        if not nearHub(src, 6.0) then return cb(false, '자재 보관소에서 가져올 수 있어요.') end
        if q.done1 + q.inHand >= C.Quota then return cb(false, '자재를 모두 가져갔어요.') end
    else
        if not nearPos(src, C.DropPoint, 6.0) then return cb(false, '내려놓은 자재 위치에서 가져올 수 있어요.') end
        if q.done2 + q.inHand >= C.Quota then return cb(false, '가져갈 자재가 없어요.') end
    end

    q.inHand = q.inHand + 1
    Carry[src] = key
    cb(true, C.Model)
    broadcast(key)
end)

-- 내려놓기(1단계) / 설치(2단계). 진행 바가 끝난 뒤에만 여기서 오브젝트를 만들어요.
local function dropLogic(src, spotIdx, groundZ)
    local key = Carry[src]
    if not key then return false, '들고 있는 자재가 없어요.' end
    local q = Quotas[key]
    local P = QBCore.Functions.GetPlayer(src)
    local ped = GetPlayerPed(src)
    if not q or not P or ped == 0 or key ~= keyOf(src) then
        cancelCarry(src)
        notifyP(src, '작업이 이미 끝났거나 파티가 바뀌어서 자재를 치웠어요.', 'error')
        return true
    end

    local pos = GetEntityCoords(ped)
    local gz = tonumber(groundZ) or C.DropPoint.z

    if q.stage == 1 then
        if #(pos - C.DropPoint) > C.Range + 3.0 then return false, '내려놓기 위치에서 내려놓아 주세요.' end
        Carry[src] = nil
        q.inHand = math.max(0, q.inHand - 1)
        q.done1 = q.done1 + 1
        notifyP(src, ('내려놓기 %d/%d'):format(q.done1, C.Quota), 'success', 2500)
        if q.done1 >= C.Quota then
            q.stage = 2
            for _, m in ipairs(membersOf(key)) do
                notifyP(m, '1단계 완료! 내려놓은 자리에서 자재를 가져와 설치하세요.', 'success', 6000)
            end
        end
    else
        local idx = tonumber(spotIdx)
        local spot = idx and C.InstallSpots[idx]
        if not spot or #(pos - vector3(spot.x, spot.y, spot.z)) > C.Range + 3.0 then
            return false, '설치 위치에서 설치해 주세요.'
        end
        Carry[src] = nil
        q.inHand = math.max(0, q.inHand - 1)
        local n = q.spotCount[idx]
        q.spotCount[idx] = n + 1
        local r = math.rad(spot.w)
        local off = (n % 4) * 0.9
        placeProp(q, spot.x + math.cos(r) * off, spot.y + math.sin(r) * off, spot.z, (spot.w + 90.0) % 360.0)
        q.done2 = q.done2 + 1
        notifyP(src, ('설치 %d/%d'):format(q.done2, C.Quota), 'success', 2500)
    end

    local cid = P.PlayerData.citizenid
    q.contrib[cid] = (q.contrib[cid] or 0) + 1
    q.names[cid] = charName(P)

    local finished = q.done1 >= C.Quota and q.done2 >= C.Quota
    -- 설치 직후 바로 올리지 않고, 설정한 시간만큼 기다렸다가 화면을 갱신해요
    CreateThread(function()
        Wait(C.ProgressDelay)
        if not Quotas[key] then return end
        q.shownStage = q.stage
        q.shown1 = q.done1
        q.shown2 = q.done2
        if finished then complete(key) else broadcast(key) end
    end)
    return true
end

QBCore.Functions.CreateCallback('bnd_work:server:cDrop', function(src, cb, spotIdx, groundZ)
    local ok, res, msg = pcall(dropLogic, src, spotIdx, groundZ)
    if not ok then
        print('[bnd_work] cDrop 오류: ' .. tostring(res))
        Carry[src] = nil
        return cb(false, '설치 처리 중 오류가 났어요. 서버 콘솔을 확인하세요.')
    end
    cb(res, msg)
end)

-- F5: 파티장만 메뉴를 열 수 있어요
RegisterNetEvent('bnd_work:server:askEnd', function()
    local src = source
    local key = keyOf(src)
    if not key or not Quotas[key] then return notifyP(src, '진행 중인 노가다가 없어요.', 'error') end
    if not isLeader(src) then return notifyP(src, '파티장만 노가다를 끝낼 수 있어요.', 'error') end
    TriggerClientEvent('bnd_work:client:endMenu', src)
end)

-- 파티장이 "끝내기"를 골랐을 때: 지급 없이 강제 종료
RegisterNetEvent('bnd_work:server:forceEnd', function()
    local src = source
    local key = keyOf(src)
    if not key or not Quotas[key] or not isLeader(src) then return end
    endQuota(key, { '파티장이 노가다를 끝냈어요. 지급은 없어요.', 'primary' })
end)

RegisterNetEvent('bnd_work:server:cancelCarry', function()
    cancelCarry(source)
end)

AddEventHandler('playerDropped', function()
    cancelCarry(source)
    Carry[source] = nil
end)
-- 노가다 하는 중인지 (다른 시민 업무 막기 · main.lua)
function ConstructionActive(src)
    local key = keyOf(src)
    return key ~= nil and Quotas[key] ~= nil
end
