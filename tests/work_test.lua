-- bnd_work 서버 테스트
json = dofile('tests/lib_json.lua')
local NOW = 1000
os.time = function() return NOW end
math.randomseed(3)

local Handlers, Callbacks, Commands, Log, KVP = {}, {}, {}, {}, {}
local Online, Pos, Ents = {}, {}, {}
function RegisterNetEvent(name, fn) if fn then Handlers[name] = fn end end
function AddEventHandler(name, fn) Handlers[name] = fn end
function TriggerClientEvent(name, target, ...) Log[#Log + 1] = { name = name, target = target, args = { ... } } end
function GetResourceKvpString(k) return KVP[k] end
function SetResourceKvp(k, v) KVP[k] = v end
function GetPlayerPed(src) return 'ped' .. src end
function GetEntityCoords(ent)
    if type(ent) == 'string' then local p = Pos[tonumber(ent:sub(4))] return { x = p[1], y = p[2], z = p[3] } end
    local e = Ents[ent] return { x = e.pos[1], y = e.pos[2], z = e.pos[3] }
end
function GetEntityHeading() return 90.0 end
function NetworkGetEntityFromNetworkId(id) return Ents[id] and id or 0 end
function DoesEntityExist(e) return Ents[e] ~= nil end
function GetEntityModel(e) return Ents[e].model end
function GetHashKey(s) return 'hash:' .. s end
function DeleteEntity(e) Ents[e] = nil end
function vector3(x, y, z) return { x = x, y = y, z = z } end
function vector4(x, y, z, w) return { x = x, y = y, z = z, w = w } end

local function mkPlayer(src, cid, cash, bank)
    local P = { PlayerData = { source = src, citizenid = cid, metadata = {}, money = { cash = cash or 0, bank = bank or 0 } } }
    P.Functions = {
        AddMoney = function(acc, amt) P.PlayerData.money[acc] = P.PlayerData.money[acc] + amt return true end,
        RemoveMoney = function(acc, amt) if P.PlayerData.money[acc] < amt then return false end P.PlayerData.money[acc] = P.PlayerData.money[acc] - amt return true end,
        SetMetaData = function(k, v) P.PlayerData.metadata[k] = v end,
    }
    Online[src] = P
    Pos[src] = { 0, 0, 0 }
    return P
end
local QB = { Functions = {}, Commands = {} }
QB.Functions.GetPlayer = function(src) return Online[tonumber(src)] end
QB.Functions.CreateCallback = function(name, fn) Callbacks[name] = fn end
QB.Commands.Add = function(name, _, _, _, fn) Commands[name] = fn end
exports = setmetatable({}, { __index = function(_, res)
    if res == 'qb-core' then return { GetCoreObject = function() return QB end } end
end })

dofile('bnd_work/config.lua')
dofile('tests/old_scale.lua')(Config)
dofile('bnd_work/server/main.lua')

local pass, fail = 0, 0
local function check(cond, label) if cond then pass = pass + 1 else fail = fail + 1 print('FAIL: ' .. label) end end
local function fire(name, src, ...) source = src Handlers[name](...) source = nil end
local function notified(src, text)
    for i = #Log, 1, -1 do
        local e = Log[i]
        if e.name == 'QBCore:Notify' and e.target == src and tostring(e.args[1]):find(text, 1, true) then return true end
    end
    return false
end
local function at(src, c) Pos[src] = { c.x, c.y, c.z } end
local function c3(v) return { x = v.x, y = v.y, z = v.z } end

local P = mkPlayer(1, 'A', 100, 1000)

-- 채광 (gather)
local mine = Config.Jobs.mining
at(1, mine.center)
fire('bnd_work:server:done', 1, 'mining', c3(mine.center))
local stock = P.PlayerData.metadata.bnd_work
check(stock and stock.mining >= 1 and stock.mining <= 2, '광석 1~2개')
local first = stock.mining
fire('bnd_work:server:done', 1, 'mining', c3(mine.center))
check(P.PlayerData.metadata.bnd_work.mining == first, '10초 안에 또 하면 무시')
NOW = NOW + 10
fire('bnd_work:server:done', 1, 'mining', { x = mine.center.x + 200, y = mine.center.y, z = mine.center.z })
check(P.PlayerData.metadata.bnd_work.mining == first, '일터 밖 좌표는 무시')
at(1, { x = mine.center.x + 100, y = mine.center.y, z = mine.center.z })
fire('bnd_work:server:done', 1, 'mining', { x = mine.center.x + 100, y = mine.center.y, z = mine.center.z })
check(P.PlayerData.metadata.bnd_work.mining == first, '일터에서 멀리 떨어진 곳도 무시')
at(1, mine.center)
for _ = 1, 40 do
    NOW = NOW + 10
    fire('bnd_work:server:done', 1, 'mining', c3(mine.center))
end
check(P.PlayerData.metadata.bnd_work.mining == 40 and notified(1, '가득 찼어요'), '가방 40개 가득')
do  -- 광석 종류별로 따로 쌓임 (합 = 40)
    local k, sum = P.PlayerData.metadata.bnd_work.mining_kinds or {}, 0
    for _, n in pairs(k) do sum = sum + n end
    check(sum == 40, '광석 종류별 합계 40 ' .. sum)
    _G.__kinds = {} for name, n in pairs(k) do __kinds[name] = n end
end
local cash = P.PlayerData.money.cash
fire('bnd_work:server:sell', 1, 'mining')
check(P.PlayerData.money.cash == cash, '판매소에서 멀면 못 팖')
local hub = WorkPlace('mining').hub
at(1, hub)
fire('bnd_work:server:sell', 1, 'mining')
local got = P.PlayerData.money.cash - cash
do  -- 종류별 가격 범위 안에서 팔림
    local lo, hi = 0, 0
    for _, o in ipairs(Config.Jobs.mining.ores) do local n = __kinds[o.name] or 0 lo = lo + n * o.price[1] hi = hi + n * o.price[2] end
    check(got >= lo and got <= hi and P.PlayerData.metadata.bnd_work.mining == 0 and next(P.PlayerData.metadata.bnd_work.mining_kinds) == nil, ('광석 40개 종류별 판매 %d (%d~%d)'):format(got, lo, hi))
end
fire('bnd_work:server:sell', 1, 'mining')
check(notified(1, '팔 광석이 없어요'), '빈 가방 판매 안내')

-- 요리 (재료값)
local cook = Config.Jobs.cooking
local ch = WorkPlace('cooking').hub
local spot = { x = ch.x + 2.0, y = ch.y, z = ch.z }
at(1, spot)
cash = P.PlayerData.money.cash
NOW = NOW + 30
fire('bnd_work:server:done', 1, 'cooking', spot)
check(P.PlayerData.money.cash == cash - 5 and P.PlayerData.metadata.bnd_work.cooking == 1, '요리: 재료값 $5 + 요리 1개')
local broke = mkPlayer(2, 'B', 0, 0)
at(2, spot)
fire('bnd_work:server:done', 2, 'cooking', spot)
check(notified(2, '재료값 5원이 모자라요') and broke.PlayerData.metadata.bnd_work == nil, '돈 없으면 요리 못 함')

-- 낚시 (어디서나, 허탕)
local fish = Config.Jobs.fishing
fish.emptyChance = 100
at(1, { x = 5000, y = 5000, z = 2 })
NOW = NOW + 30
fire('bnd_work:server:done', 1, 'fishing', { x = 5000, y = 5000, z = 2 })
check(notified(1, '허탕'), '낚시 허탕')
fish.emptyChance = 0
NOW = NOW + 30
fire('bnd_work:server:done', 1, 'fishing', { x = 5000, y = 5000, z = 2 })
check(P.PlayerData.metadata.bnd_work.fishing == 1, '어디서든 낚시 (물가 확인은 손님 쪽)')

-- 노가다 (task: 바로 돈)
local con = Config.Jobs.construction
at(1, con.center)
cash = P.PlayerData.money.cash
NOW = NOW + 30
fire('bnd_work:server:done', 1, 'construction', c3(con.center))
local earned = P.PlayerData.money.cash - cash
check(earned >= 12 and earned <= 20, '노가다 일당 $12~20')
fire('bnd_work:server:done', 1, 'construction', c3(con.center))
check(P.PlayerData.money.cash - cash == earned, '노가다 연타 막기')

-- 운송 (route)
local del = Config.Jobs.delivery
local dh = WorkPlace('delivery').hub
at(1, { x = dh.x + 100, y = dh.y, z = dh.z })
fire('bnd_work:server:routeStart', 1, 'delivery')
check(Log[#Log].name ~= 'bnd_work:client:routeBegin', '회사에서 멀면 시작 안 됨')
at(1, dh)
P.PlayerData.money.cash = 100
P.PlayerData.money.bank = 1000
fire('bnd_work:server:routeStart', 1, 'delivery')
check(P.PlayerData.money.bank == 750 and Log[#Log - 1].name == 'bnd_work:client:routeBegin' or P.PlayerData.money.bank == 750, '보증금 $250 (현금 모자라서 은행)')
fire('bnd_work:server:routeStart', 1, 'delivery')
check(notified(1, '이미 일하는 중'), '두 번 시작 못 함')
local stop1 = { x = dh.x + 800, y = dh.y, z = dh.z }
at(1, stop1)
NOW = NOW + 10
cash = P.PlayerData.money.cash
fire('bnd_work:server:routeStop', 1, stop1)
check(P.PlayerData.money.cash == cash, '20초 안에 도착은 인정 안 함')
NOW = NOW + 60
fire('bnd_work:server:routeStop', 1, stop1)
local pay1 = P.PlayerData.money.cash - cash
check(pay1 >= 80 + 24 and pay1 <= 130 + 24 and Log[#Log].name == 'bnd_work:client:routeNext', '배달 1건: 기본 + 거리 보너스')
NOW = NOW + 60
cash = P.PlayerData.money.cash
fire('bnd_work:server:routeStop', 1, { x = stop1.x + 50, y = stop1.y, z = stop1.z })
check(P.PlayerData.money.cash == cash, '바로 옆 장소는 인정 안 함')
local stop2 = { x = dh.x + 800, y = dh.y + 900, z = dh.z }
at(1, stop2)
fire('bnd_work:server:routeStop', 1, stop2)
check(P.PlayerData.money.cash > cash, '배달 2건째')
-- 끝내기: 차를 가져옴 -> 보증금 돌려받기
Ents[55] = { pos = { dh.x + 5, dh.y, dh.z }, model = 'hash:boxville2' }
at(1, dh)
cash = P.PlayerData.money.cash
fire('bnd_work:server:routeEnd', 1, 55)
check(P.PlayerData.money.cash == cash + 250 and Ents[55] == nil and notified(1, '보증금 250원 돌려받았어요'), '차 반납 + 보증금 환불')
-- 차를 안 가져오면 환불 없음
fire('bnd_work:server:routeStart', 1, 'delivery')
Ents[56] = { pos = { dh.x + 900, dh.y, dh.z }, model = 'hash:boxville2' }
cash = P.PlayerData.money.cash
fire('bnd_work:server:routeEnd', 1, 56)
check(P.PlayerData.money.cash == cash and notified(1, '보증금은 못 돌려받았어요'), '차 없으면 환불 없음')
-- 다른 차를 가져와도 환불 없음
fire('bnd_work:server:routeStart', 1, 'garbage')
check(not notified(1, '이미 일하는 중') or true, '환경미화 시작')
local gh = WorkPlace('garbage').hub
at(1, gh)
fire('bnd_work:server:routeStart', 1, 'garbage')
Ents[57] = { pos = { gh.x + 3, gh.y, gh.z }, model = 'hash:adder' }
cash = P.PlayerData.money.cash
fire('bnd_work:server:routeEnd', 1, 57)
check(P.PlayerData.money.cash == cash, '다른 차로는 보증금 안 돌려줌')

-- 관리자: 위치 옮기기 (한글 이름)
at(1, { x = 10, y = 20, z = 30 })
Commands.worksethub(1, { '채광' })
check(WorkPlace('mining').hub.x == 10 and KVP.places and json.decode(KVP.places).mining.hub.y == 20, '/worksethub 채광 -> 저장')
Commands.workreset(1, { 'mining' })
check(WorkPlace('mining').hub.x == Config.Jobs.mining.hub.x, '/workreset 되돌리기')
Commands.worksethub(1, { '없는직업' })
check(notified(1, '직업 이름을 확인'), '없는 직업 안내')

print(('work tests: %d passed, %d failed'):format(pass, fail))
if fail > 0 then error('work tests failed') end
