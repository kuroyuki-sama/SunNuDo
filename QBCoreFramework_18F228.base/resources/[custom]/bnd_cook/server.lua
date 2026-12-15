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
