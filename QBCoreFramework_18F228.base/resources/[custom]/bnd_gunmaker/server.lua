local QBCore = exports['qb-core']:GetCoreObject()

local Crafting = {}   -- [src] = { recipe, at }  만드는 중

local function notify(src, m, t, len) TriggerClientEvent('QBCore:Notify', src, m, t or 'primary', len or 6000) end
local function itemInfo(name) return QBCore.Shared.Items and QBCore.Shared.Items[name] end
local function itemLabel(name) local i = itemInfo(name) return i and i.label or name end
local function count(src, item) return tonumber(exports['qb-inventory']:GetItemCount(src, item)) or 0 end
local function box(src, item, kind, n) TriggerClientEvent('qb-inventory:client:ItemBox', src, itemInfo(item), kind, n or 1) end

-- 불법 총기 제작소를 인수한 갱단 조직원인지 (bnd_illegal)
local function canCraft(src)
    local P = QBCore.Functions.GetPlayer(src)
    local g = P and P.PlayerData.gang and P.PlayerData.gang.name
    if not g or g == 'none' or GetResourceState('bnd_illegal') ~= 'started' then return false end
    local ok, owner = pcall(function() return exports['bnd_illegal']:OwnerOf(Config.Business) end)
    return ok and owner == g
end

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
    if not canCraft(src) then return '불법 총기 제작소를 인수한 갱단만 쓸 수 있어요.' end
    if not atBench(src) then return '제작대 가까이에서 해 주세요.' end
    if isDown(src) then return '지금은 만들 수 없어요.' end
end

--------------------------------------------------------------------------------
-- 제작
--------------------------------------------------------------------------------
local function snapshot(src)
    local list = {}
    for _, r in ipairs(Config.Recipes) do
        local rows, can = {}, true
        for _, p in ipairs(r.parts) do
            local have = count(src, p.item)
            can = can and have >= p.count
            rows[#rows + 1] = { item = p.item, label = itemLabel(p.item), have = have, need = p.count }
        end
        list[#list + 1] = { id = r.item, kind = r.kind, label = r.label, desc = r.desc, seconds = r.seconds, rows = rows, can = can }
    end
    return list
end
QBCore.Functions.CreateCallback('bnd_gunmaker:server:open', function(src, cb)
    local why = blocked(src)
    if why then return cb(false, why) end
    cb(true, snapshot(src))
end)

QBCore.Functions.CreateCallback('bnd_gunmaker:server:start', function(src, cb, item)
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

RegisterNetEvent('bnd_gunmaker:server:finish', function()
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
        for item, n in pairs(taken) do exports['qb-inventory']:AddItem(src, item, n, false, nil, 'bnd_gunmaker:refund') end
    end
    for _, p in ipairs(r.parts) do
        for _ = 1, p.count do
            if not exports['qb-inventory']:RemoveItem(src, p.item, 1, false, 'bnd_gunmaker:' .. r.item) then
                refund()
                return notify(src, ('재료가 부족해요: %s'):format(itemLabel(p.item)), 'error')
            end
            taken[p.item] = (taken[p.item] or 0) + 1
        end
    end
    if not exports['qb-inventory']:AddItem(src, r.item, r.count or 1, false, nil, 'bnd_gunmaker:craft') then
        refund()
        return notify(src, '가방이 꽉 차서 못 받았어요. 재료는 돌려드렸어요.', 'error')
    end
    for item, n in pairs(taken) do box(src, item, 'remove', n) end
    box(src, r.item, 'add', r.count or 1)
    notify(src, ('%s 완성!'):format(r.label), 'success')
    print(('[bnd_gunmaker] %s 님이 %s 제작'):format(GetPlayerName(src) or src, r.item))
end)

RegisterNetEvent('bnd_gunmaker:server:cancel', function() Crafting[source] = nil end)

AddEventHandler('playerDropped', function() Crafting[source] = nil end)

QBCore.Commands.Add('gunbench', '불법 총기 제작대를 바라보는 곳 앞 1m 로 옮겨요 (관리자)', {}, false, function(src)
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local r = math.rad(h)
    local v = { x = c.x - math.sin(r) * 1.0, y = c.y + math.cos(r) * 1.0, z = c.z - 1.0, w = (h + 180.0) % 360.0 }
    local ok = GetResourceState('bnd_dev') == 'started'
        and pcall(function() return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), 'Bench.Coords', v) end)
    if not ok then
        return notify(src, ('저장하지 못했어요 (bnd_dev 확인). config.lua 의 Bench.Coords 에 vector4(%.2f, %.2f, %.2f, %.1f) 를 넣어 주세요.'):format(v.x, v.y, v.z, v.w), 'error', 12000)
    end
    notify(src, '총기 제작대를 이 앞으로 옮겼어요.', 'success')
end, 'admin')
