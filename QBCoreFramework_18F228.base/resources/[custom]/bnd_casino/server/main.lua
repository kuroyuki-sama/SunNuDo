local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands', 'Shared' })
local G = Games
local RES = GetCurrentResourceName()

local function notify(src, msg, kind, ms) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', ms or 5000) end
local function isAdmin(src) return QBCore.Functions.HasPermission(src, 'admin') or QBCore.Functions.HasPermission(src, 'god') or IsPlayerAceAllowed(src, 'command') end
local function now() return GetGameTimer() / 1000 end
local function msg(src, text) TriggerClientEvent('bnd_casino:client:msg', src, text) end

--------------------------------------------------------------------------------
-- 칩 (아이템)
--------------------------------------------------------------------------------
local function chips(src)
    local ok, n = pcall(function() return exports['qb-inventory']:GetItemCount(src, Config.ChipItem) end)
    return ok and tonumber(n) or 0
end
local function takeChips(src, n)
    n = math.floor(n or 0)
    if n <= 0 then return true end
    if chips(src) < n then return false end
    return exports['qb-inventory']:RemoveItem(src, Config.ChipItem, n, false, 'bnd_casino') and true or false
end

-- 못 받은 칩 (접속을 끊었을 때 등) → 다음 접속 때 줘요
local function addPending(cid, n)
    local k = 'pending:' .. cid
    SetResourceKvpInt(k, (GetResourceKvpInt(k) or 0) + n)
end
local function giveChips(src, cid, n)
    n = math.floor(n or 0)
    if n <= 0 then return end
    local P = src and GetPlayerName(src) and QBCore.Functions.GetPlayer(src)
    if not P or P.PlayerData.citizenid ~= cid then
        P = cid and QBCore.Functions.GetPlayerByCitizenId(cid)
        src = P and P.PlayerData.source
    end
    if P and src and exports['qb-inventory']:AddItem(src, Config.ChipItem, n, false, nil, 'bnd_casino') then return end
    if cid then addPending(cid, n) end
end
local function payPending(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local k = 'pending:' .. P.PlayerData.citizenid
    local n = GetResourceKvpInt(k) or 0
    if n > 0 and exports['qb-inventory']:AddItem(src, Config.ChipItem, n, false, nil, 'bnd_casino:pending') then
        DeleteResourceKvp(k)
        notify(src, ('지난번 카지노에서 못 받은 칩 %s개를 드렸어요.'):format(G.fmt(n)), 'success')
    end
end
AddEventHandler('QBCore:Server:PlayerLoaded', function(Player) SetTimeout(3000, function() payPending(Player.PlayerData.source) end) end)
CreateThread(function()
    Wait(3000)
    for _, P in pairs(QBCore.Functions.GetQBPlayers()) do payPending(P.PlayerData.source) end
end)

--------------------------------------------------------------------------------
-- 테이블 (tables.json)
--------------------------------------------------------------------------------
local Defs = {}      -- { game, x, y, z, h, prop }
local Tables = {}    -- [id] = 게임 상태
local Watch = {}     -- [id] = { [src] = true }  창을 열어 둔 사람
local AtTable = {}   -- [src] = id

local function loadTables()
    local raw = LoadResourceFile(RES, 'tables.json')
    local all = (raw and json.decode(raw)) or {}
    -- 없어진 게임(바카라 등) 테이블은 빼요
    Defs = {}
    for _, d in ipairs(all) do if Config.Games[d.game] then Defs[#Defs + 1] = d end end
    if #Defs ~= #all then
        print(('[bnd_casino] 없는 게임 테이블 %d개를 지웠어요.'):format(#all - #Defs))
        SaveResourceFile(RES, 'tables.json', json.encode(Defs, { indent = true }), -1)
    end
    for id, d in ipairs(Defs) do
        if Config.Games[d.game] then Tables[id] = Tables[id] or G.new(d.game, Config.Games[d.game]) Watch[id] = Watch[id] or {} end
    end
end
local function saveTables()
    SaveResourceFile(RES, 'tables.json', json.encode(Defs, { indent = true }), -1)
    TriggerClientEvent('bnd_casino:client:tables', -1, Defs)
end
loadTables()

RegisterNetEvent('bnd_casino:server:sync', function()
    TriggerClientEvent('bnd_casino:client:tables', source, Defs)
end)

local function nearTable(src, id)
    local d = Defs[id]
    if not d then return false end
    return #(GetEntityCoords(GetPlayerPed(src)) - vector3(d.x, d.y, d.z)) <= Config.ServerDistance
end

local function charName(src)
    local P = QBCore.Functions.GetPlayer(src)
    local ci = P and P.PlayerData.charinfo
    return ci and ((ci.lastname or '') .. (ci.firstname or '')) or GetPlayerName(src) or '손님'   -- 성이름 (띄어쓰기 없이, 다른 모드와 같게)
end
local function cidOf(src)
    local P = QBCore.Functions.GetPlayer(src)
    return P and P.PlayerData.citizenid
end

-- 화면 보내기 (바뀌었을 때만)
local Last = {}
local function push(id, force)
    local t = Tables[id]
    if not t then return end
    local n = now()
    local sig = json.encode(G.view(t, -1, n)) .. t.phase .. tostring(t.timer)
    if not force and Last[id] == sig then return end
    Last[id] = sig
    for src in pairs(Watch[id] or {}) do
        if GetPlayerName(src) then
            local v = G.view(t, src, n)
            v.id, v.label, v.chips = id, Config.Games[t.game].label, chips(src)
            TriggerClientEvent('bnd_casino:client:view', src, v)
        else
            Watch[id][src] = nil
        end
    end
end

local function drain(id)
    local t = Tables[id]
    if not t or #t.out == 0 then return end
    local out = t.out
    t.out = {}
    for _, o in ipairs(out) do giveChips(o.src, o.cid, o.amount) end
    Last[id] = nil
end

local function leave(src, id)
    local t = Tables[id]
    if not t then return end
    local i = G.seatOf(t, src)
    if i then G.leave(t, i, now()) end
    drain(id)
    push(id, true)
end

local function closeFor(src)
    local id = AtTable[src]
    if not id then return end
    AtTable[src] = nil
    if Watch[id] then Watch[id][src] = nil end
    leave(src, id)
end

AddEventHandler('playerDropped', function() closeFor(source) end)

--------------------------------------------------------------------------------
-- 테이블 이벤트
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_casino:server:open', function(id)
    local src = source
    id = tonumber(id)
    if not Tables[id] or not nearTable(src, id) then return end
    if AtTable[src] and AtTable[src] ~= id then closeFor(src) end
    AtTable[src] = id
    Watch[id][src] = true
    push(id, true)
end)

RegisterNetEvent('bnd_casino:server:close', function() closeFor(source) end)

RegisterNetEvent('bnd_casino:server:sit', function(id, buyin)
    local src = source
    id = tonumber(id)
    local t = Tables[id]
    if not t or AtTable[src] ~= id or not nearTable(src, id) then return end
    if G.seatOf(t, src) then return end
    local cid = cidOf(src)
    if not cid then return end
    local info = { src = src, cid = cid, name = charName(src) }
    if t.game == 'holdem' then
        buyin = math.floor(tonumber(buyin) or 0)
        local seat = G.freeSeat(t)
        if not seat then return msg(src, '빈자리가 없어요.') end
        if buyin < t.cfg.MinBuy or buyin > t.cfg.MaxBuy then return msg(src, ('바이인은 %s ~ %s칩이에요.'):format(G.fmt(t.cfg.MinBuy), G.fmt(t.cfg.MaxBuy))) end
        if not takeChips(src, buyin) then return msg(src, '칩이 모자라요. 칩 교환소에서 바꿔 주세요.') end
        local ok, err = G.heSit(t, seat, info, buyin, now())
        if not ok then giveChips(src, cid, buyin) return msg(src, err) end
    else
        local ok, err = G.sit(t, nil, info)
        if not ok then return msg(src, err) end
    end
    push(id, true)
end)

RegisterNetEvent('bnd_casino:server:leave', function(id)
    local src = source
    id = tonumber(id)
    if AtTable[src] ~= id then return end
    leave(src, id)
end)

RegisterNetEvent('bnd_casino:server:bet', function(id, side, amount)
    local src = source
    id = tonumber(id)
    local t = Tables[id]
    if not t or AtTable[src] ~= id or not nearTable(src, id) then return end
    local i = G.seatOf(t, src)
    amount = math.floor(tonumber(amount) or 0)
    if not i or amount <= 0 then return end
    if t.game == 'slots' then
        local can, why = G.slotCanSpin(t, i, amount, now())
        if not can then return msg(src, why) end
    end
    if not takeChips(src, amount) then return msg(src, '칩이 모자라요.') end
    local ok, err
    if t.game == 'blackjack' then ok, err = G.bjBet(t, i, amount, now())
    elseif t.game == 'slots' then
        ok, err = G.slotSpin(t, i, amount, now())
        -- 딴 칩은 릴이 다 멈춘 뒤에 (화면은 1.9초에 마지막 릴이 멈춰요) · 먼저 주면 칩 수가 결과를 미리 알려 줘요
        if ok then SetTimeout(2200, function() drain(id) push(id, true) end) end
    else ok, err = false, '홀덤은 차례에 베팅해요.' end
    if not ok then giveChips(src, cidOf(src), amount) msg(src, err) end
    push(id, true)
end)

RegisterNetEvent('bnd_casino:server:act', function(id, action, amount)
    local src = source
    id = tonumber(id)
    local t = Tables[id]
    if not t or AtTable[src] ~= id or not nearTable(src, id) then return end
    local i = G.seatOf(t, src)
    if not i then return end
    local ok, err
    if t.game == 'blackjack' then
        if action == 'double' then
            local cost = G.bjDoubleCost(t, i)
            if not cost then return msg(src, '지금은 더블다운할 수 없어요.') end
            if not takeChips(src, cost) then return msg(src, '더블다운할 칩이 모자라요.') end
            ok, err = G.bjAct(t, i, 'double', now())
            if not ok then giveChips(src, cidOf(src), cost) end
        else
            ok, err = G.bjAct(t, i, tostring(action), now())
        end
    elseif t.game == 'holdem' then
        if action == 'rebuy' then
            amount = math.floor(tonumber(amount) or 0)
            if amount <= 0 or not takeChips(src, amount) then return msg(src, '칩이 모자라요.') end
            ok, err = G.heRebuy(t, i, amount)
            if not ok then giveChips(src, cidOf(src), amount) end
        else
            ok, err = G.heAct(t, i, tostring(action), amount, now())
        end
    end
    if not ok and err then msg(src, err) end
    drain(id)
    push(id, true)
end)

-- 판 진행 (0.5초마다)
CreateThread(function()
    while true do
        Wait(500)
        local n = now()
        for id, t in pairs(Tables) do
            local ok, e = pcall(function()
                G.tick(t, n)
                if t.game == 'holdem' then
                    for i = 1, t.cfg.Seats do
                        local p = t.seats[i]
                        if p and p.kick and not p.gone then
                            local s = p.src
                            G.heLeave(t, i, n)
                            if GetPlayerName(s) then notify(s, '차례를 계속 넘겨서 자리에서 일어났어요. 남은 칩은 돌려드렸어요.', 'error') end
                        end
                    end
                end
                -- 멀리 간 사람은 일으켜요
                for i = 1, t.cfg.Seats do
                    local p = t.seats[i]
                    if p and not p.gone and (not GetPlayerName(p.src) or not nearTable(p.src, id)) then
                        G.leave(t, i, n)
                        if AtTable[p.src] == id then AtTable[p.src] = nil end
                        if Watch[id] then Watch[id][p.src] = nil end
                        if GetPlayerName(p.src) then TriggerClientEvent('bnd_casino:client:forceClose', p.src) end
                    end
                end
                drain(id)
                push(id)
            end)
            if not ok then print(('[bnd_casino] 테이블 %s 오류: %s'):format(id, e)) end
        end
    end
end)

--------------------------------------------------------------------------------
-- 갱단 주인 · 금고
--------------------------------------------------------------------------------
-- 갱단 목록은 늘 qb-core 에서 새로 받아요 (bnd_underground 가 게임 중에 갱단을 만들어요)
local function gangs()
    local ok, g = pcall(function() return exports['qb-core']:GetShared('Gangs') end)
    return (ok and type(g) == 'table') and g or (QBCore.Shared.Gangs or {})
end

local function ownerGang()
    local g = GetResourceKvpString('owner')
    if g and g ~= '' and gangs()[g] then return g end
    return nil
end
local function ownerLabel()
    local g = ownerGang()
    local info = g and gangs()[g]
    return g and (info and info.label or g) or nil
end
local function earnings() return GetResourceKvpInt('earnings') or 0 end
local function addEarnings(n) if n > 0 then SetResourceKvpInt('earnings', earnings() + math.floor(n)) end end

-- 이 사람이 주인 갱단이고 등급이 grade 이상인지
local function ownerMember(src, grade)
    local g = ownerGang()
    local P = QBCore.Functions.GetPlayer(src)
    if not g or not P then return false end
    local pg = P.PlayerData.gang or {}
    if pg.name ~= g then return false end
    local level = type(pg.grade) == 'table' and tonumber(pg.grade.level) or tonumber(pg.grade) or 0
    return pg.isboss or level >= (grade or 0)
end

exports('GetOwner', function() return ownerGang() end)
-- 펜트하우스: 들어갈 수 있으면 true, 아니면 false + 이유 (bnd_portal 이 이유를 그대로 보여 줘요)
exports('CanEnterPenthouse', function(src)
    if isAdmin(src) or ownerMember(src, Config.Owner.PenthouseGrade) then return true end
    local g = ownerGang()
    if not g then return false, '카지노 주인 조직이 아직 없어요. (관리자: /casinoowner 갱단이름)' end
    local P = QBCore.Functions.GetPlayer(src)
    local pg = P and P.PlayerData.gang or {}
    if pg.name ~= g then return false, ('카지노 주인 조직(%s)만 들어갈 수 있어요.'):format(ownerLabel()) end
    local level = type(pg.grade) == 'table' and tonumber(pg.grade.level) or tonumber(pg.grade) or 0
    return false, ('%s 등급 %d 이상만 들어갈 수 있어요. (내 등급 %d)'):format(ownerLabel(), Config.Owner.PenthouseGrade, level)
end)

--------------------------------------------------------------------------------
-- 칩 교환소 (칩은 1만 단위, 살 때만 수수료 5% → 금고 · 팔 때는 수수료 없음)
--------------------------------------------------------------------------------
local function nearCashier(src)
    local c = Config.Cashier
    return #(GetEntityCoords(GetPlayerPed(src)) - vector3(c.x, c.y, c.z)) <= Config.ServerDistance
end

local function fee(cash) return math.floor(cash * Config.Owner.FeePercent / 100) end

local function cashierState(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local canCollect = ownerMember(src, Config.Owner.CollectGrade)
    TriggerClientEvent('bnd_casino:client:cashier', src, {
        chips = chips(src), money = P.PlayerData.money[Config.PayWith] or 0, price = Config.ChipPrice,
        payWith = Config.PayWith == 'bank' and '통장' or '현금',
        unit = Config.Owner.ChipUnit, fee = Config.Owner.FeePercent, owner = ownerLabel(),
        canCollect = canCollect, earnings = canCollect and earnings() or nil,
    })
end
RegisterNetEvent('bnd_casino:server:cashier', function()
    local src = source
    if nearCashier(src) then cashierState(src) end
end)

RegisterNetEvent('bnd_casino:server:exchange', function(kind, n)
    local src = source
    n = math.floor(tonumber(n) or 0)
    local unit = Config.Owner.ChipUnit
    if n <= 0 or n > 100000000 or not nearCashier(src) then return end
    if n % unit ~= 0 then return msg(src, ('칩은 %s개 단위로만 바꿀 수 있어요.'):format(G.fmt(unit))) end
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local base = n * Config.ChipPrice
    local f = fee(base)
    if kind == 'buy' then
        local price = base + f
        if (P.PlayerData.money[Config.PayWith] or 0) < price then return msg(src, ('돈이 모자라요 (수수료 포함 %s원).'):format(G.fmt(price))) end
        if not P.Functions.RemoveMoney(Config.PayWith, price, 'bnd-casino-buy') then return msg(src, '결제하지 못했어요.') end
        if not exports['qb-inventory']:AddItem(src, Config.ChipItem, n, false, nil, 'bnd_casino:buy') then
            P.Functions.AddMoney(Config.PayWith, price, 'bnd-casino-refund')
            return msg(src, '칩을 받을 수 없어요 (가방을 확인해 주세요).')
        end
        addEarnings(f)
        TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[Config.ChipItem], 'add', n)
    elseif kind == 'sell' then
        if AtTable[src] then return msg(src, '테이블에서 일어난 뒤 바꿀 수 있어요.') end
        if not takeChips(src, n) then return msg(src, '칩이 모자라요.') end
        P.Functions.AddMoney(Config.PayWith, base, 'bnd-casino-sell')   -- 칩 → 현금은 수수료 없이 (수수료는 살 때만)
        TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[Config.ChipItem], 'remove', n)
    end
    cashierState(src)
end)

--------------------------------------------------------------------------------
-- 카지노 바 (NPC 바텐더)
--------------------------------------------------------------------------------
local function wallet(P) return { cash = P.PlayerData.money.cash or 0, bank = P.PlayerData.money.bank or 0 } end
local function nearBar(src)
    local st = Config.Bar.Stand
    return #(GetEntityCoords(GetPlayerPed(src)) - vector3(st.x, st.y, st.z)) <= Config.ServerDistance
end

QBCore.Functions.CreateCallback('bnd_casino:server:barWallet', function(src, cb)
    local P = QBCore.Functions.GetPlayer(src)
    cb(P and wallet(P) or { cash = 0, bank = 0 })
end)

-- 장바구니 사기: cart = { [아이템] = 개수 }, method = 'cash' | 'bank'
QBCore.Functions.CreateCallback('bnd_casino:server:barBuy', function(src, cb, cart, method)
    local P = QBCore.Functions.GetPlayer(src)
    if not P or type(cart) ~= 'table' then return cb({ ok = false, error = '잠시 뒤에 다시 해 주세요.' }) end
    if not nearBar(src) then return cb({ ok = false, error = '바 앞에서만 주문할 수 있어요.' }) end
    method = method == 'bank' and 'bank' or 'cash'
    local by = {}
    for _, m in ipairs(Config.Bar.Menu) do by[m.item] = m end
    local list, total = {}, 0
    for item, n in pairs(cart) do
        local m = by[item]
        n = math.floor(tonumber(n) or 0)
        if m and n > 0 then
            if n > Config.Bar.MaxEach then return cb({ ok = false, error = ('한 번에 %d개까지만 주문할 수 있어요.'):format(Config.Bar.MaxEach) }) end
            if not QBCore.Shared.Items[item] then return cb({ ok = false, error = m.label .. ' 아이템이 서버에 없어요. (관리자 확인 필요)' }) end
            list[#list + 1] = { item = item, n = n, label = m.label, price = m.price }
            total = total + m.price * n
        end
    end
    if #list == 0 then return cb({ ok = false, error = '주문할 메뉴를 골라 주세요.' }) end
    for _, l in ipairs(list) do
        local ok, can = pcall(function() return exports['qb-inventory']:CanAddItem(src, l.item, l.n) end)
        if ok and can == false then return cb({ ok = false, error = '가방이 꽉 찼어요.' }) end
    end
    if (P.PlayerData.money[method] or 0) < total then
        return cb({ ok = false, error = ('%s이 모자라요. (%s원 필요)'):format(method == 'bank' and '통장 잔액' or '현금', G.fmt(total)) })
    end
    if not P.Functions.RemoveMoney(method, total, 'bnd-casino-bar') then return cb({ ok = false, error = '돈을 낼 수 없어요.' }) end
    local names, paid = {}, total
    for _, l in ipairs(list) do
        if exports['qb-inventory']:AddItem(src, l.item, l.n, false, nil, 'bnd_casino:bar') then
            TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[l.item], 'add', l.n)
            names[#names + 1] = ('%s %d개'):format(l.label, l.n)
        else
            P.Functions.AddMoney(method, l.price * l.n, 'bnd-casino-bar-refund')
            paid = paid - l.price * l.n
        end
    end
    if Config.Bar.ToSafe and ownerGang() then addEarnings(paid) end
    if #names > 0 then notify(src, ('%s 주문했어요 · %s원 (%s)'):format(table.concat(names, ', '), G.fmt(paid), method == 'bank' and '카드' or '현금'), 'success') end
    cb({ ok = true, cash = P.PlayerData.money.cash, bank = P.PlayerData.money.bank })
end)

-- 주인 갱단 보스: 금고 수익 받기 (통장으로)
RegisterNetEvent('bnd_casino:server:collect', function()
    local src = source
    if not nearCashier(src) or not ownerMember(src, Config.Owner.CollectGrade) then return end
    local n = earnings()
    if n <= 0 then return msg(src, '아직 모인 수익이 없어요.') end
    local P = QBCore.Functions.GetPlayer(src)
    SetResourceKvpInt('earnings', 0)
    P.Functions.AddMoney('bank', n, 'bnd-casino-earnings')
    notify(src, ('카지노 수익 %s원을 통장으로 받았어요.'):format(G.fmt(n)), 'success')
    cashierState(src)
end)

--------------------------------------------------------------------------------
-- 관리자 명령
--------------------------------------------------------------------------------
QBCore.Commands.Add('casinotable', '카지노 테이블 놓기 / 지우기 (관리자)', {
    { name = '할일', help = 'add | del | list' },
    { name = '게임', help = 'blackjack | holdem | slots (add 일 때)' },
    { name = 'noprop', help = '원래 있는 테이블을 쓰면 noprop (선택)' },
}, false, function(source, args)
    local src = source
    if not isAdmin(src) then return end
    local what = (args[1] or ''):lower()
    local ped = GetPlayerPed(src)
    local pos = GetEntityCoords(ped)
    if what == 'add' then
        local game = (args[2] or ''):lower()
        if not Config.Games[game] then return notify(src, '/casinotable add blackjack|holdem|slots [noprop]', 'error') end
        -- 내 앞 1.3m (슬롯은 0.9m) 에 테이블, 나는 손님 자리
        local h = GetEntityHeading(ped)
        local r = math.rad(h)
        local dist = game == 'slots' and 0.9 or 1.3
        local x, y = pos.x - math.sin(r) * dist, pos.y + math.cos(r) * dist
        Defs[#Defs + 1] = { game = game, x = x, y = y, z = pos.z - 1.0, h = (h + 180.0) % 360.0, prop = (args[3] or ''):lower() ~= 'noprop' }
        local id = #Defs
        Tables[id] = G.new(game, Config.Games[game])
        Watch[id] = {}
        saveTables()
        notify(src, ('%s 테이블 %d 번을 놓았어요.'):format(Config.Games[game].label, id), 'success')
    elseif what == 'del' then
        local best, bd = nil, 3.0
        for id, d in ipairs(Defs) do
            local dist = #(pos - vector3(d.x, d.y, d.z))
            if dist < bd then best, bd = id, dist end
        end
        if not best then return notify(src, '3m 안에 테이블이 없어요.', 'error') end
        local t = Tables[best]
        for i = 1, t.cfg.Seats do if t.seats[i] then G.leave(t, i, now()) end end
        drain(best)
        for s in pairs(Watch[best] or {}) do TriggerClientEvent('bnd_casino:client:forceClose', s) AtTable[s] = nil end
        -- 번호를 당겨요
        table.remove(Defs, best)
        local newT, newW = {}, {}
        for id = 1, #Defs + 1 do
            if id < best then newT[id], newW[id] = Tables[id], Watch[id]
            elseif id > best then newT[id - 1], newW[id - 1] = Tables[id], Watch[id] end
        end
        Tables, Watch, Last = newT, newW, {}
        for s, id in pairs(AtTable) do if id > best then AtTable[s] = id - 1 end end
        saveTables()
        notify(src, ('테이블 %d 번을 지웠어요.'):format(best), 'success')
    elseif what == 'list' then
        local l = {}
        for id, d in ipairs(Defs) do l[#l + 1] = ('%d %s'):format(id, Config.Games[d.game] and Config.Games[d.game].label or d.game) end
        notify(src, #l > 0 and table.concat(l, ' · ') or '아직 테이블이 없어요. /casinotable add 게임', 'primary')
    else
        notify(src, '/casinotable add 게임 [noprop] · del · list', 'error')
    end
end)

QBCore.Commands.Add('casinocashier', '칩 교환소를 지금 자리로 (관리자, 창구를 바라보고)', {}, false, function(source)
    local src = source
    if not isAdmin(src) then return end
    local p = GetEntityCoords(GetPlayerPed(src))
    local v = { x = p.x, y = p.y, z = p.z, w = GetEntityHeading(GetPlayerPed(src)) }
    local ok = GetResourceState('bnd_dev') == 'started' and pcall(function() return exports.bnd_dev:CfgSetValue(RES, 'Cashier', v) end)
    if not ok then
        Config.Cashier = vector4(v.x, v.y, v.z, v.w)
        TriggerClientEvent('bnd_casino:client:cashierPos', -1, v)
        notify(src, '옮겼어요 (bnd_dev 가 꺼져 있어서 다시 켜면 원래대로예요).', 'primary')
    else
        notify(src, '칩 교환소를 옮겼어요.', 'success')
    end
end)

QBCore.Commands.Add('casinobar', '카지노 바 손님 자리를 지금 자리로 (관리자, 바텐더 쪽을 바라보고)', {}, false, function(source)
    local src = source
    if not isAdmin(src) then return end
    local p = GetEntityCoords(GetPlayerPed(src))
    local v = { x = p.x, y = p.y, z = p.z, w = GetEntityHeading(GetPlayerPed(src)) }
    local ok = GetResourceState('bnd_dev') == 'started' and pcall(function() return exports.bnd_dev:CfgSetValue(RES, 'Bar.Stand', v) end)
    if not ok then
        Config.Bar.Stand = vector4(v.x, v.y, v.z, v.w)
        TriggerClientEvent('bnd_casino:client:barPos', -1, v)
        notify(src, '옮겼어요 (bnd_dev 가 꺼져 있어서 다시 켜면 원래대로예요).', 'primary')
    else
        notify(src, '카지노 바 자리를 옮겼어요.', 'success')
    end
end)

QBCore.Commands.Add('casinoowner', '카지노 주인 갱단 정하기 (관리자)', { { name = '갱단', help = '갱단 이름 (한글 이름 또는 키) · none 이면 주인 없음 · 비우면 지금 주인 보기' } }, false, function(source, args)
    local src = source
    if not isAdmin(src) then return end
    local g = #args > 0 and table.concat(args, ' ') or nil
    -- 한글 이름으로도 찾아요 (띄어쓰기 무시)
    if g and g:lower() ~= 'none' and not gangs()[g] then
        local want = g:gsub('%s', '')
        for k, v in pairs(gangs()) do
            if k ~= 'none' and v.label and v.label:gsub('%s', '') == want then g = k break end
        end
    end
    if not g then
        local P = QBCore.Functions.GetPlayer(src)
        local pg = P and P.PlayerData.gang or {}
        local level = type(pg.grade) == 'table' and tonumber(pg.grade.level) or 0
        local mine = (pg.name and pg.name ~= 'none') and ('%s (키 %s, 등급 %d)'):format(pg.label or pg.name, pg.name, level) or '없음'
        return notify(src, ('지금 주인: %s (키 %s) · 금고 %s원 · 내 조직: %s · 펜트하우스는 등급 %d 이상'):format(
            ownerLabel() or '없음', ownerGang() or '-', G.fmt(earnings()), mine, Config.Owner.PenthouseGrade), 'primary', 15000)
    end
    if g:lower() == 'none' then
        DeleteResourceKvp('owner')
        return notify(src, '카지노 주인을 없앴어요. (금고 수익은 그대로 남아요)', 'success')
    end
    local all = gangs()
    if not all[g] or g == 'none' then
        local l = {}
        for k, v in pairs(all) do if k ~= 'none' then l[#l + 1] = ('%s(%s)'):format(k, v.label or k) end end
        return notify(src, '없는 갱단이에요. 있는 갱단 (키(이름)): ' .. (#l > 0 and table.concat(l, ', ') or '없음'), 'error', 15000)
    end
    SetResourceKvp('owner', g)
    notify(src, ('카지노 주인을 %s 로 정했어요.'):format(all[g].label or g), 'success')
    for _, P in pairs(QBCore.Functions.GetQBPlayers()) do
        if (P.PlayerData.gang or {}).name == g then
            notify(P.PlayerData.source, '우리 조직이 다이아몬드 카지노의 주인이 되었어요. 펜트하우스 · 칩 수수료 · 바 매상이 우리 것이에요.', 'success')
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= RES then return end
    -- 판 중이던 칩은 모두 돌려줘요
    for id, t in pairs(Tables) do
        for i = 1, t.cfg.Seats do
            local p = t.seats[i]
            if p then
                if t.game == 'holdem' then giveChips(p.src, p.cid, (p.stack or 0) + (t.phase == 'hand' and (p.contrib or 0) or 0))
                elseif t.game == 'blackjack' and t.phase ~= 'done' then giveChips(p.src, p.cid, p.bet or 0) end
            end
        end
        drain(id)
    end
end)
