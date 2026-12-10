local QBCore = exports['qb-core']:GetCoreObject()
local launderCooldowns = {}

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local function notify(src, msg, nType, length)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', length or 5000)
end

-- 금액 읽기 쉽게: 1234567 → 1,234,567
local function comma(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    local r = s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    if r:sub(1, 1) == ',' then r = r:sub(2) end
    return r
end

local function started(res) return GetResourceState(res) == 'started' end

--------------------------------------------------------------------------------
-- 자리 (config.lua 의 DefaultPoints · /hideoutpoint 로 바꾸면 bnd_dev 에 저장돼요)
--------------------------------------------------------------------------------
local function points()
    local out = {}
    for key, v in pairs(Config.DefaultPoints) do out[key] = vector4(v.x, v.y, v.z, v.w or 0.0) end
    return out
end

local function near(src, key, dist)
    local pt = Config.DefaultPoints[key]
    if not pt then return false end
    local p = GetEntityCoords(GetPlayerPed(src))
    return #(p - vector3(pt.x, pt.y, pt.z)) <= (dist or Config.NpcDistance)
end

--------------------------------------------------------------------------------
-- 출입 확인: 3등급(악명) · 갱단 소속 · 관리자
--------------------------------------------------------------------------------
local function classOf(Player, src)
    if not started('bnd_underground') then return nil end
    local ok, cls = pcall(function()
        local rep = exports.bnd_underground:GetRep(src)
        return exports.bnd_underground:ClassOf(rep, Player.PlayerData.job and Player.PlayerData.job.name)
    end)
    return ok and tonumber(cls) or nil
end

local function hasGang(Player)
    local g = Player.PlayerData.gang
    return g and g.name and g.name ~= 'none'
end

local function HasHideoutAccess(Player, src)
    if not Player then return false, '플레이어 정보를 찾을 수 없어요.' end
    local cls = classOf(Player, src)
    if cls == Config.RequiredClass then return true, ('%d등급 시민 인증 완료. 게이트가 열려요.'):format(cls) end
    if Config.AllowAnyGangMember and hasGang(Player) then return true, '조직원 인증 완료. 게이트가 열려요.' end
    if Config.AllowAdmin and (QBCore.Functions.HasPermission(src, 'admin') or QBCore.Functions.HasPermission(src, 'god')) then
        return true, '관리자 인증 완료. 게이트가 열려요.'
    end
    if not cls then return false, '신분 등급을 확인할 수 없어요. (bnd_underground 가 꺼져 있어요)' end
    return false, ('출입 거부: %d등급 시민이나 조직원만 들어올 수 있어요. (지금 %d등급)'):format(Config.RequiredClass, cls)
end

--------------------------------------------------------------------------------
-- 검은돈 (bnd_dirtymoney)
--------------------------------------------------------------------------------
local function dirtyOf(src)
    if not started('bnd_dirtymoney') then return 0 end
    local ok, v = pcall(function() return exports.bnd_dirtymoney:GetDirtyMoney(src) end)
    return ok and tonumber(v) or 0
end

local function takeDirty(src, amount, reason)
    if not started('bnd_dirtymoney') then return false end
    local ok, v = pcall(function() return exports.bnd_dirtymoney:RemoveDirtyMoney(src, amount, reason) end)
    return ok and v and true or false
end

--------------------------------------------------------------------------------
-- 화면에 보낼 정보
--------------------------------------------------------------------------------
local function pveSites()
    if not started('bnd_pve') then return {} end
    local ok, list = pcall(function() return exports.bnd_pve:GetSitesStatus() end)
    return ok and type(list) == 'table' and list or {}
end

local function gangRules()
    if not started('bnd_underground') then return nil end
    local ok, r = pcall(function() return exports.bnd_underground:GetGangRules() end)
    return ok and r or nil
end

local function BuildHideoutPayload(Player, src)
    local allowed, reason = HasHideoutAccess(Player, src)
    local PlayerData = Player.PlayerData
    local gang = PlayerData.gang or {}
    local hasG = hasGang(Player)
    local market = {}
    local Items = QBCore.Shared.Items or {}
    for i, it in ipairs(Config.BlackMarketItems) do
        if Items[it.item] then
            market[#market + 1] = { id = i, name = it.name, description = it.description, price = it.price, currency = it.currency }
        end
    end
    return {
        authorized = allowed,
        reason = not allowed and reason or nil,
        cls = classOf(Player, src),
        cash = PlayerData.money['cash'] or 0,
        dirtyMoney = dirtyOf(src),
        gang = {
            label = hasG and gang.label or '무소속',
            rank = hasG and gang.grade and gang.grade.name or '없음',
            isBoss = hasG and (gang.isboss or false) or false,
        },
        gangRules = gangRules(),
        launderConfig = Config.Launder,
        sites = pveSites(),
        marketItems = market,
    }
end

QBCore.Functions.CreateCallback('bnd_hideout:server:GetPoints', function(_, cb)
    cb(points())
end)

-- 게이트: 확인되면 모두에게 열려요
QBCore.Functions.CreateCallback('bnd_hideout:server:CheckAccess', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    local center = Config.DefaultPoints.center
    local p = GetEntityCoords(GetPlayerPed(source))
    if #(p - vector3(center.x, center.y, center.z)) > 25.0 then return cb(false, '게이트에서 너무 멀어요.') end
    local allowed, reason = HasHideoutAccess(Player, source)
    if allowed then TriggerClientEvent('bnd_hideout:client:gateOpen', -1) end
    cb(allowed, reason)
end)

QBCore.Functions.CreateCallback('bnd_hideout:server:GetHideoutData', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb({ authorized = false }) end
    cb(BuildHideoutPayload(Player, source))
end)

local function sync(src)
    local Player = QBCore.Functions.GetPlayer(src)
    if Player then TriggerClientEvent('bnd_hideout:client:SyncData', src, BuildHideoutPayload(Player, src)) end
end

-- 공통 확인: 출입 가능 + 그 NPC 가까이
local function guard(src, key)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil end
    if not near(src, key) then notify(src, '담당자와 너무 멀어요.', 'error') return nil end
    local allowed, reason = HasHideoutAccess(Player, src)
    if not allowed then notify(src, reason, 'error') return nil end
    return Player
end

--------------------------------------------------------------------------------
-- 관리자: /hideoutpoint center | gang | pve | launder | market
--------------------------------------------------------------------------------
local TARGETS = {
    center = '소굴 중심 (울타리 · 게이트 · 소품 기준)',
    gang = '조직 브로커 (한실장)',
    pve = 'PVE 작전관 (강실장)',
    launder = '자금 세탁책 (진사장)',
    market = '암시장 무기상 (장씨)',
}

QBCore.Commands.Add('hideoutpoint', '범죄자 소굴 자리를 지금 자리로 저장 (관리자)', {
    { name = '자리', help = 'center · gang · pve · launder · market' },
}, true, function(source, args)
    local target = tostring(args[1] or ''):lower()
    if not TARGETS[target] then
        return notify(source, '사용법: /hideoutpoint center | gang | pve | launder | market', 'error', 8000)
    end
    local ped = GetPlayerPed(source)
    local c, w = GetEntityCoords(ped), GetEntityHeading(ped)
    local val = { x = c.x, y = c.y, z = c.z, w = w }
    local path = 'DefaultPoints.' .. target
    local ok = started('bnd_dev') and pcall(function() return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), path, val) end)
    if not ok then
        Config.DefaultPoints[target] = vector4(val.x, val.y, val.z, val.w)
        notify(source, '저장은 안 되고 서버를 끌 때까지만 바뀌어요. (bnd_dev 를 켜 주세요)', 'error')
    end
    TriggerClientEvent('bnd_hideout:client:UpdatePoints', -1, points())
    notify(source, ('%s 자리를 지금 자리로 바꿨어요.'):format(TARGETS[target]), 'success')
    print(('[bnd_hideout] %s 님이 %s = %.2f, %.2f, %.2f, %.1f'):format(GetPlayerName(source), path, val.x, val.y, val.z, val.w))
end, 'admin')

--------------------------------------------------------------------------------
-- 1. 갱단 창설 (bnd_underground 규칙 그대로: 평판 조건, 창설 기사)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_hideout:server:CreateGang', function(data)
    local src = source
    if not guard(src, 'gang') then return end
    if not started('bnd_underground') then return notify(src, '지금은 갱단을 만들 수 없어요. (bnd_underground 꺼짐)', 'error') end
    local label = type(data) == 'table' and tostring(data.gangLabel or '') or ''
    pcall(function() exports.bnd_underground:ApplyGang(src, label) end)
    SetTimeout(500, function() sync(src) end)
end)

--------------------------------------------------------------------------------
-- 2. PVE 작전 받기 (bnd_pve 습격 거점)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_hideout:server:StartPveBriefing', function(data)
    local src = source
    if not guard(src, 'pve') then return end
    if not started('bnd_pve') then return notify(src, '지금은 작전이 없어요. (bnd_pve 꺼짐)', 'error') end
    local siteId = type(data) == 'table' and tonumber(data.siteId) or nil
    if not siteId then return end
    local ok, done, err = pcall(function() return exports.bnd_pve:AssignHeistContract(src, siteId) end)
    if not ok then return notify(src, '작전을 받지 못했어요.', 'error') end
    if not done then return notify(src, err or '지금은 그 작전을 받을 수 없어요.', 'error') end
    notify(src, '작전 브리핑을 받았어요. 지도에 표시된 곳으로 가세요.', 'success')
    sync(src)
end)

--------------------------------------------------------------------------------
-- 3. 검은돈 세탁
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_hideout:server:LaunderMoney', function(data)
    local src = source
    local Player = guard(src, 'launder')
    if not Player then return end

    local now = os.time()
    if launderCooldowns[src] and now < launderCooldowns[src] then
        return notify(src, ('%d초 뒤에 다시 세탁할 수 있어요.'):format(launderCooldowns[src] - now), 'error')
    end

    local amount = math.floor(tonumber(type(data) == 'table' and data.amount) or 0)
    local L = Config.Launder
    if amount < L.MinAmount or amount > L.MaxAmount then
        return notify(src, ('세탁은 %s원 ~ %s원까지 할 수 있어요.'):format(comma(L.MinAmount), comma(L.MaxAmount)), 'error')
    end
    if dirtyOf(src) < amount then return notify(src, '검은돈이 모자라요.', 'error') end
    if not takeDirty(src, amount, 'bnd_hideout:launder') then return notify(src, '검은돈을 꺼내지 못했어요.', 'error') end

    local fee = math.floor(amount * (L.FeePercent / 100))
    local clean = amount - fee
    Player.Functions.AddMoney('cash', clean, 'bnd-hideout-launder')
    launderCooldowns[src] = now + L.CooldownSeconds
    notify(src, ('세탁 완료: 검은돈 %s원 → 현금 %s원 (수수료 %d%%)'):format(comma(amount), comma(clean), L.FeePercent), 'success', 7000)
    sync(src)
end)

--------------------------------------------------------------------------------
-- 4. 암시장
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_hideout:server:BuyBlackMarketItem', function(data)
    local src = source
    local Player = guard(src, 'market')
    if not Player then return end

    local it = Config.BlackMarketItems[tonumber(type(data) == 'table' and data.itemId) or 0]
    if not it or not (QBCore.Shared.Items or {})[it.item] then return notify(src, '그런 물건은 없어요.', 'error') end

    if it.currency == 'dirty' then
        if dirtyOf(src) < it.price then return notify(src, '검은돈이 모자라요.', 'error') end
        if not takeDirty(src, it.price, 'bnd_hideout:market') then return notify(src, '결제하지 못했어요.', 'error') end
    else
        if not Player.Functions.RemoveMoney('cash', it.price, 'bnd-hideout-market') then return notify(src, '현금이 모자라요.', 'error') end
    end

    local added = exports['qb-inventory']:AddItem(src, it.item, 1, false, nil, 'bnd_hideout:market')
    if not added then
        -- 가방이 꽉 찼으면 돈을 돌려줘요
        if it.currency == 'dirty' then
            pcall(function() exports.bnd_dirtymoney:AddDirtyMoney(src, it.price, 'bnd_hideout:refund') end)
        else
            Player.Functions.AddMoney('cash', it.price, 'bnd-hideout-refund')
        end
        return notify(src, '가방에 자리가 없어요. 돈은 돌려받았어요.', 'error')
    end
    TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[it.item], 'add')
    notify(src, ('[%s] 1개를 샀어요.'):format(it.name), 'success')
    sync(src)
end)

AddEventHandler('playerDropped', function()
    launderCooldowns[source] = nil
end)
