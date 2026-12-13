local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands', 'Shared' })

local function notify(src, msg, kind) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', 6000) end
local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end

local function isAdmin(src)
    return QBCore.Functions.HasPermission(src, 'admin') or QBCore.Functions.HasPermission(src, 'god') or IsPlayerAceAllowed(src, 'command')
end

--------------------------------------------------------------------------------
-- 파는 차 목록 (서버가 정해요: 값 · 모델은 언제나 서버 기준)
--------------------------------------------------------------------------------
local Catalog, ByModel = nil, {}

local function sold(shop)
    local want = {}
    for _, s in ipairs(Config.Shops) do want[s] = true end
    if type(shop) == 'table' then
        for _, s in ipairs(shop) do if want[s] then return true end end
        return false
    end
    return want[shop] == true
end

local function buildCatalog()
    local cats, order = {}, {}
    ByModel = {}
    local shared = QBCore.Shared.Vehicles or (exports['qb-core']:GetCoreObject({ 'Shared' }).Shared or {}).Vehicles or {}
    for model, v in pairs(shared) do
        local cat = v.category or 'etc'
        if sold(v.shop) and not Config.HideCategories[cat] and (tonumber(v.price) or 0) > 0 and (v.type == nil or v.type == 'automobile' or v.type == 'bike') then
            local item = { model = model, name = v.name or model, brand = v.brand or '', price = math.floor(tonumber(v.price)), cat = cat }
            if not cats[cat] then cats[cat] = {} order[#order + 1] = cat end
            cats[cat][#cats[cat] + 1] = item
            ByModel[model] = item
        end
    end
    table.sort(order, function(a, b) return (Config.CategoryNames[a] or a) < (Config.CategoryNames[b] or b) end)
    local list = {}
    for _, c in ipairs(order) do
        table.sort(cats[c], function(a, b) if a.price ~= b.price then return a.price < b.price end return a.name < b.name end)
        list[#list + 1] = { id = c, label = Config.CategoryNames[c] or c, cars = cats[c] }
    end
    Catalog = list
end

QBCore.Functions.CreateCallback('bnd_dealer:server:catalog', function(_, cb)
    if not Catalog then buildCatalog() end
    cb(Catalog)
end)

--------------------------------------------------------------------------------
-- 차 사기: 딜러 옆인지 · 돈 · 번호판 · 공영 주차장으로
--------------------------------------------------------------------------------
local LETTERS = 'ABCDEFGHJKLMNPRSTUVWXYZ'
local function letter() local n = math.random(#LETTERS) return LETTERS:sub(n, n) end

-- 번호판 8자: 숫자 1 · 글자 2 · 숫자 3 · 글자 2 (qb 기본과 같은 모양), 겹치면 다시
local function randomPlate()
    for _ = 1, 30 do
        local p = ('%d%s%s%03d%s%s'):format(math.random(1, 9), letter(), letter(), math.random(0, 999), letter(), letter())
        if not MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE plate = ?', { p }) then return p end
    end
    return nil
end

local Busy = {}
RegisterNetEvent('bnd_dealer:server:buy', function(dealerId, model)
    local src = source
    if Busy[src] then return end
    Busy[src] = true
    local ok, err = pcall(function()
        local d = Config.Dealers[tostring(dealerId or '')]
        if not d then return end
        if #(GetEntityCoords(GetPlayerPed(src)) - vector3(d.pos.x, d.pos.y, d.pos.z)) > 8.0 then return notify(src, '딜러 옆에서만 살 수 있어요.', 'error') end
        if not Catalog then buildCatalog() end
        local car = ByModel[tostring(model or '')]
        if not car then return notify(src, '파는 차가 아니에요.', 'error') end
        local P = QBCore.Functions.GetPlayer(src)
        if not P then return end
        local pay
        if (P.PlayerData.money[Config.MoneyType] or 0) >= car.price then pay = Config.MoneyType
        elseif (P.PlayerData.money.cash or 0) >= car.price then pay = 'cash'
        else return notify(src, ('돈이 모자라요. (%s 필요)'):format(won(car.price)), 'error') end
        local plate = randomPlate()
        if not plate then return notify(src, '번호판을 만들지 못했어요. 다시 해 주세요.', 'error') end
        if not P.Functions.RemoveMoney(pay, car.price, 'bnd-dealer-' .. car.model) then return notify(src, '결제하지 못했어요.', 'error') end
        MySQL.insert.await('INSERT INTO player_vehicles (license, citizenid, vehicle, hash, mods, plate, garage, state) VALUES (?, ?, ?, ?, ?, ?, ?, ?)', {
            P.PlayerData.license, P.PlayerData.citizenid, car.model, tostring(joaat(car.model)), '{}', plate, d.garage, 1,
        })
        print(('[bnd_dealer] %s(%s) 가 %s 를 %s 에 샀어요 · %s → %s'):format(GetPlayerName(src) or src, P.PlayerData.citizenid, car.model, won(car.price), plate, d.garage))
        notify(src, ('%s %s 을(를) 샀어요! 번호판 %s · %s에서 꺼내 타세요.'):format(car.brand, car.name, plate, d.garageName), 'success')
    end)
    if not ok then print('^1[bnd_dealer] ' .. tostring(err) .. '^7') notify(src, '오류가 났어요. 잠시 후 다시 해 주세요.', 'error') end
    Busy[src] = nil
end)

--------------------------------------------------------------------------------
-- 관리자: 딜러 자리 저장  /dealerpoint south|north
--------------------------------------------------------------------------------
QBCore.Commands.Add('dealerpoint', '차량 판매소 딜러 자리를 내 위치로 저장 (관리자)', {
    { name = '판매소', help = 'south (남부) · north (북부)' },
}, false, function(src, args)
    local id = tostring(args[1] or '')
    local d = Config.Dealers[id]
    if not d then return notify(src, '예: /dealerpoint south · /dealerpoint north', 'primary') end
    local ped = GetPlayerPed(src)
    local p, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local val = { x = p.x, y = p.y, z = p.z, w = h }
    local ok = GetResourceState('bnd_dev') == 'started' and pcall(function() return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), ('Dealers.%s.pos'):format(id), val) end)
    if not ok then
        d.pos = vector4(p.x, p.y, p.z, h)
        TriggerClientEvent('bnd_dealer:client:moved', -1, id, d.pos)
        return notify(src, ('%s 자리를 바꿨어요. (bnd_dev 가 꺼져 있어서 재시작하면 돌아가요)'):format(d.name), 'primary')
    end
    notify(src, ('%s 딜러 자리를 저장했어요. 딜러는 내가 바라보는 방향을 봐요.'):format(d.name), 'success')
end, 'admin')

AddEventHandler('playerDropped', function() Busy[source] = nil end)
