local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local Runs = {}        -- [src] = { stage, dest, start, deadline, level, nets = {} }
local Cool = {}        -- [citizenid] = 다시 시작할 수 있는 시각
local Points = {}
local Dests = {}

-- 단계: hitch(트레일러 연결) → deliver(운송 · 하차) → return(반납)

local function notify(src, msg, t, len) TriggerClientEvent('QBCore:Notify', src, msg, t or 'primary', len or 6000) end

local function commas(n)
    local s = tostring(math.floor(n))
    local r = s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    if r:sub(1, 1) == ',' then r = r:sub(2) end
    return r
end

local function d2(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return math.sqrt(dx * dx + dy * dy)
end

local function pedPos(src) return GetEntityCoords(GetPlayerPed(src)) end

local function skill(src)
    if GetResourceState('bnd_skill') ~= 'started' then return 1, 1.0 end
    local ok, i = pcall(function() return exports['bnd_skill']:Get(src, 'truck') end)
    if not ok or type(i) ~= 'table' then return 1, 1.0 end
    return i.level or 1, 1.0 + (i.bonus or 0)
end

--------------------------------------------------------------------------------
-- 위치 (관리자가 옮긴 건 저장)
--------------------------------------------------------------------------------
local function loadPlaces()
    Points = {}
    for k, v in pairs(Config.Points) do Points[k] = { x = v.x, y = v.y, z = v.z, w = v.w or 0.0 } end
    local saved = GetResourceKvpString('points_v2')
    if saved then
        local ok, t = pcall(json.decode, saved)
        if ok and type(t) == 'table' then for k, v in pairs(t) do if Points[k] then Points[k] = v end end end
    end
    Dests = {}
    for _, d in ipairs(Config.Destinations) do Dests[#Dests + 1] = { name = d.name, c = { x = d.c.x, y = d.c.y, z = d.c.z } } end
    -- 예전 버전이 저장해 둔 배송지(주택가 · 좁은 창고 포함)는 버리고, 관리자가 /truckdest 로 직접 고친 것만 써요
    DeleteResourceKvp('dests')
    local extra = GetResourceKvpString('dests_v2')
    if extra then
        local ok, t = pcall(json.decode, extra)
        if ok and type(t) == 'table' and #t > 0 then Dests = t end
    end
end

local function savePlaces(withDests)
    SetResourceKvp('points_v2', json.encode(Points))
    if withDests then SetResourceKvp('dests_v2', json.encode(Dests)) end
end

local function syncPlaces(target)
    TriggerClientEvent('bnd_truck:client:places', target or -1, Points, Dests)
end

CreateThread(function()
    loadPlaces()
    syncPlaces()
end)

RegisterNetEvent('bnd_truck:server:places', function() syncPlaces(source) end)

--------------------------------------------------------------------------------
-- 진행 상황
--------------------------------------------------------------------------------
local function panel(src)
    local r = Runs[src]
    if not r then return TriggerClientEvent('bnd_truck:client:run', src, nil) end
    TriggerClientEvent('bnd_truck:client:run', src, { stage = r.stage, dest = r.dest, left = r.deadline - os.time(), level = r.level })
end

local function cleanup(src)
    local r = Runs[src]
    if not r then return end
    for _, net in pairs(r.nets or {}) do
        local e = NetworkGetEntityFromNetworkId(net)
        if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
    end
    Runs[src] = nil
end

-- 출고 화면에 보여 줄 정보
QBCore.Functions.CreateCallback('bnd_truck:server:info', function(src, cb)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return cb(nil) end
    local level, mult = skill(src)
    local cid = P.PlayerData.citizenid
    local wait = (Cool[cid] and Cool[cid] > os.time()) and (Cool[cid] - os.time()) or 0
    cb({ working = Runs[src] ~= nil, wait = wait, level = level, bonus = math.floor((mult - 1) * 100 + 0.5), timeLimit = Config.TimeLimit, dests = #Dests })
end)

QBCore.Functions.CreateCallback('bnd_truck:server:start', function(src, cb)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return cb(false) end
    if Runs[src] then return cb(false, '이미 운송 중이에요.') end
    if GetResourceState('bnd_work') == 'started' then
        local why = exports.bnd_work:BlockReason(src, 'trucking')   -- 출근 중 · 너무 지침
        if why then return cb(false, why) end
    end
    if d2(pedPos(src), Points.garage) > 6.0 then return cb(false, '운송업 주차장에서 출고해요.') end
    local cid = P.PlayerData.citizenid
    if Cool[cid] and os.time() < Cool[cid] then return cb(false, ('잠시 쉬었다가 할 수 있어요. (%d초)'):format(Cool[cid] - os.time())) end
    if #Dests == 0 then return cb(false, '배송지가 없어요. 관리자에게 알려 주세요.') end
    local level = skill(src)
    local dest = Dests[math.random(#Dests)]
    Runs[src] = {
        stage = 'hitch', level = level,
        dest = { name = dest.name, x = dest.c.x, y = dest.c.y, z = dest.c.z },
        start = os.time(), deadline = os.time() + Config.TimeLimit, nets = {},
    }
    panel(src)
    cb(true, Runs[src])
end)

RegisterNetEvent('bnd_truck:server:track', function(kind, net)
    local r = Runs[source]
    if r and type(kind) == 'string' and tonumber(net) then r.nets[kind] = tonumber(net) end
end)

RegisterNetEvent('bnd_truck:server:step', function(step, trailerNet)
    local src = source
    local r = Runs[src]
    if not r or step ~= r.stage then return end
    local pos = pedPos(src)
    local now = os.time()
    if step == 'hitch' then
        -- 실제 트레일러가 내 근처에 있으면 OK (트레일러 자리에서 조금 끌고 갔어도 돼요)
        local near = d2(pos, Points.trailer) <= 80.0
        local tn = tonumber(trailerNet)
        if tn then
            local e = NetworkGetEntityFromNetworkId(tn)
            if e and e ~= 0 and DoesEntityExist(e) and d2(pos, GetEntityCoords(e)) <= 30.0 then
                near = true
                r.nets.trailer = tn
            end
        end
        if not near then return notify(src, '트레일러를 연결한 다음 다시 해 주세요.', 'error') end
        r.stage = 'deliver'
    elseif step == 'deliver' then
        if d2(pos, r.dest) > Config.DropRange + 18.0 then return notify(src, '배송지 표시 안에 트레일러를 놓아 주세요.', 'error') end
        -- 너무 빨리 도착하면(순간이동 등) 무시: 직선 거리 / 45 m/s 보다 빨라야 함
        if now - r.start < d2(Points.trailer, r.dest) / 45.0 then return notify(src, '너무 빨리 도착했어요.', 'error') end
        r.stage = 'return'
        r.nets.trailer = nil
    elseif step == 'return' then
        if d2(pos, Points.garage) > 14.0 then return notify(src, '운송업 주차장에 트럭을 세워 주세요.', 'error') end
        local P = QBCore.Functions.GetPlayer(src)
        if not P then return end
        local _, mult = skill(src)
        local dist = d2(Points.trailer, r.dest)
        if Config.SkillPayBonus == false then mult = 1.0 end
        local pay = (Config.BasePay + dist * (Config.PayPerMeter or 0)) * mult
        local late = now > r.deadline
        if late then pay = pay * Config.LatePayRate end
        pay = math.floor(pay / 100) * 100
        P.Functions.AddMoney('bank', pay, 'bnd-truck-run')
        local xp = Config.BaseXP + math.floor(dist / 25)
        if late then xp = math.floor(xp / 2) end
        if GetResourceState('bnd_skill') == 'started' then pcall(function() exports['bnd_skill']:Add(src, 'truck', xp) end) end
        notify(src, ('운송 완료! %s → %s원 (경험치 +%d)%s'):format(r.dest.name, commas(pay), xp, late and ' · 시간 초과로 절반' or ''), 'success', 9000)
        Cool[P.PlayerData.citizenid] = now + Config.Cooldown
        Runs[src] = nil
        TriggerClientEvent('bnd_truck:client:done', src)
        return panel(src)
    end
    panel(src)
end)

RegisterNetEvent('bnd_truck:server:quit', function()
    local src = source
    if not Runs[src] then return end
    cleanup(src)
    local P = QBCore.Functions.GetPlayer(src)
    if P then Cool[P.PlayerData.citizenid] = os.time() + Config.Cooldown end
    notify(src, '트럭 운송을 그만뒀어요.', 'primary')
    TriggerClientEvent('bnd_truck:client:done', src)
    panel(src)
end)

AddEventHandler('playerDropped', function() cleanup(source) end)

--------------------------------------------------------------------------------
-- 관리자: 위치 옮기기
--------------------------------------------------------------------------------
QBCore.Commands.Add('truckset', '트럭 운송 위치를 지금 자리로 (관리자)', {
    { name = '이름', help = 'garage(주차장 · 반납) / truck(트럭 나오는 곳) / trailer(트레일러 자리)' } }, true, function(src, args)
    local key = tostring(args[1] or '')
    if not Points[key] then return notify(src, 'garage / truck / trailer 중 하나를 써 주세요.', 'error') end
    local c = pedPos(src)
    Points[key] = { x = c.x, y = c.y, z = c.z, w = GetEntityHeading(GetPlayerPed(src)) }
    savePlaces()
    syncPlaces()
    notify(src, key .. ' 위치를 옮겼어요.', 'success')
end, 'admin')

QBCore.Commands.Add('truckdest', '배송지 추가 · 지우기 (관리자)', {
    { name = 'add/del', help = 'add 이름 = 지금 자리를 배송지로 / del = 가장 가까운 배송지 지우기' } }, true, function(src, args)
    local c = pedPos(src)
    if args[1] == 'add' then
        local name = table.concat(args, ' ', 2)
        if name == '' then name = '배송지 ' .. (#Dests + 1) end
        Dests[#Dests + 1] = { name = name, c = { x = c.x, y = c.y, z = c.z } }
    elseif args[1] == 'del' then
        local best, bd = nil, 30.0
        for i, d in ipairs(Dests) do local dd = d2(c, d.c) if dd < bd then best, bd = i, dd end end
        if not best then return notify(src, '30m 안에 배송지가 없어요.', 'error') end
        table.remove(Dests, best)
    else
        return notify(src, '/truckdest add 이름  또는  /truckdest del', 'error')
    end
    savePlaces(true)
    syncPlaces()
    notify(src, ('배송지 %d곳'):format(#Dests), 'success')
end, 'admin')

QBCore.Commands.Add('truckreset', '트럭 운송 위치를 처음으로 (관리자)', {}, false, function(src)
    DeleteResourceKvp('points_v2')
    DeleteResourceKvp('dests_v2')
    loadPlaces()
    syncPlaces()
    notify(src, '처음 위치로 돌렸어요.', 'success')
end, 'admin')

exports('IsWorking', function(src) return Runs[src] ~= nil end)


-- 트럭 운송 중에는 일 피로(스트레스)가 쌓여요 (bnd_work 가 계산)
CreateThread(function()
    while true do
        Wait(20000)
        if GetResourceState('bnd_work') == 'started' then
            for src in pairs(Runs) do pcall(function() exports.bnd_work:MarkWorking(src) end) end
        end
    end
end)
