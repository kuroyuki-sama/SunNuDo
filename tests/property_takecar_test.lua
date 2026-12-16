-- 부동산 MDT '차 꺼내기' 서버 쪽 시험. 실행: 저장소 맨 위에서 lua5.4 tests/property_takecar_test.lua
local R = 'QBCoreFramework_18F228.base/resources/[custom]/bnd_property/'
local V = {} V.__index = V V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
setmetatable(_G, { __index = function(_, k) if type(k) == 'string' and k:match('^%u') then return function() end end end })   -- 안 쓰는 FiveM 함수는 빈 함수
dofile(R .. 'config.lua')
local pid = next(Config.Properties)
local E = Config.Properties[pid].entrance
local P = { PlayerData = { citizenid = 'C1', money = { bank = 0, cash = 0 }, license = 'l', charinfo = {} } }
local CB, sent, pedPos = {}, {}, vector3(E.x + 10, E.y, E.z)
local cars = { { plate = 'IN000001', vehicle = 'blista', state = 1, depotprice = 0, fuel = 50, engine = 900, body = 800 },
  { plate = 'OUT00001', vehicle = 'blista', state = 0, depotprice = 0 }, { plate = 'DEP00001', vehicle = 'blista', state = 1, depotprice = 500 } }
local function find(p) for _, c in ipairs(cars) do if c.plate == p then return c end end end
local VEH = { blista = { name = 'Blista', brand = 'Dinka' } }
local QB = {   -- 진짜처럼 Shared 없음 (GetCoreObject({ 'Functions', 'Commands' }))
  Functions = { CreateCallback = function(n, f) CB[n] = f end, GetPlayer = function() return P end, SetPlayerBucket = function() end }, Commands = { Add = function() end } }
exports = setmetatable({}, { __index = function(_, r) return { GetCoreObject = function() return QB end, GetPlayer = function() return P end, GetShared = function(_, k) return k == 'Vehicles' and VEH or nil end } end, __call = function() end })
local updates = {}
MySQL = { query = { await = function(q) if q:find('state = 0') then local o = {} for _, c in ipairs(cars) do if c.state == 0 and c.depotprice == 0 then o[#o + 1] = c end end return o end if q:find('player_vehicles') then return cars end return {} end }, single = { await = function(q, a)
  if q:find('player_vehicles') then local c = find(a[1]) return c and a[2] == 'C1' and c or nil end
  if q:find('bnd_property_ownership') then return a[1] == pid and { property_id = pid, citizenid = 'C1' } or nil end end },
  scalar = { await = function() end }, update = { await = function(q, a) if q:find('player_vehicles') then updates[#updates + 1] = { q = q, a = a } local c = find(a[#a - 1]) if c then c.state = 1 end end end }, insert = { await = function() end }, ready = function() end }
function GetPlayerPed() return 1 end function GetEntityCoords() return pedPos end
function TriggerClientEvent(n, s, d) sent[#sent + 1] = { n = n, d = d } end
local NET = {} function CreateThread() end function RegisterNetEvent(n, f) NET[n] = f end function AddEventHandler() end
dofile(R .. 'server.lua')
-- 캐시: 이 사람이 pid 주인 (refreshCache 는 스레드라 직접)
local up = 1 while true do local n, v = debug.getupvalue(CB['bnd_property:server:mdt'], up) if not n then break end
  if n == 'Cache' then v[pid] = { citizenid = 'C1', locked = true, allowed = {}, furniture = {} } end up = up + 1 end

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function rpc(n, d) local r CB['bnd_property:server:mdt'](1, function(x) r = x end, n, d or {}) return r end

local l = rpc('cars')
check(l.ok and #l.cars == 3 and l.cars[1].name == 'Dinka Blista' and l.cars[1].plate == 'IN000001' and l.cars[1].ok and not l.cars[2].ok, '차 목록 · 꺼낼 수 있는 차 먼저')
check(not rpc('takeCar', { plate = 'OUT00001' }).ok and not rpc('takeCar', { plate = 'DEP00001' }).ok and not rpc('takeCar', { plate = 'NOPE' }).ok, '밖 · 견인소 · 남의 차 거부')
pedPos = vector3(E.x + 500, E.y, E.z)
check(not rpc('takeCar', { plate = 'IN000001' }).ok, '집에서 멀면 거부')
pedPos = vector3(E.x + 10, E.y, E.z)
local t = rpc('takeCar', { plate = 'IN000001' })
check(t.ok and sent[#sent].n == 'bnd_property:client:takeCar' and sent[#sent].d.plate == 'IN000001' and sent[#sent].d.fuel == 50, '꺼내기 → 게임에 자리 찾기 요청')
check(not rpc('takeCar', { plate = 'IN000001' }).ok, '연달아 누르면 거부')
-- 차 넣기: 집 앞 빈 내 차 → 차고 (모양 저장)
local ent = { pos = vector3(E.x + 5, E.y, E.z), plate = 'OUT00001', alive = true }
function NetworkGetEntityFromNetworkId(n) return n == 77 and 77 or 0 end
function DoesEntityExist(e) return e == 77 and ent.alive end
function GetEntityType() return 2 end
function GetPedInVehicleSeat() return 0 end
function GetVehicleNumberPlateText() return ent.plate .. ' ' end
function DeleteEntity() ent.alive = false end
local realCoords = GetEntityCoords
function GetEntityCoords(e) if e == 77 then return ent.pos end return pedPos end
json = { encode = function() return '{"plate":"OUT00001"}' end }
local pk = rpc('parkCar')
check(pk.ok and sent[#sent].n == 'bnd_property:client:parkCar', '차 넣기 → 게임에 내 차 찾기 요청')
ent.pos = vector3(E.x + 100, E.y, E.z)
_G.source = 1 NET['bnd_property:server:parkCar'](77, { plate = 'OUT00001' }, 50, 900, 800)
check(ent.alive and find('OUT00001').state == 0, '집에서 먼 차는 안 넣어요')
ent.pos = vector3(E.x + 5, E.y, E.z)
NET['bnd_property:server:parkCar'](77, { plate = 'OUT00001' }, 50, 900, 800)
check(not ent.alive and find('OUT00001').state == 1 and updates[#updates].q:find('mods'), '집 앞 차 → 차고 · 모양 저장 · 차 지움')
print(('property takecar: %d passed, %d failed'):format(pass, fail))
