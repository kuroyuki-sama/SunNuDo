local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local Points = {}
local Pack = {}       -- [src] = { at, product, station }
local Inb = {}        -- [src] = { slots = {idx...}, done = {}, placed, stage, last, nets }
local Cool = {}       -- [citizenid] = 입고 일 다시 할 수 있는 시각

local function notify(src, m, t) TriggerClientEvent('QBCore:Notify', src, m, t or 'primary') end
local function commas(n)
    local s = tostring(math.floor(n))
    local r = s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    if r:sub(1, 1) == ',' then r = r:sub(2) end
    return r
end
local function d2(a, b) local dx, dy = a.x - b.x, a.y - b.y return math.sqrt(dx * dx + dy * dy) end
local function pos(src) return GetEntityCoords(GetPlayerPed(src)) end
local function W(off) return Config.ToWorld(Points.anchor, off) end

local function skill(src, xp)
    local mult = 1.0
    if GetResourceState('bnd_skill') == 'started' then
        pcall(function() mult = exports['bnd_skill']:Multiplier(src, 'parcel') end)
        if xp then pcall(function() exports['bnd_skill']:Add(src, 'parcel', xp) end) end
    end
    return mult
end

--------------------------------------------------------------------------------
-- 위치
--------------------------------------------------------------------------------
local function loadPoints()
    for k, v in pairs(Config.Points) do Points[k] = { x = v.x, y = v.y, z = v.z, w = v.w or 0.0 } end
    local s = GetResourceKvpString('points2')
    if s then
        local ok, t = pcall(json.decode, s)
        if ok and type(t) == 'table' then for k, v in pairs(t) do if Points[k] then Points[k] = v end end end
    end
end

local function sync(t)
    TriggerClientEvent('bnd_logi:client:points', t or -1, Points)
    if not t then TriggerEvent('bnd_logi:server:layoutChanged') end
end

CreateThread(function() loadPoints() sync() end)
RegisterNetEvent('bnd_logi:server:points', function() sync(source) end)

-- 트럭 운송(bnd_trucking)이 쓰는 창고 안 위치
exports('Layout', function()
    if not Points.anchor then return nil end
    return {
        hub = W(Config.Layout.truckHub),
        forklift = W(Config.Layout.forklift),
        dock = W(Config.Layout.dock),
        picks = Config.Slots(Points.anchor, -1),
    }
end)
exports('Points', function() return Points end)

--------------------------------------------------------------------------------
-- 포장 작업
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_logi:server:packStart', function(src, cb, station)
    station = tonumber(station)
    local spot = station and Config.Layout.packers[station]
    if not spot then return cb(false) end
    if Pack[src] then return cb(false, '이미 포장 중이에요.') end
    if d2(pos(src), W(spot)) > 3.0 then return cb(false, '작업대 앞에서 해 주세요.') end
    local product = Config.Pack.Products[math.random(#Config.Pack.Products)]
    Pack[src] = { at = os.time(), product = product, station = station }
    cb(product)
end)

QBCore.Functions.CreateCallback('bnd_logi:server:packDone', function(src, cb)
    local p = Pack[src]
    local P = QBCore.Functions.GetPlayer(src)
    if not p or not P then return cb(false) end
    if d2(pos(src), W(Config.Layout.dispatch)) > 3.5 then return cb(false, '출고대에 올려놓아 주세요.') end
    local need = 0
    for _, s in ipairs(Config.Pack.Steps) do need = need + s[2] end
    if os.time() - p.at < math.floor(need / 1000) then return cb(false, '포장을 끝까지 해 주세요.') end
    Pack[src] = nil
    local mult = skill(src, Config.Pack.XP)
    local pay = math.floor(math.random(Config.Pack.Pay[1], Config.Pack.Pay[2]) * mult / 100) * 100
    P.Functions.AddMoney('bank', pay, 'bnd-logi-pack')
    cb(true, ('%s 출고 완료 +%s원'):format(p.product, commas(pay)))
end)

RegisterNetEvent('bnd_logi:server:packCancel', function() Pack[source] = nil end)

--------------------------------------------------------------------------------
-- 지게차 입고
--------------------------------------------------------------------------------
local function cleanupInb(src)
    local r = Inb[src]
    if not r then return end
    for _, net in pairs(r.nets or {}) do
        local e = NetworkGetEntityFromNetworkId(net)
        if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
    end
    Inb[src] = nil
end

QBCore.Functions.CreateCallback('bnd_logi:server:inStart', function(src, cb)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return cb(false) end
    if Inb[src] then return cb(false, '이미 입고 일을 하고 있어요.') end
    if d2(pos(src), W(Config.Layout.inBoard)) > 3.5 then return cb(false, '입고 담당 앞에서 시작해요.') end
    local cid = P.PlayerData.citizenid
    if Cool[cid] and os.time() < Cool[cid] then return cb(false, ('잠시 쉬었다 할 수 있어요. (%d초)'):format(Cool[cid] - os.time())) end
    local all = {}
    for i = 1, #Config.Layout.shelfY do all[i] = i end
    local pick = {}
    for _ = 1, math.min(Config.Inbound.Count, #all) do pick[#pick + 1] = table.remove(all, math.random(#all)) end
    Inb[src] = { slots = pick, done = {}, placed = 0, stage = 'move', last = 0, nets = {} }
    cb(true, pick)
end)

RegisterNetEvent('bnd_logi:server:inTrack', function(kind, net)
    local r = Inb[source]
    if r and type(kind) == 'string' and tonumber(net) then r.nets[kind] = tonumber(net) end
end)

RegisterNetEvent('bnd_logi:server:inPlace', function(slot)
    local src = source
    local r = Inb[src]
    slot = tonumber(slot)
    if not r or r.stage ~= 'move' or not slot or r.done[slot] then return end
    local ok = false
    for _, s in ipairs(r.slots) do if s == slot then ok = true end end
    if not ok then return end
    local spot = Config.Slots(Points.anchor, 1)[slot]
    if not spot or d2(pos(src), spot) > 6.0 then return end
    if os.time() - r.last < 3 then return end
    r.last = os.time()
    r.done[slot] = true
    r.placed = r.placed + 1
    if r.placed >= #r.slots then r.stage = 'park' end
    TriggerClientEvent('bnd_logi:client:inState', src, r.stage, r.placed, #r.slots)
end)

RegisterNetEvent('bnd_logi:server:inPark', function()
    local src = source
    local r = Inb[src]
    local P = QBCore.Functions.GetPlayer(src)
    if not r or not P or r.stage ~= 'park' then return end
    if d2(pos(src), W(Config.Layout.forklift)) > 6.0 then return notify(src, '지게차 주차 자리에 세워 주세요.', 'error') end
    local mult = skill(src, Config.Inbound.XP)
    local pay = math.floor((Config.Inbound.BasePay + Config.Inbound.PerPallet * r.placed) * mult / 100) * 100
    P.Functions.AddMoney('bank', pay, 'bnd-logi-inbound')
    Cool[P.PlayerData.citizenid] = os.time() + Config.Inbound.Cooldown
    r.nets = {}
    Inb[src] = nil
    notify(src, ('입고 완료! 팔레트 %d개 · %s원'):format(r.placed, commas(pay)), 'success')
    TriggerClientEvent('bnd_logi:client:inState', src, 'done', r.placed, #r.slots)
end)

RegisterNetEvent('bnd_logi:server:inQuit', function()
    local src = source
    if not Inb[src] then return end
    cleanupInb(src)
    TriggerClientEvent('bnd_logi:client:inState', src, 'done', 0, 0)
end)

AddEventHandler('playerDropped', function()
    Pack[source] = nil
    cleanupInb(source)
end)

--------------------------------------------------------------------------------
-- 관리자
--------------------------------------------------------------------------------
local function setPoint(src, key)
    local c = pos(src)
    Points[key] = { x = c.x, y = c.y, z = c.z, w = GetEntityHeading(GetPlayerPed(src)) }
    SetResourceKvp('points2', json.encode(Points))
    sync()
end

QBCore.Commands.Add('logiset', '물류센터 문 위치를 지금 자리로 (관리자)', {
    { name = '이름', help = 'entrance(바깥 문) / inside(안쪽 문)' } }, true, function(src, args)
    local k = tostring(args[1] or '')
    if k ~= 'entrance' and k ~= 'inside' then return notify(src, 'entrance 또는 inside', 'error') end
    setPoint(src, k)
    notify(src, k .. ' 위치를 옮겼어요.', 'success')
end, 'admin')

QBCore.Commands.Add('logianchor', '창고 배치 기준을 지금 자리로 (관리자: 바닥 한가운데에서 긴 쪽을 보고)', {}, false, function(src)
    setPoint(src, 'anchor')
    notify(src, '창고 배치를 지금 자리 기준으로 옮겼어요. (선반 · 작업대 · 지게차 자리)', 'success')
end, 'admin')

QBCore.Commands.Add('logireset', '물류센터 위치를 처음으로 (관리자)', {}, false, function(src)
    DeleteResourceKvp('points2')
    loadPoints()
    sync()
    notify(src, '처음 위치로 돌렸어요.', 'success')
end, 'admin')
