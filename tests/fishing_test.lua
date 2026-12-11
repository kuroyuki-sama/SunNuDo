-- bnd_work 낚시 테스트 (resources/[custom] 에서 실행: lua5.4 ../../../tests/fishing_test.lua)
local V = {} V.__index = V
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = (a.z or 0) - (b.z or 0) }, V) end
V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
json = { encode = function() return '{}' end, decode = function() return {} end }
dofile('bnd_work/config.lua')

local EV, notes, keys, removed, deleted = {}, {}, {}, {}, {}
INV = {}
local realTime = os.time
local now = 100000
os.time = function() return now end
local clock = 0
function GetGameTimer() return clock end
function Wait(ms) clock = clock + ms end
function CreateThread(f) f() end
function SetTimeout(_, f) f() end
local P1 = { PlayerData = { citizenid = 'C1', money = { cash = 1000000, bank = 0 }, metadata = {}, job = { name = 'unemployed' } } }
P1.Functions = {
  RemoveMoney = function(t, a) if P1.PlayerData.money[t] < a then return false end P1.PlayerData.money[t] = P1.PlayerData.money[t] - a return true end,
  AddMoney = function(t, a) P1.PlayerData.money[t] = P1.PlayerData.money[t] + a return true end,
  SetMetaData = function(k, v) P1.PlayerData.metadata[k] = v end, GetMoney = function(t) return P1.PlayerData.money[t] end,
}
local CB, CMD = {}, {}
local QB = { Functions = { GetPlayer = function(s) return s == 1 and P1 or nil end, CreateCallback = function(n, f) CB[n] = f end }, Commands = { Add = function(n, _, _, _, f) CMD[n] = f end }, Shared = { Items = { fishingrod = { name = 'fishingrod' } } } }
exports = setmetatable({}, { __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  if r == 'qb-inventory' then return { HasItem = function(_, s, i) return INV[i] and INV[i] > 0 end, AddItem = function(_, s, i, n) INV[i] = (INV[i] or 0) + n return true end } end
  if r == 'qb-vehiclekeys' then return { GiveKeys = function(_, s, p) keys[#keys + 1] = { s = s, p = p } end, RemoveKeys = function(_, s, p) removed[#removed + 1] = { s = s, p = p } end } end
  return setmetatable({}, { __index = function() return function() end end })
end })
function RegisterNetEvent(n, f) EV[n] = f end
function AddEventHandler() end
function TriggerClientEvent(n, s, a) if n == 'QBCore:Notify' then notes[#notes + 1] = a end end
function TriggerEvent() end
function GetResourceState() return 'started' end
function GetCurrentResourceName() return 'bnd_work' end
function GetResourceKvpString() return nil end
function SetResourceKvp() end
function LoadResourceFile() return nil end
function SaveResourceFile() end
function GetHashKey(s) return 'H:' .. s end
-- 가짜 차들
local cars = {}  -- [netId] = { model, plate, owner, exists, seenAt }
function NetworkGetEntityFromNetworkId(n) local c = cars[n] if c and clock >= (c.seenAt or 0) then return n end return 0 end
function DoesEntityExist(e) return cars[e] ~= nil and cars[e].exists ~= false end
function GetEntityModel(e) return cars[e].model end
function GetVehicleNumberPlateText(e) local c = cars[e] if clock >= (c.plateAt or 0) then return c.plate .. '  ' end return 'RANDOM12' end
function NetworkGetEntityOwner(e) return cars[e].owner end
function DeleteEntity(e) deleted[#deleted + 1] = e cars[e] = nil end
local job = Config.Jobs.fishing
local hub = job.hub
function GetPlayerPed(s) return s end
local pos = vector3(hub.x, hub.y, hub.z)
function GetEntityCoords(e) if cars[e] then return cars[e].pos or pos end return pos end
dofile('bnd_work/server/main.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
_G.source = 1
local function stock() return tonumber((P1.PlayerData.metadata.bnd_work or {}).fishing) or 0 end
local function at(p) pos = vector3(p.x, p.y, p.z) end
local spot = job.spots[1].pos
local function start() local r, m; CB['bnd_work:server:fishStart'](1, function(a, b) r, m = a, b end, 'fishing') return r, m end
local function done() EV['bnd_work:server:done']('fishing', { x = pos.x, y = pos.y, z = pos.z }) end

check(job.emptyChance == nil, '허탕 확률 없음')
check(#job.spots == 6, '낚시터 6곳 (3곳 x 2)')

-- 낚싯대 없이
at(spot)
local ok, msg = start()
check(not ok and msg:find('낚싯대'), '낚싯대가 없으면 시작 못 함')

-- 낚싯대 사기 (수산 시장 NPC 앞에서)
at(hub)
EV['bnd_work:server:buyRod']('fishing')
check(INV.fishingrod == 1 and P1.PlayerData.money.cash == 1000000 - job.rod.price, '수산 시장에서 낚싯대를 사요')
EV['bnd_work:server:buyRod']('fishing')
check(INV.fishingrod == 1, '이미 있으면 또 안 팔아요')

-- 낚시터 밖
at(hub)
ok, msg = start()
check(not ok and msg:find('낚시터'), '낚시터 밖에서는 못 함')

-- 정상: 시작 → 최소 시간 뒤 성공
at(spot)
ok = start()
check(ok, '낚시터 + 낚싯대면 시작')
now = now + 1; done()
check(stock() == 0, '입질 전(최소 시간 전)에 성공을 보내면 무시')
ok = start(); now = now + 6; done()
check(stock() == 1, '시작하고 시간이 지나 성공하면 물고기 +1 (허탕 없음)')
done()
check(stock() == 1, '시작 기록 없이 또 보내면 무시')

-- 간격
ok, msg = start()
check(not ok, '방금 낚았으면 잠깐 쉬어야 함')
now = now + 10
ok = start(); now = now + 5; done()
check(stock() == 2, '간격이 지나면 또 낚음')

-- 시작은 했는데 낚싯대를 버림
now = now + 10; ok = start(); INV.fishingrod = 0; now = now + 5; done()
check(stock() == 2, '성공 때 낚싯대가 없으면 안 줌')
INV.fishingrod = 1

-- 가방 가득
P1.PlayerData.metadata.bnd_work = { fishing = job.capacity }
now = now + 10; ok, msg = start()
check(not ok and msg:find('가득'), '가방이 가득 차면 시작 못 함')

-- 관리자 /fishpoint (bnd_dev 없음 → 이번 서버 동안)
_G.GetResourceState = function(r) if r == 'bnd_dev' then return 'missing' end return 'started' end
at(vector3(10, 20, 30))
function GetEntityHeading() return 77.0 end
CMD.fishpoint(1, { '3' })
check(job.spots[3].pos.x == 10 and job.spots[3].pos.w == 77.0, '/fishpoint 3 으로 낚시터 자리 바꿈')

print(('fishing: %d passed, %d failed'):format(pass, fail))
