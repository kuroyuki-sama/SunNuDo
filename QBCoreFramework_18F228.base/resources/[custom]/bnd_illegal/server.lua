local QBCore = exports['qb-core']:GetCoreObject()

local Owners = {}   -- [사업체 id] = { gang = 갱 이름, label = 갱단 이름, by = 인수한 사람, at = 시각 }
do
    local raw = GetResourceKvpString('owners')
    local ok, t = pcall(function() return raw and json.decode(raw) end)
    if ok and type(t) == 'table' then Owners = t end
end
local function save() SetResourceKvp('owners', json.encode(Owners)) end

local function notify(src, m, t, len) TriggerClientEvent('QBCore:Notify', src, m, t or 'primary', len or 7000) end
local function commas(n) return (tostring(math.floor(n)):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')) end
local function gangs()
    local ok, g = pcall(function() return exports['qb-core']:GetShared('Gangs') end)
    return (ok and type(g) == 'table') and g or (QBCore.Shared.Gangs or {})
end
local function bizOf(id)
    for _, b in ipairs(Config.Businesses) do if b.id == id then return b end end
end

-- 지금 주인 (해체된 갱단이면 주인 없음으로 쳐요)
--   지우지는 않아요: 서버가 켜질 때 갱단이 아직 등록되기 전일 수 있어요
local function ownerOf(id)
    local o = Owners[id]
    return o and gangs()[o.gang] and o or nil
end
local function ownedBy(gang)
    for _, b in ipairs(Config.Businesses) do
        local o = ownerOf(b.id)
        if o and o.gang == gang then return b end
    end
end
local function gangOf(P)
    local g = P and P.PlayerData.gang
    return g and g.name and g.name ~= 'none' and g or nil
end

exports('OwnerOf', function(id) local o = ownerOf(id) return o and o.gang or nil end)
exports('OwnerLabel', function(id) local o = ownerOf(id) return o and (gangs()[o.gang].label or o.label) or nil end)
exports('BusinessOfGang', function(gang) local b = ownedBy(gang) return b and b.id or nil end)

local function nearNpc(src)
    local ok, near = pcall(function() return exports.bnd_underground:NearBroker(src, { 'gang' }) end)
    return ok and near == true
end
local function repOf(src)
    local ok, r = pcall(function() return exports.bnd_underground:GetRep(src) end)
    return ok and tonumber(r) or 0
end

-- 인수 조건 (창에 보여 주는 줄 · 서버 확인에 같이 써요)
local function conditions(src, P, b)
    local g = gangOf(P)
    local mine = g and ownedBy(g.name)
    local o = ownerOf(b.id)
    local rep = repOf(src)
    local money = P.PlayerData.money[Config.PayWith] or 0
    return {
        { label = '갱단 소속', ok = g ~= nil, text = g and (g.label or g.name) or '소속 없음' },
        { label = ('내 평판 %d 이하 (극악)'):format(Config.MaxRep), ok = rep <= Config.MaxRep, text = ('지금 %d'):format(rep) },
        { label = '갱단이 가진 불법 사업체 없음', ok = not mine, text = mine and mine.name or '없음' },
        { label = '다른 갱단이 인수하지 않음', ok = not o, text = o and (gangs()[o.gang].label or o.label) or '주인 없음' },
        { label = ('인수 비용 %s %s원'):format(Config.PayWith == 'bank' and '통장' or '현금', commas(b.cost)), ok = money >= b.cost, text = ('보유 %s원'):format(commas(money)) },
    }
end

local function snapshot(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return nil end
    local g = gangOf(P)
    local list = {}
    for _, b in ipairs(Config.Businesses) do
        local o = ownerOf(b.id)
        local rows, can = {}, b.ready == true
        if b.ready then
            rows = conditions(src, P, b)
            for _, r in ipairs(rows) do can = can and r.ok end
        end
        local items = {}
        for _, i in ipairs(b.items or {}) do
            local d = QBCore.Shared.Items[i]
            items[#items + 1] = { id = i, label = d and d.label or i }
        end
        list[#list + 1] = {
            id = b.id, icon = b.icon, name = b.name, desc = b.desc, ready = b.ready == true, cost = b.cost, perks = b.perks or {}, items = items,
            owner = o and (gangs()[o.gang].label or o.label) or nil,
            mine = o ~= nil and g ~= nil and o.gang == g.name, rows = rows, can = can,
        }
    end
    return { list = list, gang = g and (g.label or g.name) or nil, boss = g ~= nil and g.isboss == true, rep = repOf(src),
        money = P.PlayerData.money[Config.PayWith] or 0, payWith = Config.PayWith == 'bank' and '통장' or '현금' }
end

QBCore.Functions.CreateCallback('bnd_illegal:server:open', function(src, cb)
    if not nearNpc(src) then return cb(nil) end
    cb(snapshot(src))
end)

local function tellGang(gang, msg, kind)
    for s, P in pairs(QBCore.Functions.GetQBPlayers()) do
        if P.PlayerData.gang and P.PlayerData.gang.name == gang then notify(s, msg, kind, 10000) end
    end
end
local function nameOf(P)
    local c = P.PlayerData.charinfo or {}
    return (c.lastname or '') .. (c.firstname or '')
end

-- 인수
QBCore.Functions.CreateCallback('bnd_illegal:server:buy', function(src, cb, id)
    local P, b = QBCore.Functions.GetPlayer(src), bizOf(id)
    if not P or not b or not b.ready then return cb({ ok = false, error = '아직 인수할 수 없는 사업체예요.' }) end
    if not nearNpc(src) then return cb({ ok = false, error = '브로커 가까이에서 해 주세요.' }) end
    for _, r in ipairs(conditions(src, P, b)) do
        if not r.ok then return cb({ ok = false, error = ('조건이 부족해요: %s'):format(r.label), data = snapshot(src) }) end
    end
    if b.cost > 0 and not P.Functions.RemoveMoney(Config.PayWith, b.cost, 'bnd-illegal-buy') then
        return cb({ ok = false, error = '돈이 부족해요.', data = snapshot(src) })
    end
    local g = gangOf(P)
    Owners[b.id] = { gang = g.name, label = g.label or g.name, by = nameOf(P), at = os.time() }
    save()
    print(('^2[bnd_illegal] 인수: %s → %s (%s)^7'):format(b.name, g.label or g.name, nameOf(P)))
    tellGang(g.name, ('%s 님이 %s을(를) 인수했어요!'):format(nameOf(P), b.name), 'success')
    cb({ ok = true, data = snapshot(src) })
end)

-- 포기 (보스만 · 돈은 돌려주지 않아요)
QBCore.Functions.CreateCallback('bnd_illegal:server:drop', function(src, cb, id)
    local P, b = QBCore.Functions.GetPlayer(src), bizOf(id)
    local g, o = gangOf(P), b and ownerOf(id)
    if not g or not o or o.gang ~= g.name then return cb({ ok = false, error = '우리 갱단의 사업체가 아니에요.' }) end
    if not g.isboss then return cb({ ok = false, error = '갱단 보스만 포기할 수 있어요.' }) end
    if not nearNpc(src) then return cb({ ok = false, error = '브로커 가까이에서 해 주세요.' }) end
    Owners[id] = nil
    save()
    print(('^3[bnd_illegal] 포기: %s ← %s (%s)^7'):format(b.name, g.label or g.name, nameOf(P)))
    tellGang(g.name, ('%s을(를) 포기했어요.'):format(b.name), 'error')
    cb({ ok = true, data = snapshot(src) })
end)

--------------------------------------------------------------------------------
-- 관리자: 주인 바로 정하기
--------------------------------------------------------------------------------
QBCore.Commands.Add('illegalowner', '불법 사업체 주인 갱단 정하기 (관리자)', { { name = '사업체', help = '사업체 이름 또는 id (예: pandora) · 비우면 지금 주인 모두 보기' }, { name = '갱단', help = '갱단 이름 또는 키 · none 이면 주인 없음' } }, false, function(src, args)
    if #args == 0 then
        local l = {}
        for _, b in ipairs(Config.Businesses) do
            local o = ownerOf(b.id)
            l[#l + 1] = ('%s(%s): %s'):format(b.name, b.id, o and (gangs()[o.gang].label or o.label) or '없음')
        end
        return notify(src, table.concat(l, ' · '), 'primary', 15000)
    end
    local b = bizOf(args[1])
    for _, x in ipairs(Config.Businesses) do if x.name:gsub('%s', '') == args[1] then b = x end end
    if not b then return notify(src, '없는 사업체예요. /illegalowner 만 치면 목록이 나와요.', 'error') end
    local want = table.concat(args, ' ', 2)
    if want == '' then
        local o = ownerOf(b.id)
        return notify(src, ('%s 주인: %s'):format(b.name, o and (gangs()[o.gang].label or o.label) or '없음'))
    end
    if want:lower() == 'none' then
        Owners[b.id] = nil
        save()
        return notify(src, ('%s 주인을 없앴어요.'):format(b.name), 'success')
    end
    local all, key = gangs(), nil
    local flat = want:gsub('%s', '')
    for k, v in pairs(all) do
        if k ~= 'none' and (k == want or (v.label and v.label:gsub('%s', '') == flat)) then key = k break end
    end
    if not key then return notify(src, '없는 갱단이에요. 이름을 확인해 주세요.', 'error') end
    local has = ownedBy(key)
    if has and has.id ~= b.id then return notify(src, ('이 갱단은 이미 %s을(를) 가지고 있어요. (갱단마다 하나)'):format(has.name), 'error') end
    Owners[b.id] = { gang = key, label = all[key].label or key, by = '관리자', at = os.time() }
    save()
    notify(src, ('%s 주인을 %s(으)로 정했어요.'):format(b.name, all[key].label or key), 'success')
end, 'admin')
