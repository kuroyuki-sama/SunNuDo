local QBCore = exports['qb-core']:GetCoreObject()
local Cooking = {}   -- [src] = { recipe, startedAt, where, ref }

local function notify(src, msg, kind) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary') end
local function isAdmin(src) return QBCore.Functions.HasPermission(src, 'admin') or QBCore.Functions.HasPermission(src, 'god') or IsPlayerAceAllowed(src, 'command') end
local function coords(src) local ped = GetPlayerPed(src) return ped ~= 0 and GetEntityCoords(ped) or nil end
local function near(a, b, d) return a and b and #(vector3(a.x, a.y, a.z) - vector3(b.x, b.y, b.z)) <= d end

local function recipeById(id)
    for _, r in ipairs(Config.Recipes or {}) do if r.id == id then return r end end
end

local function itemLabel(name)
    local it = QBCore.Shared.Items and QBCore.Shared.Items[name]
    return it and it.label or name
end

local function count(src, item)
    local ok, n = pcall(function() return exports['qb-inventory']:GetItemCount(src, item) end)
    return ok and tonumber(n) or 0
end

-- 다른 모드가 정하는 출입 (예: 카지노 바는 카지노 주인 갱단만) access = { resource, export, deny }
local function accessOk(src, a)
    if not a then return true end
    if GetResourceState(a.resource) ~= 'started' then return false, a.deny end
    local res = exports[a.resource]
    local ok, allowed = pcall(function() return res[a.export](res, src) end)   -- res:Fn(src) 과 같아요
    if ok and allowed then return true end
    return false, a.deny
end

-- 지금 이 사람이 요리할 수 있는 자리인지 (where = 'restaurant' | 'home')
local function atStation(src, where, ref)
    local c = coords(src)
    if not c then return false end
    if where == 'restaurant' then
        local r = Config.Restaurants[tonumber(ref) or 0]
        if not r then return false end
        local okA, why = accessOk(src, r.access)
        if not okA then return false, why or '여기서는 요리할 수 없어요.' end
        if r.price and RestaurantCanCook and not RestaurantCanCook(src, ref) then return false, '이 식당 주인만 요리할 수 있어요.' end
        for _, st in ipairs(r.stations or {}) do
            if near(c, st, Config.ServerDistance) then return true end
        end
        return false
    elseif where == 'home' then
        if GetResourceState('bnd_property') ~= 'started' then return false end
        local okI, pid = pcall(function() return exports.bnd_property:GetInside(src) end)
        if not okI or not pid then return false end
        local okS, spots = pcall(function() return exports.bnd_property:CookSpots(pid) end)
        if not okS or type(spots) ~= 'table' then return false end
        for _, p in ipairs(spots) do
            if near(c, p, Config.ServerDistance) then return true end
        end
        return false
    end
    return false
end

-- 이 자리에서 만들 수 있는 레시피 목록 (재료 개수 포함)
QBCore.Functions.CreateCallback('bnd_cook:server:recipes', function(src, cb, where, ref)
    local okS, why = atStation(src, where, ref)
    if not okS then return cb(false, why or '요리 자리 가까이에서 해 주세요.') end
    local list = {}
    for _, r in ipairs(Config.Recipes or {}) do
        if r.where and r.where[where] then
            local ok, parts = true, {}
            for _, ing in ipairs(r.ingredients or {}) do
                local have = count(src, ing.item)
                if have < (ing.count or 1) then ok = false end
                parts[#parts + 1] = ('%s %d/%d'):format(itemLabel(ing.item), have, ing.count or 1)
            end
            list[#list + 1] = { id = r.id, label = r.label, seconds = r.seconds or 10, can = ok, need = table.concat(parts, ' · ') }
        end
    end
    cb(true, list)
end)

-- 요리 시작 (서버가 시간을 기록해요)
QBCore.Functions.CreateCallback('bnd_cook:server:start', function(src, cb, recipeId, where, ref)
    local r = recipeById(recipeId)
    if not r or not (r.where and r.where[where]) then return cb(false, '없는 레시피예요.') end
    if Cooking[src] then return cb(false, '이미 요리하고 있어요.') end
    local okS, why = atStation(src, where, ref)
    if not okS then return cb(false, why or '요리 자리 가까이에서 해 주세요.') end
    for _, ing in ipairs(r.ingredients or {}) do
        if count(src, ing.item) < (ing.count or 1) then return cb(false, ('재료가 부족해요: %s'):format(itemLabel(ing.item))) end
    end
    Cooking[src] = { recipe = r.id, startedAt = os.time(), where = where, ref = ref }
    cb(true, r.seconds or 10)
end)

-- 요리 끝: 시간 · 자리 · 재료를 다시 보고 재료를 쓰고 요리를 줘요
RegisterNetEvent('bnd_cook:server:finish', function()
    local src = source
    local job = Cooking[src]
    Cooking[src] = nil
    if not job then return end
    local r = recipeById(job.recipe)
    if not r then return end
    if os.time() - job.startedAt < (r.seconds or 10) - 1 then return notify(src, '요리가 아직 덜 됐어요.', 'error') end
    if not atStation(src, job.where, job.ref) then return notify(src, '요리 자리에서 벗어나서 실패했어요.', 'error') end

    local removed = {}
    for _, ing in ipairs(r.ingredients or {}) do
        local ok = exports['qb-inventory']:RemoveItem(src, ing.item, ing.count or 1, false, 'bnd_cook:' .. r.id)
        if not ok then
            for _, back in ipairs(removed) do exports['qb-inventory']:AddItem(src, back.item, back.count, false, nil, 'bnd_cook:refund') end
            return notify(src, ('재료가 부족해요: %s'):format(itemLabel(ing.item)), 'error')
        end
        removed[#removed + 1] = { item = ing.item, count = ing.count or 1 }
    end

    local res = r.result or {}
    local okAdd = res.item and exports['qb-inventory']:AddItem(src, res.item, res.count or 1, false, nil, 'bnd_cook:' .. r.id)
    if not okAdd then
        for _, back in ipairs(removed) do exports['qb-inventory']:AddItem(src, back.item, back.count, false, nil, 'bnd_cook:refund') end
        return notify(src, '가방이 꽉 차서 요리를 못 받았어요. 재료는 돌려드렸어요.', 'error')
    end
    TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[res.item], 'add', res.count or 1)
    notify(src, ('%s 완성!'):format(r.label or itemLabel(res.item)), 'success')
end)

RegisterNetEvent('bnd_cook:server:cancel', function() Cooking[source] = nil end)
AddEventHandler('playerDropped', function() Cooking[source] = nil end)

-- 관리자: 식당 요리 자리 옮기기  /cookpoint 식당번호 자리번호
QBCore.Commands.Add('cookpoint', '식당 요리 자리를 지금 자리로 (관리자)', { { name = '식당', help = '1' }, { name = '자리', help = '1, 2 ...' } }, true, function(source, args)
    local ri, si = tonumber(args[1]), tonumber(args[2])
    local r = ri and Config.Restaurants[ri]
    if not r or not si or si < 1 or si > #(r.stations or {}) + 1 then return notify(source, '/cookpoint 식당번호 자리번호 (자리는 하나 더 늘릴 수도 있어요)', 'error') end
    if r.npc then return notify(source, 'NPC 식당에는 요리 자리가 없어요. NPC 자리는 /cookcounter 로 옮겨요.', 'error') end
    local ped = GetPlayerPed(source)
    local c = GetEntityCoords(ped)
    local v = { x = c.x, y = c.y, z = c.z, w = GetEntityHeading(ped) }
    if GetResourceState('bnd_dev') == 'started' then
        exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), ('Restaurants.%d.stations.%d'):format(ri, si), v)
    else
        r.stations[si] = vector4(v.x, v.y, v.z, v.w)
        TriggerClientEvent('bnd_cook:client:stations', -1, ri, r.stations)
    end
    notify(source, ('%s 요리 자리 %d 번을 옮겼어요.'):format(r.label, si), 'success')
end, 'admin')

--------------------------------------------------------------------------------
-- 조합 요리 (재료 3개 선택) · 설정은 config.lua 의 Config.Ingredients / Combos / Rotten
--------------------------------------------------------------------------------
local function comboKey(list)
    local t = {}
    for i, v in ipairs(list) do t[i] = v end
    table.sort(t)
    return table.concat(t, '+')
end

local function findCombo(key)
    for _, c in ipairs(Config.Combos or {}) do
        if comboKey(c.items) == key then return c end
    end
    return nil
end

-- 고른 재료가 설정에 있는 8종인지, 개수가 맞는지 확인해요
local function validPicks(picks)
    if type(picks) ~= 'table' or #picks ~= (Config.PickCount or 3) then return false end
    local allowed = {}
    for _, ing in ipairs(Config.Ingredients or {}) do allowed[ing.item] = true end
    local need = {}
    for _, name in ipairs(picks) do
        if type(name) ~= 'string' or not allowed[name] then return false end
        need[name] = (need[name] or 0) + 1
        if need[name] > 1 and not Config.AllowDuplicate then return false end
    end
    return true, need
end

local function fridgeId(ri) return ('bnd_fridge_%d'):format(tonumber(ri) or 0) end
local function fridgeData()
    local f = Config.Fridge or {}
    return { label = '냉장고', maxweight = f.maxweight or 2000000, slots = f.slots or 64 }
end
local function fridgeCount(ri, item)
    local id = fridgeId(ri)
    exports['qb-inventory']:CreateInventory(id, fridgeData())
    local inv = exports['qb-inventory']:GetInventory(id)
    local n = 0
    for _, it in pairs(inv and inv.items or {}) do
        if it.name == item then n = n + (it.amount or 0) end
    end
    return n
end

QBCore.Functions.CreateCallback('bnd_cook:server:craftStart', function(src, cb, picks, where, ref)
    if where ~= 'restaurant' then return cb(false, '조합 요리는 음식점 작업대에서만 할 수 있어요.') end
    if Cooking[src] then return cb(false, '이미 요리하고 있어요.') end
    local okS, why = atStation(src, where, ref)
    if not okS then return cb(false, why or '요리 자리 가까이에서 해 주세요.') end
    local r = Config.Restaurants[tonumber(ref) or 0]
    if not r or not r.fridge then return cb(false, '이 식당에는 냉장고가 없어요.') end
    local ok, need = validPicks(picks)
    if not ok then return cb(false, ('재료 %d개를 골라 주세요.'):format(Config.PickCount or 3)) end
    for name, n in pairs(need) do
        if fridgeCount(ref, name) < n then return cb(false, ('냉장고에 재료가 부족해요: %s'):format(itemLabel(name))) end
    end
    Cooking[src] = { craft = picks, startedAt = os.time(), where = where, ref = ref }
    cb(true, Config.CraftSeconds or 8)
end)

RegisterNetEvent('bnd_cook:server:craftFinish', function()
    local src = source
    local job = Cooking[src]
    Cooking[src] = nil
    if not job or not job.craft then return end
    if os.time() - job.startedAt < (Config.CraftSeconds or 8) - 1 then return notify(src, '요리가 아직 덜 됐어요.', 'error') end
    if not atStation(src, job.where, job.ref) then return notify(src, '요리 자리에서 벗어나서 실패했어요.', 'error') end

    local fid = fridgeId(job.ref)
    exports['qb-inventory']:CreateInventory(fid, fridgeData())

    -- 냉장고에서 재료를 빼요 (맞든 틀리든 3개 모두 사라져요)
    local removed = {}
    for _, name in ipairs(job.craft) do
        local ok = exports['qb-inventory']:RemoveItem(fid, name, 1, false, 'bnd_cook:craft')
        if not ok then
            for _, back in ipairs(removed) do exports['qb-inventory']:AddItem(fid, back, 1, false, nil, 'bnd_cook:refund') end
            return notify(src, ('냉장고에 재료가 부족해요: %s'):format(itemLabel(name)), 'error')
        end
        removed[#removed + 1] = name
    end

    local combo = findCombo(comboKey(job.craft))
    local res = combo and combo.result or Config.Rotten
    local okAdd = res and res.item and exports['qb-inventory']:AddItem(src, res.item, res.count or 1, false, nil, 'bnd_cook:craft')
    if not okAdd then
        for _, back in ipairs(removed) do exports['qb-inventory']:AddItem(fid, back, 1, false, nil, 'bnd_cook:refund') end
        return notify(src, '가방이 꽉 차서 요리를 못 받았어요. 재료는 냉장고에 돌려놨어요.', 'error')
    end
    TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[res.item], 'add', res.count or 1)

    if combo then
        notify(src, ('%s 완성!'):format(combo.label or itemLabel(res.item)), 'success')
    else
        notify(src, '재료가 맞지 않아 음식이 썩어 버렸어요...', 'error')
    end

    local xp = combo and (Config.XpSuccess or 12) or (Config.XpFail or 0)
    if job.where == 'restaurant' then xp = math.floor(xp * (1 + (Config.StationXpBonus or 0))) end
    if xp > 0 and GetResourceState('bnd_skill') == 'started' then
        pcall(function() exports['bnd_skill']:Add(src, 'cook', xp) end)
    end
end)

QBCore.Functions.CreateCallback('bnd_cook:server:ingredients', function(src, cb, ref)
    local okS, why = atStation(src, 'restaurant', ref)
    if not okS then return cb(false, why or '작업대 가까이에서 해 주세요.') end
    local r = Config.Restaurants[tonumber(ref) or 0]
    if not r or not r.fridge then return cb(false, '이 식당에는 냉장고가 없어요.') end
    local list = {}
    for _, ing in ipairs(Config.Ingredients or {}) do
        list[#list + 1] = { item = ing.item, label = ing.label, count = fridgeCount(ref, ing.item) }
    end
    cb(true, list)
end)

-- 재료 NPC에게서 재료 사기 (1개 또는 10개)
RegisterNetEvent('bnd_cook:server:ingBuy', function(item, n)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    n = tonumber(n)
    local S = Config.IngredientShop
    if not P or not S or not n or (n ~= 1 and n ~= 10) then return end

    local price
    for _, it in ipairs(S.items) do if it.item == item then price = it.price end end
    if not price then return end

    local ped, p = GetPlayerPed(src), S.npc.pos
    if ped == 0 or #(GetEntityCoords(ped) - vector3(p.x, p.y, p.z)) > 6.0 then return end

    local ok, can = pcall(function() return exports['qb-inventory']:CanAddItem(src, item, n) end)
    if not ok or not can then return notify(src, '가방이 꽉 찼어요.', 'error') end

    local total = price * n
    local method = (P.PlayerData.money.cash or 0) >= total and 'cash' or ((P.PlayerData.money.bank or 0) >= total and 'bank' or nil)
    if not method then return notify(src, '돈이 부족해요.', 'error') end
    if not P.Functions.RemoveMoney(method, total, 'bnd-cook-ingredient') then return notify(src, '돈을 낼 수 없어요.', 'error') end

    local okAdd = exports['qb-inventory']:AddItem(src, item, n, false, false, 'bnd-cook-ingredient')
    if not okAdd then
        P.Functions.AddMoney(method, total, 'bnd-cook-ingredient-refund')
        return notify(src, '재료를 받지 못했어요. 돈은 돌려드렸어요.', 'error')
    end
    TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[item], 'add', n)
    notify(src, ('%s %d개를 샀어요. (%d원)'):format(itemLabel(item), n, total), 'success')
end)