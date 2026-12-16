-- 식당 사기 · 진열 · 손님 · 금고 시험 (resources/[custom] 에서 실행: lua5.4 ../../../tests/restaurant_test.lua)
local V = {} V.__index = V
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
dofile('bnd_cook/config.lua')
Config.Recipes = {
  { id = 'steak', label = '스테이크', seconds = 5, where = { restaurant = true }, ingredients = { { item = 'meat', count = 1 } }, result = { item = 'steak', count = 1 } },
  { id = 'toast', label = '토스트', seconds = 5, where = { home = true }, ingredients = { { item = 'bread', count = 1 } }, result = { item = 'toast', count = 1 } },
}
Config.Restaurants[3].business = nil   -- 예전 방식 (카운터에서 사기) 시험
local C = Config.Restaurants[3].counter
local counterPos, farPos = vector3(C.x, C.y, C.z), vector3(0, 0, 0)
local stationPos = vector3(Config.Restaurants[3].stations[1].x, Config.Restaurants[3].stations[1].y, Config.Restaurants[3].stations[1].z)

local function mkP(cid, cash, bank)
  local P = { PlayerData = { citizenid = cid, charinfo = { lastname = cid, firstname = '' }, money = { cash = cash, bank = bank } } }
  P.Functions = { RemoveMoney = function(t, a) if P.PlayerData.money[t] < a then return false end P.PlayerData.money[t] = P.PlayerData.money[t] - a return true end,
    AddMoney = function(t, a) P.PlayerData.money[t] = P.PlayerData.money[t] + a end }
  return P
end
local Ps = { [1] = mkP('OWN', 0, 200000000), [2] = mkP('CUS', 50000, 0) }
local pos = { [1] = counterPos, [2] = counterPos }
local inv = { [1] = { steak = 5, toast = 3, meat = 1 }, [2] = {} }
local kvp, CB, EV = nil, {}, {}
local QB = { Functions = { GetPlayer = function(s) return Ps[s] end, CreateCallback = function(n, f) CB[n] = f end, HasPermission = function() return false end }, Commands = { Add = function() end },
  Shared = { Items = { sandwich = { label = '샌드위치' }, steak = { label = '스테이크' }, toast = { label = '토스트' }, meat = { label = '고기' } } } }
exports = setmetatable({}, { __call = function() end, __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  if r == 'bnd_group' then return {
    BusinessInfo = function(_, id) if id == 'rest_2' then return { label = '선재타코', count = 1, balance = 0 } end end,
    AccountEnabled = function() return _G.ACC ~= false end,
    BusinessPerm = function(_, s) return s == 1, 'rest_2' end,
    BusinessDeposit = function(_, id, a) _G.BIZDEP = (_G.BIZDEP or 0) + a return true end } end
  if r == 'qb-inventory' then return {
    GetItemCount = function(_, s, it) return inv[s][it] or 0 end,
    RemoveItem = function(_, s, it, n) if (inv[s][it] or 0) < n then return false end inv[s][it] = inv[s][it] - n return true end,
    AddItem = function(_, s, it, n) inv[s][it] = (inv[s][it] or 0) + n return true end } end
end })
json = { encode = function(t) kvp = t return 'x' end, decode = function() return {} end }
function GetResourceKvpString() return nil end function SetResourceKvp() end
function RegisterNetEvent(n, f) if f then EV[n] = f end end
function AddEventHandler() end function TriggerClientEvent() end
function GetPlayerPed(s) return s end function GetEntityCoords(s) return pos[s] end
function GetResourceState() return 'started' end function IsPlayerAceAllowed() return false end function GetPlayerName() return 'p' end
dofile('bnd_cook/shop_server.lua')
dofile('bnd_cook/server.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function as(s) _G.source = s end
local function info(s) local r; CB['bnd_cook:server:counter'](s, function(x) r = x end, 3) return r end

check(not info(1).owned, '처음엔 주인 없음')
as(2) EV['bnd_cook:server:buyPlace'](3)
check(not info(1).owned, '돈 모자라면 못 삼')
as(1) EV['bnd_cook:server:buyPlace'](3)
local PRICE = Config.Restaurants[3].price
check(info(1).mine and Ps[1].PlayerData.money.bank == 200000000 - PRICE, '은행으로 식당 삼')
as(2) EV['bnd_cook:server:buyPlace'](3)
check(info(1).mine and not info(2).mine, '이미 주인 있으면 못 삼')

-- 주인만 주방에서 요리
pos[1], pos[2] = stationPos, stationPos
local ok1, ok2; CB['bnd_cook:server:recipes'](1, function(a) ok1 = a end, 'restaurant', 3) CB['bnd_cook:server:recipes'](2, function(a) ok2 = a end, 'restaurant', 3)
check(ok1 and not ok2, '주인만 식당 주방에서 요리')
pos[1], pos[2] = counterPos, counterPos

local h = info(1).have
check(#h == 1 and h[1].item == 'steak', '진열 후보 = 식당 레시피 음식만')
as(1) EV['bnd_cook:server:stock'](3, 'toast', 1, 1000)
check(inv[1].toast == 3, '집 요리는 진열 못 함')
EV['bnd_cook:server:stock'](3, 'steak', 3, 20000)
check(inv[1].steak == 2 and info(2).stock[1].count == 3, '스테이크 3개 진열')
as(2) EV['bnd_cook:server:stock'](3, 'steak', 1, 1)
check(info(2).stock[1].price == 20000, '손님은 진열 못 함')

EV['bnd_cook:server:buyFood'](3, 'steak') EV['bnd_cook:server:buyFood'](3, 'steak') EV['bnd_cook:server:buyFood'](3, 'steak')
check(inv[2].steak == 2 and Ps[2].PlayerData.money.cash == 10000 and info(1).safe == 40000, '현금 모자라 2개만 · 금고 40,000')

as(1) EV['bnd_cook:server:sellPlace'](3)
check(info(1).mine, '진열 남아 있으면 못 팖')
EV['bnd_cook:server:unstock'](3, 'steak')
check(inv[1].steak == 3, '진열 빼면 가방으로')
EV['bnd_cook:server:collect'](3)
check(Ps[1].PlayerData.money.bank == 200000000 - PRICE + 40000 and info(1).safe == 0, '금고 받기')
pos[1] = farPos EV['bnd_cook:server:sellPlace'](3) pos[1] = counterPos
check(info(1).mine, '카운터에서 멀면 못 팖')
EV['bnd_cook:server:sellPlace'](3)
check(not info(1).owned and Ps[1].PlayerData.money.bank == 200000000 - PRICE + 40000 + PRICE // 2, '팔면 산 값 50%')

-- NPC 식당 (옐로 잭 인): 살 수 없고, 메뉴는 config 값으로 사요
local Y = Config.Restaurants[1].counter
pos[2] = vector3(Y.x + 1.5, Y.y, Y.z)
local r1; CB['bnd_cook:server:counter'](2, function(x) r1 = x end, 1)
check(r1 == nil, 'NPC 식당은 살 수 없음')
local m1 = Config.Restaurants[1].npc.menu[1]
Ps[2].PlayerData.money.cash = m1.price + 1
local before = inv[2][m1.item] or 0
as(2) EV['bnd_cook:server:buyNpc'](1, 1)
check((inv[2][m1.item] or 0) == before + 1 and Ps[2].PlayerData.money.cash == 1, 'NPC 메뉴 사기 (config 값)')
EV['bnd_cook:server:buyNpc'](1, 1)
check((inv[2][m1.item] or 0) == before + 1, '돈 모자라면 못 삼')
pos[2] = farPos EV['bnd_cook:server:buyNpc'](1, 1)
check((inv[2][m1.item] or 0) == before + 1, '카운터에서 멀면 못 삼')
check(#Config.Restaurants[1].stations == 0 and #Config.Restaurants[2].stations == 0 and not Config.Restaurants[1].price and Config.Restaurants[4].price, 'NPC 식당 둘은 요리 · 사기 없음, 타코는 살 수 있음')

-- 사업체 가게 (타코 = rest_2): 카운터에서 못 사고, 사업체 직원이 진열 · 금고 → 사업체 계좌
local T = Config.Restaurants[4].counter
local tPos = vector3(T.x, T.y, T.z)
pos[1], pos[2] = tPos, tPos
local function info4(s) local r; CB['bnd_cook:server:counter'](s, function(x) r = x end, 4) return r end
Ps[1].PlayerData.metadata = { business = 'rest_2' }
Ps[2].PlayerData.metadata = {}
local i1, i2 = info4(1), info4(2)
check(i1.business and i1.owned and i1.mine and i1.label == '선재타코', '사업체 직원 = 가게 직원')
check(i2.owned and not i2.mine, '손님은 직원 아님')
local bank = Ps[2].PlayerData.money.bank
as(2) EV['bnd_cook:server:buyPlace'](4)
check(Ps[2].PlayerData.money.bank == bank and not info4(2).mine, '사업체 가게는 카운터에서 못 삼')
inv[1].steak = 3
as(1) EV['bnd_cook:server:stock'](4, 'steak', 2, 10000)
check(info4(2).stock[1] and info4(2).stock[1].count == 2, '직원이 진열')
Ps[2].PlayerData.money.cash = 50000
as(2) EV['bnd_cook:server:buyFood'](4, 'steak')
check(info4(1).safe == 10000, '손님 구매 → 금고')
as(1) EV['bnd_cook:server:collect'](4)
check(_G.BIZDEP == 10000 and info4(1).safe == 0, '금고 → 사업체 공용 계좌')
-- 공용 계좌 꺼짐: 사장만 금고를 내 은행으로
_G.ACC = false
inv[1].steak = 2
as(1) EV['bnd_cook:server:stock'](4, 'steak', 1, 7000)
as(2) EV['bnd_cook:server:buyFood'](4, 'steak')
local b1 = Ps[1].PlayerData.money.bank
as(1) EV['bnd_cook:server:collect'](4)
check(Ps[1].PlayerData.money.bank == b1 + 7000 and _G.BIZDEP == 10000, '계좌 꺼짐: 사장이 금고 → 내 은행')
as(1) EV['bnd_cook:server:sellPlace'](4)
check(info4(1).owned, '사업체 가게는 카운터에서 못 팔아요')

print(('restaurant: %d passed, %d failed'):format(pass, fail))
