local QBCore = exports['qb-core']:GetCoreObject()

local Crafting = {}   -- [src] = { recipe, at }  만드는 중
local Using = {}      -- [src] = { item, at }    약품 쓰는 중
local Limit = {}      -- [citizenid] = 리미트 오버가 끝나는 시각 (os.time)
local Cool = {}       -- [citizenid] = 리미트 오버를 다시 쓸 수 있는 시각

local function notify(src, m, t, len) TriggerClientEvent('QBCore:Notify', src, m, t or 'primary', len or 6000) end
local function itemInfo(name) return QBCore.Shared.Items and QBCore.Shared.Items[name] end
local function itemLabel(name) local i = itemInfo(name) return i and i.label or name end
local function count(src, item) return tonumber(exports['qb-inventory']:GetItemCount(src, item)) or 0 end
local function box(src, item, kind, n) TriggerClientEvent('qb-inventory:client:ItemBox', src, itemInfo(item), kind, n or 1) end

--------------------------------------------------------------------------------
-- 만들 수 있는 사람: 판도라 연구소 + /pandoraowner 로 정한 갱단
--------------------------------------------------------------------------------
local function gangs()
    local ok, g = pcall(function() return exports['qb-core']:GetShared('Gangs') end)
    return (ok and type(g) == 'table') and g or (QBCore.Shared.Gangs or {})
end
local function ownerGang()
    local g = GetResourceKvpString('owner')
    return g and g ~= '' and g or nil
end
local function canCraft(src)
    local P = QBCore.Functions.GetPlayer(src)
    local g = P and P.PlayerData.gang and P.PlayerData.gang.name
    if not g or g == 'none' then return false end
    return Config.Gangs[g] == true or g == ownerGang()
end
exports('IsPandora', canCraft)

local function atBench(src)
    if Config.Bench.Enabled == false then return false end
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local b = Config.Bench.Coords
    return #(GetEntityCoords(ped) - vector3(b.x, b.y, b.z + 1.0)) <= Config.Bench.ServerDistance
end

local function isDown(src)
    if GetResourceState('bnd_death') ~= 'started' then return false end
    local ok, d = pcall(function() return exports['bnd_death']:IsDown(src) end)
    return ok and d == true
end

local function recipeOf(item)
    for _, r in ipairs(Config.Recipes) do if r.item == item then return r end end
end

-- 막는 이유 (괜찮으면 nil)
local function blocked(src)
    if not canCraft(src) then return '판도라 연구소 조직원만 약품을 만들 수 있어요.' end
    if not atBench(src) then return '작업대 가까이에서 해 주세요.' end
    if isDown(src) then return '지금은 만들 수 없어요.' end
end

--------------------------------------------------------------------------------
-- 제작
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_pandora:server:open', function(src, cb)
    local why = blocked(src)
    if why then return cb(false, why) end
    local list = {}
    for _, r in ipairs(Config.Recipes) do
        local rows = {}
        for _, p in ipairs(r.parts) do
            local have = count(src, p.item)
            rows[#rows + 1] = { label = ('%s %d개'):format(itemLabel(p.item), p.count), ok = have >= p.count, text = ('%d / %d'):format(have, p.count) }
        end
        list[#list + 1] = { id = r.item, title = r.label, meta = ('%d초'):format(r.seconds), desc = r.desc, rows = rows, section = '필요한 재료' }
    end
    cb(true, list)
end)

QBCore.Functions.CreateCallback('bnd_pandora:server:start', function(src, cb, item)
    local r = recipeOf(item)
    if not r then return cb(false, '없는 제작법이에요.') end
    if Crafting[src] then return cb(false, '이미 만들고 있어요.') end
    local why = blocked(src)
    if why then return cb(false, why) end
    for _, p in ipairs(r.parts) do
        if count(src, p.item) < p.count then return cb(false, ('재료가 부족해요: %s'):format(itemLabel(p.item))) end
    end
    Crafting[src] = { recipe = r, at = GetGameTimer() }
    cb(true, r.seconds)
end)

RegisterNetEvent('bnd_pandora:server:finish', function()
    local src = source
    local job = Crafting[src]
    Crafting[src] = nil
    if not job then return end
    local r = job.recipe
    if GetGameTimer() - job.at < r.seconds * 1000 - 500 then return notify(src, '아직 덜 만들어졌어요.', 'error') end
    local why = blocked(src)
    if why then return notify(src, why, 'error') end
    for _, p in ipairs(r.parts) do
        if count(src, p.item) < p.count then return notify(src, ('재료가 부족해요: %s'):format(itemLabel(p.item)), 'error') end
    end

    -- 재료 빼기 (여러 칸에 나뉘어 있어도 되게 하나씩) · 중간에 실패하면 전부 돌려줘요
    local taken = {}
    local function refund()
        for item, n in pairs(taken) do exports['qb-inventory']:AddItem(src, item, n, false, nil, 'bnd_pandora:refund') end
    end
    for _, p in ipairs(r.parts) do
        for _ = 1, p.count do
            if not exports['qb-inventory']:RemoveItem(src, p.item, 1, false, 'bnd_pandora:' .. r.item) then
                refund()
                return notify(src, ('재료가 부족해요: %s'):format(itemLabel(p.item)), 'error')
            end
            taken[p.item] = (taken[p.item] or 0) + 1
        end
    end
    if not exports['qb-inventory']:AddItem(src, r.item, r.count or 1, false, nil, 'bnd_pandora:craft') then
        refund()
        return notify(src, '가방이 꽉 차서 못 받았어요. 재료는 돌려드렸어요.', 'error')
    end
    for item, n in pairs(taken) do box(src, item, 'remove', n) end
    box(src, r.item, 'add', r.count or 1)
    notify(src, ('%s 완성!'):format(r.label), 'success')
end)

RegisterNetEvent('bnd_pandora:server:cancel', function() Crafting[source] = nil end)

--------------------------------------------------------------------------------
-- 약품 쓰기: 가방에서 사용 → 동작 → 서버가 시간을 확인하고 하나 빼고 효과
--------------------------------------------------------------------------------
local Meds = {
    recovery_syringe = function() return Config.Recovery end,
    h_patch = function() return Config.HPatch end,
    limit_over_patch = function() return Config.LimitOver end,
}

-- 리미트 오버를 지금 못 쓰는 이유
local function limitBlocked(cid)
    if Limit[cid] then return '리미트 오버 효과가 이미 돌고 있어요.' end
    local left = (Cool[cid] or 0) - os.time()
    if left > 0 then return ('아직 몸이 버티지 못해요. %d분 뒤에 다시 쓸 수 있어요.'):format(math.ceil(left / 60)) end
end

for item, cfg in pairs(Meds) do
    QBCore.Functions.CreateUseableItem(item, function(src)
        local P = QBCore.Functions.GetPlayer(src)
        if not P or isDown(src) then return end
        local t = Using[src]
        if t and GetGameTimer() - t.at < 8000 then return end
        if item == 'limit_over_patch' then
            local why = limitBlocked(P.PlayerData.citizenid)
            if why then return notify(src, why, 'error') end
        end
        Using[src] = { item = item, at = GetGameTimer() }
        TriggerClientEvent('bnd_pandora:client:use', src, item, cfg().Seconds)
    end)
end

RegisterNetEvent('bnd_pandora:server:useCancel', function() Using[source] = nil end)

RegisterNetEvent('bnd_pandora:server:used', function()
    local src = source
    local u = Using[src]
    Using[src] = nil
    local P = QBCore.Functions.GetPlayer(src)
    if not u or not P or isDown(src) then return end
    if GetGameTimer() - u.at < Meds[u.item]().Seconds * 1000 - 300 then return end
    local cid = P.PlayerData.citizenid
    if u.item == 'limit_over_patch' then
        local why = limitBlocked(cid)
        if why then return notify(src, why, 'error') end
    end
    if not exports['qb-inventory']:RemoveItem(src, u.item, 1, false, 'bnd_pandora:use') then return notify(src, '가방에 없어요.', 'error') end
    box(src, u.item, 'remove')
    if u.item == 'limit_over_patch' then
        local L = Config.LimitOver
        Limit[cid] = os.time() + L.DurationMinutes * 60
        Cool[cid] = os.time() + L.CooldownMinutes * 60
        TriggerClientEvent('bnd_pandora:client:limit', src, true, L.MaxHealth)
        notify(src, ('리미트 오버! %d분 동안 최대 체력이 %d 늘어나요.'):format(L.DurationMinutes, L.MaxHealth), 'success')
    else
        TriggerClientEvent('bnd_pandora:client:heal', src, u.item)
    end
end)

-- 리미트 오버 끝 (시간이 다 됨 · 쓰러짐) → 최대 체력 원래대로 · 스트레스
local function endLimit(src, P)
    local cid = P.PlayerData.citizenid
    if not Limit[cid] then return end
    Limit[cid] = nil
    TriggerClientEvent('bnd_pandora:client:limit', src, false)
    local cur = tonumber(P.PlayerData.metadata and P.PlayerData.metadata.stress) or 0
    local new = math.min(100, cur + Config.LimitOver.Stress)
    P.Functions.SetMetaData('stress', new)
    TriggerClientEvent('hud:client:UpdateStress', src, new)
    notify(src, ('리미트 오버 효과가 끝났어요. 스트레스가 %d 올랐어요.'):format(Config.LimitOver.Stress), 'error')
end

-- 접속해 있는 사람만 끝내요 (나가 있으면 다음 접속 때 이어서)
function LimitTick()
    if not next(Limit) then return end
    for src, P in pairs(QBCore.Functions.GetQBPlayers()) do
        local at = Limit[P.PlayerData.citizenid]
        if at and os.time() >= at then endLimit(src, P) end
    end
end
CreateThread(function()
    while true do Wait(1000) LimitTick() end
end)

AddEventHandler('bnd_death:server:downed', function(s)
    s = tonumber(s)
    local P = s and QBCore.Functions.GetPlayer(s)
    if P then endLimit(s, P) end
end)

AddEventHandler('QBCore:Server:PlayerLoaded', function(P)
    local src, cid = P.PlayerData.source, P.PlayerData.citizenid
    if not Limit[cid] then return end
    SetTimeout(5000, function()
        if Limit[cid] and Limit[cid] > os.time() then TriggerClientEvent('bnd_pandora:client:limit', src, true, Config.LimitOver.MaxHealth) end
    end)
end)

AddEventHandler('playerDropped', function() Crafting[source] = nil Using[source] = nil end)

--------------------------------------------------------------------------------
-- 긴급 소생 팩: PVE 미션(bnd_raid · bnd_smuggle)이 크루가 쓰러졌을 때 불러요
--   가방에 있으면 하나 쓰고 true (미션마다 1번 제한은 부르는 쪽이 지켜요)
--------------------------------------------------------------------------------
exports('UseReviveKit', function(src)
    src = tonumber(src)
    if not src or not QBCore.Functions.GetPlayer(src) or count(src, 'revive_kit') < 1 then return false end
    if not exports['qb-inventory']:RemoveItem(src, 'revive_kit', 1, false, 'bnd_pandora:revive') then return false end
    box(src, 'revive_kit', 'remove')
    return true
end)

--------------------------------------------------------------------------------
-- 관리자
--------------------------------------------------------------------------------
QBCore.Commands.Add('pandorabench', '판도라 약품 작업대를 바라보는 곳 앞 1m 로 옮겨요 (관리자)', {}, false, function(src)
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local r = math.rad(h)
    local v = { x = c.x - math.sin(r) * 1.0, y = c.y + math.cos(r) * 1.0, z = c.z - 1.0, w = (h + 180.0) % 360.0 }
    local ok = GetResourceState('bnd_dev') == 'started'
        and pcall(function() return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), 'Bench.Coords', v) end)
    if not ok then
        return notify(src, ('저장하지 못했어요 (bnd_dev 확인). config.lua 의 Bench.Coords 에 vector4(%.2f, %.2f, %.2f, %.1f) 를 넣어 주세요.'):format(v.x, v.y, v.z, v.w), 'error', 12000)
    end
    notify(src, '판도라 작업대를 이 앞으로 옮겼어요.', 'success')
end, 'admin')

QBCore.Commands.Add('pandoraowner', '판도라를 인수한 갱단 정하기 (관리자)', { { name = '갱단', help = '갱단 이름 (한글 이름 또는 키) · none 이면 없음 · 비우면 지금 주인 보기' } }, false, function(src, args)
    local g = #args > 0 and table.concat(args, ' ') or nil
    local all = gangs()
    if not g then
        local o = ownerGang()
        return notify(src, '판도라를 인수한 갱단: ' .. (o and ((all[o] and all[o].label or o) .. ' (' .. o .. ')') or '없음'), 'primary', 10000)
    end
    if g:lower() == 'none' then
        DeleteResourceKvp('owner')
        return notify(src, '판도라를 인수한 갱단을 없앴어요.', 'success')
    end
    if not all[g] then
        local want = g:gsub('%s', '')
        for k, v in pairs(all) do
            if k ~= 'none' and v.label and v.label:gsub('%s', '') == want then g = k break end
        end
    end
    if not all[g] then return notify(src, '없는 갱단이에요. 이름을 확인해 주세요.', 'error') end
    SetResourceKvp('owner', g)
    notify(src, ('이제 %s 조직원이 판도라 작업대를 쓸 수 있어요.'):format(all[g].label or g), 'success')
end, 'admin')
