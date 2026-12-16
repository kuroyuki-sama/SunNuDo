-- 선누도 사업체 (합법적인 사업체 그룹)
--   소속 · 계급 · 공용 계좌 · 인사는 bnd_group (키 'biz:'..사업장 id, metadata.business)
--   여기서는 사업장 인수 · 매물 표시만 해요
local QBCore = exports['qb-core']:GetCoreObject()

local function notify(src, msg, kind, ms) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', ms or 6000) end
local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end
local function slotOf(id) for _, b in ipairs(Config.Businesses) do if b.id == id then return b end end end
local function groupReady() return GetResourceState('bnd_group') == 'started' end
local function infoOf(id)
    if not groupReady() then return nil end
    local ok, r = pcall(function() return exports.bnd_group:BusinessInfo(id) end)
    return ok and r or nil
end

-- 매물 상태 (주인 있는 사업장은 인수 불가)
local function states()
    local out = {}
    for _, b in ipairs(Config.Businesses) do
        local info = infoOf(b.id)
        out[b.id] = info and { owned = true, label = info.label, count = info.count } or { owned = false }
    end
    return out
end
local function broadcast() TriggerClientEvent('bnd_business:client:states', -1, states()) end
QBCore.Functions.CreateCallback('bnd_business:server:states', function(_, cb) cb(states()) end)

-- 인수 창에 보여 줄 조건
QBCore.Functions.CreateCallback('bnd_business:server:check', function(src, cb, id)
    local P = QBCore.Functions.GetPlayer(src)
    local b = slotOf(id)
    if not P or not b then return cb(nil) end
    local money = (P.PlayerData.money.cash or 0) + (P.PlayerData.money.bank or 0)
    local mine = P.PlayerData.metadata and P.PlayerData.metadata.business
    cb({
        cost = Config.BusinessCost, label = b.label,
        rows = {
            { label = '아직 주인이 없는 사업장', ok = infoOf(id) == nil, text = infoOf(id) and '주인 있음' or nil },
            { label = '다니는 사업체 없음', ok = not (mine and mine ~= ''), text = (mine and mine ~= '') and '먼저 퇴사' or nil },
            { label = ('인수 비용 %s (현금 + 계좌)'):format(won(Config.BusinessCost)), ok = money >= Config.BusinessCost, text = money < Config.BusinessCost and '돈 부족' or nil },
        },
        nameMin = Config.NameMin, nameMax = Config.NameMax,
    })
end)

RegisterNetEvent('bnd_business:server:buy', function(id, name)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local b = slotOf(id)
    if not P or not b then return end
    if not groupReady() then return notify(src, '사업체 그룹 모드(bnd_group)가 꺼져 있어요.', 'error') end
    local hub = vector3(b.hub.x, b.hub.y, b.hub.z)
    if #(GetEntityCoords(GetPlayerPed(src)) - hub) > 6.0 then return end
    if infoOf(id) then return notify(src, '이미 주인이 있는 사업장이에요.', 'error') end
    name = tostring(name or ''):gsub('[%c<>]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    if name == '' then name = b.label end
    local len = utf8 and utf8.len(name) or #name
    if (len or 0) < Config.NameMin or (len or 0) > Config.NameMax then return notify(src, ('사업체 이름은 %d~%d글자예요.'):format(Config.NameMin, Config.NameMax), 'error') end
    -- 돈 (현금 → 계좌 순서로)
    local need = Config.BusinessCost
    local money = P.PlayerData.money
    if (money.cash or 0) + (money.bank or 0) < need then return notify(src, ('인수 비용 %s 이 모자라요.'):format(won(need)), 'error') end
    local paid = {}
    for _, acc in ipairs(Config.PayFrom) do
        if need <= 0 then break end
        local take = math.min(need, P.PlayerData.money[acc] or 0)
        if take > 0 and P.Functions.RemoveMoney(acc, take, 'bnd-business-buy') then paid[#paid + 1] = { acc, take } need = need - take end
    end
    if need > 0 then
        for _, p in ipairs(paid) do P.Functions.AddMoney(p[1], p[2], 'bnd-business-refund') end
        return notify(src, '돈을 내지 못했어요.', 'error')
    end
    local ok, err = exports.bnd_group:CreateBusiness(src, id, name)
    if not ok then
        for _, p in ipairs(paid) do P.Functions.AddMoney(p[1], p[2], 'bnd-business-refund') end
        return notify(src, err or '사업체를 만들지 못했어요.', 'error')
    end
    notify(src, ('%s 을(를) 인수했어요! 이제 사장이에요. 휴대폰 [사업체] 앱에서 직원을 고용하세요.'):format(name), 'success', 10000)
    broadcast()
end)

-- 폐업 (bnd_group 이 알려줘요) → 다시 매물
AddEventHandler('bnd_group:server:businessClosed', function() broadcast() end)
AddEventHandler('onResourceStart', function(r) if r == GetCurrentResourceName() then SetTimeout(3000, broadcast) end end)

-- (예전 명령어) /bizquit : 사장은 폐업 · 직원은 퇴사 → 이제는 휴대폰 [사업체] 앱에서 해요
RegisterCommand('bizquit', function(src)
    if src <= 0 then return end
    notify(src, '퇴사 · 폐업은 휴대폰 [사업체] 앱 → 내 정보 · 관리자 에서 할 수 있어요.', 'primary', 8000)
end, false)
