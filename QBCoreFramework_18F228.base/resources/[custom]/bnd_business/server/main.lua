-- 선누도 사업체 (합법적인 사업체 그룹)
--   소속 · 계급 · 공용 계좌 · 인사는 bnd_group (키 'biz:'..사업장 id, metadata.business)
--   여기서는 사업장 인수 · 매물 표시만 해요
local QBCore = exports['qb-core']:GetCoreObject()

-- 관리인 NPC 자리 (관리자 /bizpoint 로 옮긴 값 · 서버 KVP)
do
    local ok, t = pcall(json.decode, GetResourceKvpString('hubs') or '{}')
    if ok and type(t) == 'table' then
        for _, b in ipairs(Config.Businesses) do
            local v = t[b.id]
            if v and v.x then b.hub = vector4(v.x, v.y, v.z, v.w or 0.0) end
        end
    end
end
local function hubList()
    local out = {}
    for _, b in ipairs(Config.Businesses) do out[b.id] = { x = b.hub.x, y = b.hub.y, z = b.hub.z, w = b.hub.w } end
    return out
end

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
QBCore.Functions.CreateCallback('bnd_business:server:states', function(_, cb) cb(states(), hubList()) end)

-- 함께 창업할 사람 (사장 빼고)
local function partyOn() return GetResourceState('bnd_party') == 'started' end
local function noBiz(P) local b = P and P.PlayerData.metadata and P.PlayerData.metadata.business return not b or b == '' end
local function founders(src, b)
    local hub = vector3(b.hub.x, b.hub.y, b.hub.z)
    local list, leaderOk = {}, true
    local cands = {}
    if partyOn() then
        local ok, p = pcall(function() return exports.bnd_party:GetParty(src) end)
        if ok and p then
            leaderOk = p.leader == src
            for _, s in ipairs(p.members or {}) do cands[#cands + 1] = s end
        end
    else
        for _, s in ipairs(GetPlayers()) do cands[#cands + 1] = tonumber(s) end
    end
    for _, s in ipairs(cands) do
        if s ~= src then
            local T = QBCore.Functions.GetPlayer(s)
            local ped = GetPlayerPed(s)
            if T and ped and ped ~= 0 and noBiz(T) and #(GetEntityCoords(ped) - hub) <= (Config.FoundRadius or 15.0) then
                list[#list + 1] = s
            end
        end
    end
    return list, leaderOk
end
local function charName(P) local ci = P and P.PlayerData.charinfo or {} local n = (ci.lastname or '') .. (ci.firstname or '') return n ~= '' and n or '시민' end

local function cookLevel(src)
    if GetResourceState('bnd_skill') ~= 'started' then return 0 end
    local ok, i = pcall(function() return exports['bnd_skill']:Get(src, 'cook') end)
    return (ok and type(i) == 'table' and i.level) or 0
end

-- 요리 전문성이 모자란 사람 (인수하는 사람 + 창업 멤버)
local function lowCook(src, fs)
    local min, low = Config.MinCookLevel or 3, {}
    local all = { src }
    for _, s in ipairs(fs) do all[#all + 1] = s end
    for _, s in ipairs(all) do
        local lv = cookLevel(s)
        if lv < min then low[#low + 1] = ('%s(%d레벨)'):format(charName(QBCore.Functions.GetPlayer(s)), lv) end
    end
    return low
end

local function cookLevel(src)
    if GetResourceState('bnd_skill') ~= 'started' then return 0 end
    local ok, i = pcall(function() return exports['bnd_skill']:Get(src, 'cook') end)
    return (ok and type(i) == 'table' and i.level) or 0
end

-- 인수 창에 보여 줄 조건
QBCore.Functions.CreateCallback('bnd_business:server:check', function(src, cb, id)
    local P = QBCore.Functions.GetPlayer(src)
    local b = slotOf(id)
    if not P or not b then return cb(nil) end
    local money = (P.PlayerData.money.cash or 0) + (P.PlayerData.money.bank or 0)
    local mine = P.PlayerData.metadata and P.PlayerData.metadata.business
    local fs, leaderOk = founders(src, b)
    local low = b.cook and lowCook(src, fs) or {}
    local need = (Config.MinFounders or 2)
    local names = {}
    for _, s in ipairs(fs) do names[#names + 1] = charName(QBCore.Functions.GetPlayer(s)) end
    local R = {
        { label = '아직 주인이 없는 사업장', ok = infoOf(id) == nil, text = infoOf(id) and '주인 있음' or nil },
        { label = '다니는 사업체 없음', ok = not (mine and mine ~= ''), text = (mine and mine ~= '') and '먼저 퇴사' or nil },
        b.cook and { label = ('창업 멤버 전원 요리 전문성 %d레벨 이상'):format(Config.MinCookLevel or 3), ok = #low == 0, text = #low > 0 and table.concat(low, ', ') or nil } or nil,
        b.cook and { label = ('요리 전문성 %d레벨 이상'):format(Config.MinCookLevel), ok = cookLevel(src) >= Config.MinCookLevel, text = ('지금 %d레벨'):format(cookLevel(src)) } or nil,
        { label = ('인수 비용 %s (현금 + 계좌)'):format(won(Config.BusinessCost)), ok = money >= Config.BusinessCost, text = money < Config.BusinessCost and '돈 부족' or nil },
        { label = ('창업 인원 %d명 이상 (나 포함)'):format(need), ok = #fs + 1 >= need, text = ('지금 %d명'):format(#fs + 1) },
        partyOn() and { label = '파티장이 인수', ok = leaderOk, text = not leaderOk and '파티장만' or nil } or nil,
    }
    local rows = {}   -- 식당이 아닌 사업장은 요리 조건 줄이 nil 이라 빈칸 없이 다시 모아요
    for i = 1, 7 do if R[i] then rows[#rows + 1] = R[i] end end
    cb({
        party = partyOn(), founders = names, need = need,
        cost = Config.BusinessCost, label = b.label,
        rows = rows,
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
    if b.cook and cookLevel(src) < Config.MinCookLevel then
        return notify(src, ('요리 전문성 %d레벨 이상이어야 인수할 수 있어요. (지금 %d레벨)'):format(Config.MinCookLevel, cookLevel(src)), 'error', 9000)
    end
    name = tostring(name or ''):gsub('[%c<>]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    if name == '' then return notify(src, '사업체 이름을 정해 주세요.', 'error') end
    local fs, leaderOk = founders(src, b)
    if not leaderOk then return notify(src, '파티장만 사업장을 인수할 수 있어요.', 'error') end
    if #fs + 1 < (Config.MinFounders or 2) then
        return notify(src, ('창업 인원이 %d명 이상 필요해요. (지금 %d명)%s'):format(Config.MinFounders or 2, #fs + 1, partyOn() and ' 함께할 사람을 파티에 넣고 가게 앞으로 데려오세요.' or ' 함께할 사람을 가게 앞으로 데려오세요.'), 'error', 9000)
    end
    local low = b.cook and lowCook(src, fs) or {}
    if #low > 0 then
        return notify(src, ('요리 전문성 %d레벨이 모자란 사람이 있어요: %s'):format(Config.MinCookLevel or 3, table.concat(low, ', ')), 'error', 9000)
    end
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
    local ok, err = exports.bnd_group:CreateBusiness(src, id, name, fs)
    if not ok then
        for _, p in ipairs(paid) do P.Functions.AddMoney(p[1], p[2], 'bnd-business-refund') end
        return notify(src, err or '사업체를 만들지 못했어요.', 'error')
    end
    notify(src, ('%s 을(를) 인수했어요! 이제 사장이에요. 휴대폰 [사업체] 앱에서 직원을 고용하세요.'):format(name), 'success', 10000)
    broadcast()
end)

-- 관리자: 관리인 NPC 자리  /bizpoint 번호
QBCore.Commands.Add('bizpoint', '사업장 관리인(인수 NPC)을 지금 자리로 (관리자)', { { name = '번호', help = '1 = ' .. (Config.Businesses[1] and Config.Businesses[1].label or '') .. ' · 2 = ...' } }, true, function(src, args)
    local b = Config.Businesses[tonumber(args[1]) or 0]
    if not b then
        local t = {}
        for i, x in ipairs(Config.Businesses) do t[#t + 1] = i .. '=' .. x.label end
        return notify(src, '/bizpoint 번호 (' .. table.concat(t, ' · ') .. ')', 'error')
    end
    local ped = GetPlayerPed(src)
    local c = GetEntityCoords(ped)
    b.hub = vector4(c.x, c.y, c.z, GetEntityHeading(ped))
    local all = hubList()
    SetResourceKvp('hubs', json.encode(all))
    TriggerClientEvent('bnd_business:client:hubs', -1, all)
    notify(src, ('%s 관리인을 지금 자리로 옮겼어요. (바라보는 방향 그대로)'):format(b.label), 'success')
end, 'admin')

-- 사장: 카운터 · 주방 자리 옮기기 (bnd_cook 식당)
local function myPlace(src)
    if not groupReady() then return nil, '사업체 그룹 모드(bnd_group)가 꺼져 있어요.' end
    local okA, isAdmin, id = pcall(function() return exports.bnd_group:BusinessPerm(src, 'admin') end)
    if not okA or not id then return nil, '다니는 사업체가 없어요.' end
    if not isAdmin then return nil, '사장이나 관리자 권한이 있는 직급만 옮길 수 있어요.' end
    local b = slotOf(id)
    if not b or not b.cook then return nil, '이 사업장에는 카운터 · 주방이 없어요.' end
    if GetResourceState('bnd_cook') ~= 'started' then return nil, '요리 모드(bnd_cook)가 꺼져 있어요.' end
    local c = GetEntityCoords(GetPlayerPed(src))
    if #(c - vector3(b.hub.x, b.hub.y, b.hub.z)) > (Config.MoveRadius or 40.0) then return nil, ('내 가게 안에서만 옮길 수 있어요. (관리인에게서 %dm 안)'):format(math.floor(Config.MoveRadius or 40)) end
    return b
end
local function here(src)
    local ped = GetPlayerPed(src)
    local c = GetEntityCoords(ped)
    return { x = c.x, y = c.y, z = c.z, w = GetEntityHeading(ped) }
end
RegisterCommand('사업체카운터', function(src)
    if src <= 0 then return end
    local b, err = myPlace(src)
    if not b then return notify(src, err, 'error') end
    if exports.bnd_cook:SetCounter(b.cook, here(src)) then notify(src, '카운터를 지금 자리로 옮겼어요. 손님은 여기서 [E] 로 음식을 사요.', 'success', 8000) end
end, false)
RegisterCommand('사업체주방', function(src, args)
    if src <= 0 then return end
    local b, err = myPlace(src)
    if not b then return notify(src, err, 'error') end
    local r = exports.bnd_cook:Restaurant(b.cook)
    local n = #(r and r.stations or {})
    local si = tonumber(args[1])
    if not si then return notify(src, ('/사업체주방 번호 (지금 주방 %d칸 · %d 이면 한 칸 늘려요)'):format(n, n + 1), 'error') end
    if exports.bnd_cook:SetStation(b.cook, si, here(src)) then notify(src, ('주방 %d번 자리를 옮겼어요. (바라보는 방향 그대로)'):format(si), 'success')
    else notify(src, ('주방 번호는 1~%d 이에요.'):format(n + 1), 'error') end
end, false)
TriggerEvent('chat:addSuggestion', '/사업체카운터', '내 가게 카운터를 지금 자리로 (사장)')
TriggerEvent('chat:addSuggestion', '/사업체주방', '내 가게 주방 자리를 지금 자리로 (사장)', { { name = '번호', help = '1, 2 ...' } })

-- 예전 방식으로 식당 카운터에서 산 사람 → 그 사업장 사업체로 바꿔 줘요 (돈은 이미 냈으니 무료)
local function migrate(src)
    if not groupReady() or GetResourceState('bnd_cook') ~= 'started' then return end
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    for _, b in ipairs(Config.Businesses) do
        if b.cook and not infoOf(b.id) then
            local ok, owner = pcall(function() return exports.bnd_cook:GetRestaurantOwner(b.cook) end)
            if ok and owner and owner == P.PlayerData.citizenid then
                local done = exports.bnd_group:CreateBusiness(src, b.id, b.label)
                if done then
                    exports.bnd_cook:TakeLegacyOwner(b.cook)
                    notify(src, ('예전에 산 %s 이(가) 사업체로 바뀌었어요! 휴대폰 [사업체] 앱을 열어 보세요.'):format(b.label), 'success', 10000)
                    broadcast()
                end
            end
        end
    end
end
AddEventHandler('QBCore:Server:PlayerLoaded', function(P) local src = P and P.PlayerData and P.PlayerData.source if src then SetTimeout(5000, function() migrate(src) end) end end)
AddEventHandler('onResourceStart', function(r)
    if r ~= GetCurrentResourceName() then return end
    SetTimeout(4000, function() for _, s in ipairs(GetPlayers()) do migrate(tonumber(s)) end end)
end)

-- 폐업 (bnd_group 이 알려줘요) → 다시 매물
AddEventHandler('bnd_group:server:businessClosed', function() broadcast() end)
AddEventHandler('onResourceStart', function(r) if r == GetCurrentResourceName() then SetTimeout(3000, broadcast) end end)

-- (예전 명령어) /bizquit : 사장은 폐업 · 직원은 퇴사 → 이제는 휴대폰 [사업체] 앱에서 해요
RegisterCommand('bizquit', function(src)
    if src <= 0 then return end
    notify(src, '퇴사 · 폐업은 휴대폰 [사업체] 앱 → 내 정보 · 관리자 에서 할 수 있어요.', 'primary', 8000)
end, false)
