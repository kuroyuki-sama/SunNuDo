-- bnd_cook 서버 테스트 (resources/[custom] 에서 실행: lua5.4 ../../../tests/cook_test.lua)
local V = {} V.__index = V
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
dofile('bnd_cook/config.lua')
-- 테스트용 레시피 (실제 config 는 비어 있어요)
Config.Recipes = {
  { id = 'burger', label = '버거', seconds = 10, where = { restaurant = true, home = true },
    ingredients = { { item = 'bread', count = 1 }, { item = 'meat', count = 2 } }, result = { item = 'burger', count = 1 } },
  { id = 'steak', label = '스테이크', seconds = 5, where = { restaurant = true }, ingredients = { { item = 'meat', count = 1 } }, result = { item = 'steak', count = 1 } },
}
local CB, EV, notes, now = {}, {}, {}, 1000
os.time = function() return now end
local pos = {}
local inv = { [1] = { bread = 1, meat = 2 } }
local inside, spots = {}, {}
local full = false
local QB = { Functions = { CreateCallback = function(n, f) CB[n] = f end, HasPermission = function() return false end }, Commands = { Add = function() end },
  Shared = { Items = { bread = { label = '빵' }, meat = { label = '고기' }, burger = { label = '버거' }, steak = { label = '스테이크' } } } }
exports = setmetatable({}, { __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  if r == 'qb-inventory' then return {
    GetItemCount = function(_, s, it) return (inv[s] or {})[it] or 0 end,
    RemoveItem = function(_, s, it, n) local b = inv[s] or {} if (b[it] or 0) < n then return false end b[it] = b[it] - n return true end,
    AddItem = function(_, s, it, n) if full and it ~= 'bread' and it ~= 'meat' then return false end inv[s] = inv[s] or {} inv[s][it] = (inv[s][it] or 0) + n return true end } end
  if r == 'bnd_property' then return { GetInside = function(_, s) return inside[s] end, CookSpots = function(_, id) return spots[id] or {} end } end
end })
function RegisterNetEvent(n, f) if f then EV[n] = f end end
function AddEventHandler() end
function TriggerClientEvent(n, s, a) if n == 'QBCore:Notify' then notes[#notes + 1] = a end end
function GetPlayerPed(s) return s end
function GetEntityCoords(s) return pos[s] end
function GetResourceState() return 'started' end
function IsPlayerAceAllowed() return false end
dofile('bnd_cook/server.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function call(n, ...) local r1, r2 local args = { ... } CB[n](args[1], function(a, b) r1, r2 = a, b end, table.unpack(args, 2)) return r1, r2 end
local function finish(s) source = s EV['bnd_cook:server:finish']() end
local st = Config.Restaurants[1].stations[1]

-- 식당: 멀리서는 안 돼요
pos[1] = vector3(0, 0, 0)
check(not call('bnd_cook:server:recipes', 1, 'restaurant', 1), '멀리서 레시피 목록 거절')
pos[1] = vector3(st.x, st.y, st.z)
local ok, list = call('bnd_cook:server:recipes', 1, 'restaurant', 1)
check(ok and #list == 2 and list[1].can and list[2].can, '식당: 레시피 2개 · 재료 있음')
-- 버거 요리
check(call('bnd_cook:server:start', 1, 'burger', 'restaurant', 1), '버거 시작')
now = now + 3 finish(1)
check(inv[1].burger == nil and inv[1].meat == 2, '시간 안 됐으면 실패 · 재료 그대로')
check(call('bnd_cook:server:start', 1, 'burger', 'restaurant', 1), '다시 시작')
now = now + 10 finish(1)
check(inv[1].burger == 1 and inv[1].bread == 0 and inv[1].meat == 0, '완성: 재료 쓰고 버거 1개')
-- 재료 부족
check(not call('bnd_cook:server:start', 1, 'burger', 'restaurant', 1), '재료 없으면 시작 거절')
-- 자리 떠나면 실패
inv[1] = { bread = 1, meat = 2 }
call('bnd_cook:server:start', 1, 'burger', 'restaurant', 1)
pos[1] = vector3(0, 0, 0) now = now + 20 finish(1)
check(inv[1].burger == nil and inv[1].meat == 2, '자리 떠나면 실패')
-- 가방 꽉 참 → 재료 돌려줌
pos[1] = vector3(st.x, st.y, st.z)
full = true call('bnd_cook:server:start', 1, 'burger', 'restaurant', 1) now = now + 20 finish(1)
check(inv[1].burger == nil and inv[1].bread == 1 and inv[1].meat == 2, '가방 꽉 차면 재료 환불')
full = false

-- 집: 가스레인지 옆에서만, 집 레시피만
inside[1] = 'h1' spots.h1 = { vector3(100, 100, 1200) }
pos[1] = vector3(100.5, 100, 1200)
ok, list = call('bnd_cook:server:recipes', 1, 'home', 0)
check(ok and #list == 1 and list[1].id == 'burger', '집: 집 레시피만 (스테이크 없음)')
check(not call('bnd_cook:server:start', 1, 'steak', 'home', 0), '집에서 식당 전용 레시피 거절')
pos[1] = vector3(110, 100, 1200)
check(not call('bnd_cook:server:recipes', 1, 'home', 0), '가스레인지에서 멀면 거절')
inside[1] = nil pos[1] = vector3(100.5, 100, 1200)
check(not call('bnd_cook:server:recipes', 1, 'home', 0), '집 밖이면 거절')
-- 시작 안 하고 finish 만 보내기
inside[1] = 'h1' finish(1)
check(inv[1].burger == nil, '시작 기록 없이 finish 는 무시')

print(('cook: %d/%d 통과'):format(pass, pass + fail))
os.exit(fail == 0 and 0 or 1)
