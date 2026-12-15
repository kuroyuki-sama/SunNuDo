-- bnd_portal 서버 테스트 (resources/[custom] 에서 실행: lua5.4 ../../../tests/portal_test.lua)
local V = {} V.__index = V
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
dofile('bnd_portal/config.lua')
local EV, sent, now = {}, {}, 1000
os.time = function() return now end
local md = {}
local P1 = { PlayerData = { metadata = md } }
local QB = { Functions = { GetPlayer = function(s) return s == 1 and P1 or nil end }, Commands = { Add = function() end } }
-- FiveM 처럼: 다른 모드 export 는 첫 칸(self)을 버려요 (res:Fn(x) 로 불러야 x 가 가요)
local function proxy(fns) return setmetatable({}, { __index = function(_, k) local f = fns[k] return f and function(_, ...) return f(...) end end }) end
local hideoutAllow, casinoAllow = {}, {}
exports = setmetatable({}, { __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  if r == 'bnd_hideout' then return proxy({ CanEnter = function(src) return hideoutAllow[src] == true end }) end
  if r == 'bnd_casino' then return proxy({ CanEnterPenthouse = function(src) if casinoAllow[src] then return true end return false, '카지노 주인 조직만 (테스트)' end }) end
end })
function RegisterNetEvent(n, f) EV[n] = f end
function AddEventHandler() end
function GetResourceState(r) return (r == 'bnd_hideout' or r == 'bnd_casino') and 'started' or 'missing' end
function TriggerClientEvent(n, s, a) sent[#sent + 1] = { n = n, s = s, a = a } end
local pos, inCar = Config.Portals[1].a.at, 0
function GetPlayerPed(s) return s end
function GetEntityCoords() return pos end
function GetVehiclePedIsIn() return inCar end
dofile('bnd_portal/server.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function last() return sent[#sent] end
local use = EV['bnd_portal:server:use']
_G.source = 1

use(1, 'a')
check(last().n == 'bnd_portal:client:go' and last().a.x == 922.51 and last().a.w == 145.43, '펜트하우스(a) → 카지노 앞(b) 도착 자리')
now = now + 1; use(1, 'a')
check(last().n == 'bnd_portal:client:denied', '대기 시간 안에는 거절')
now = now + 5; pos = Config.Portals[1].b.at; use(1, 'b')
check(last().n == 'bnd_portal:client:denied', '카지노 앞(b) → 펜트하우스(a): 주인 조직이 아니면 거절')
casinoAllow[1] = true; now = now + 5; use(1, 'b')
check(last().n == 'bnd_portal:client:go' and last().a.x == 980.83, '카지노 앞(b) → 펜트하우스(a): 주인 조직이면 들어감 (플레이어 번호가 감)')
casinoAllow[1] = false
now = now + 5; use(1, 'a')
check(last().n == 'bnd_portal:client:denied', '포탈에서 멀면 거절 (b 에 서서 a 를 씀)')
now = now + 5; md.ishandcuffed = true; use(1, 'b')
check(last().n == 'bnd_portal:client:denied', '수갑 차면 거절')
md.ishandcuffed = false; now = now + 5; inCar = 7; use(1, 'b')
check(last().n == 'bnd_portal:client:denied', '차 안이면 거절')
inCar = 0; now = now + 5; use(9, 'b'); use(1, 'c')
check(last().n == 'bnd_portal:client:denied', '없는 포탈 · 쪽은 거절')

-- 6 샌디 해안 병원: 누구나 정문 ↔ 검시소 실내
now = now + 5; pos = Config.Portals[6].a.at; use(6, 'a')
check(last().n == 'bnd_portal:client:go' and last().a.x == Config.Portals[6].b.arrive.x, '샌디 병원 정문(a) → 병원 실내(b)')
now = now + 5; pos = Config.Portals[6].b.at; use(6, 'b')
check(last().n == 'bnd_portal:client:go' and last().a.x == Config.Portals[6].a.arrive.x, '병원 실내(b) → 샌디 정문(a)')

-- 5 언더그라운드: 밖(a)에서 들어갈 때 bnd_hideout:CanEnter(src) 에 플레이어 번호가 가야 해요
now = now + 5; pos = Config.Portals[5].a.at; use(5, 'a')
check(last().n == 'bnd_portal:client:denied', '언더그라운드: 허락 안 되면 거절')
hideoutAllow[1] = true; now = now + 5; use(5, 'a')
check(last().n == 'bnd_portal:client:go' and last().a.x == Config.Portals[5].b.arrive.x, '언더그라운드: 허락되면 들어감 (export 에 플레이어 번호가 감)')
hideoutAllow[1] = false; now = now + 5; pos = Config.Portals[5].b.at; use(5, 'b')
check(last().n == 'bnd_portal:client:go', '언더그라운드: 나갈 때는 안 막음')

print(('portal: %d passed, %d failed'):format(pass, fail))
