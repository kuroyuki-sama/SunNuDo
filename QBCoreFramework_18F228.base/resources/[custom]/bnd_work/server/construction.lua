local QBCore = exports['qb-core']:GetCoreObject()
local C = Config.Construction

-- Quotas[파티 키] = { stage, done1, done2, inHand, spotCount, contrib, names, props, endsAt }
local Quotas = {}
local Carry = {}     -- [src] = 파티 키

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

local function nearDrop(src, r)
    local ped = GetPlayerPed(src)
    return ped ~= 0 and #(GetEntityCoords(ped) - C.DropPoint) <= r
end

local function progressOf(q)
    return (q.done1 + q.done2) / (C.Quota * 2) * 100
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
        stage = q.stage, done1 = q.done1, done2 = q.done2, total = C.Quota,
        pct = math.floor(progressOf(q) * 10 + 0.5) / 10,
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
        if DoesEntityExist(e) then DeleteEntity(e) end
    end
    q.props = {}
end

local function placeProp(q, x, y, z, h)
    local ent = CreateObject(joaat(C.Model), x, y, z, true, true, false)
    if ent and ent ~= 0 then
        SetEntityHeading(ent, h or 0.0)
        q.props[#q.props + 1] = ent
    end
end

local function endQuota(key, msg)
    local q = Quotas[key]
    local members = membersOf(key)
    if q then clearProps(q) end
    Quotas[key] = nil
    for _, id in ipairs(members) do
        TriggerClientEvent('bnd_work:client:quota', id, nil)
        if msg then notifyP(id, msg[1], msg[2], 6000) end
    end
end

local function complete(key)
    local members = membersOf(key)
    local share = math.floor(C.Bonus / math.max(#members, 1))
    for _, id in ipairs(members) do
        local P = QBCore.Functions.GetPlayer(id)
        if P and share > 0 then P.Functions.AddMoney('cash', share, 'bnd-work-construction-bonus') end
    end
    endQuota(key, nil)
    for _, id in ipairs(members) do
        notifyP(id, ('벽체 시공 완료! 보너스 %s을 나눠 받았어요.'):format(won(share)), 'success', 7000)
    end
end

-- 들고 있던 자재 취소 (죽음 · 접속 종료 · 취소)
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

-- 제한 시간 확인 + 패널 갱신 (2초마다)
CreateThread(function()
    while true do
        Wait(2000)
        local now = os.time()
        for key, q in pairs(Quotas) do
            if now >= q.endsAt then
                endQuota(key, { '벽체 시공 제한 시간이 끝났어요. 지급은 없어요.', 'error' })
            else
                broadcast(key)
            end
        end
    end
end)

-- 자재 가져오기: 1단계는 보관소(hub), 2단계는 내려놓은 위치(DropPoint)
QBCore.Functions.CreateCallback('bnd_work:server:cPickup', function(src, cb)
    if Carry[src] then return cb(false, '이미 자재를 들고 있어요.') end
    if not QBCore.Functions.GetPlayer(src) then return cb(false, '자재를 가져올 수 없어요.') end

    local key = keyOf(src)
    local q = Quotas[key]
    if not q then
        if not nearHub(src, 6.0) then return cb(false, '자재 보관소에서 시작해 주세요.') end
        q = {
            stage = 1, done1 = 0, done2 = 0, inHand = 0, spotCount = { 0, 0, 0, 0 },
            contrib = {}, names = {}, props = {}, endsAt = os.time() + C.TimeLimit,
        }
        Quotas[key] = q
    end

    if q.stage == 1 then
        if not nearHub(src, 6.0) then return cb(false, '자재 보관소에서만 가져올 수 있어요.') end
        if q.done1 + q.inHand >= C.Quota then return cb(false, '내려놓을 자재를 모두 가져갔어요.') end
    else
        if not nearDrop(src, 6.0) then return cb(false, '내려놓은 자재 위치에서 가져올 수 있어요.') end
        if q.done2 + q.inHand >= C.Quota then return cb(false, '가져갈 자재가 없어요.') end
    end

    q.inHand = q.inHand + 1
    Carry[src] = key
    cb(true, C.Model)
    broadcast(key)
end)

-- 내려놓기(1단계) 또는 설치(2단계)
QBCore.Functions.CreateCallback('bnd_work:server:cDrop', function(src, cb, spotIdx)
    local key = Carry[src]
    if not key then return cb(false, '들고 있는 자재가 없어요.') end

    local q = Quotas[key]
    local P = QBCore.Functions.GetPlayer(src)
    local ped = GetPlayerPed(src)
    if not q or not P or ped == 0 or key ~= keyOf(src) then
        cancelCarry(src)
        notifyP(src, '이 작업은 이미 끝났거나 파티가 바뀌어서 자재를 치웠어요.', 'error')
        return cb(true)
    end

    local pos = GetEntityCoords(ped)
    local cid = P.PlayerData.citizenid

    if q.stage == 1 then
        if #(pos - C.DropPoint) > C.Range + 3.0 then
            return cb(false, '내려놓기 위치에서 내려놓아 주세요.')
        end
        Carry[src] = nil
        q.inHand = math.max(0, q.inHand - 1)

        local n = q.done1
        placeProp(q, C.DropPoint.x + (n % 4) * 0.8, C.DropPoint.y + math.floor(n / 4) * 0.8, C.DropPoint.z, 0.0)
        q.done1 = q.done1 + 1
        notifyP(src, ('내려놓기 %d/%d'):format(q.done1, C.Quota), 'success', 2500)

        if q.done1 >= C.Quota then
            q.stage = 2
            for _, m in ipairs(membersOf(key)) do
                notifyP(m, '내려놓기 완료! 이제 내려놓은 자리에서 자재를 가져와 설치하세요.', 'success', 6000)
            end
        end
    else
        local idx = tonumber(spotIdx)
        local spot = idx and C.InstallSpots[idx]
        if not spot or #(pos - vector3(spot.x, spot.y, spot.z)) > C.Range + 3.0 then
            return cb(false, '설치 위치에서 설치해 주세요.')
        end
        Carry[src] = nil
        q.inHand = math.max(0, q.inHand - 1)

        local n = q.spotCount[idx]
        q.spotCount[idx] = n + 1
        local r = math.rad(spot.w)
        local off = (n % 4) * 0.9
        placeProp(q, spot.x + math.cos(r) * off, spot.y + math.sin(r) * off, spot.z, spot.w)
        q.done2 = q.done2 + 1
        notifyP(src, ('설치 %d/%d'):format(q.done2, C.Quota), 'success', 2500)
    end

    q.contrib[cid] = (q.contrib[cid] or 0) + 1
    q.names[cid] = charName(P)

    if q.done1 >= C.Quota and q.done2 >= C.Quota then
        complete(key)
    else
        broadcast(key)
    end
    cb(true)
end)

RegisterNetEvent('bnd_work:server:cCancel', function()
    cancelCarry(source)
end)

AddEventHandler('playerDropped', function()
    cancelCarry(source)
    Carry[source] = nil
end)