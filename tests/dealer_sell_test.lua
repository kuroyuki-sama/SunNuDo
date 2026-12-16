-- 차 팔기 (딜러에게 · 다른 사람에게) 서버 시험. 실행: 저장소 맨 위에서 lua5.4 tests/dealer_sell_test.lua
local V = {} V.__index = V V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
dofile('QBCoreFramework_18F228.base/resources/[custom]/bnd_dealer/config.lua')
local D = Config.Dealers.south.pos
local near = vector3(D.x + 2, D.y, D.z)

local function mkP(cid, bank, cash)
  local P = { PlayerData = { citizenid = cid, license = 'lic-' .. cid, charinfo = { lastname = cid, firstname = '' }, money = { bank = bank, cash = cash } } }
  P.Functions = { RemoveMoney = function(t, a) if P.PlayerData.money[t] < a then return false end P.PlayerData.money[t] = P.PlayerData.money[t] - a return true end,
    AddMoney = function(t, a) P.PlayerData.money[t] = P.PlayerData.money[t] + a end }
  return P
end
local Ps = { [1] = mkP('S', 0, 0), [2] = mkP('B', 5000000, 0) }
local pedPos = { [1] = near, [2] = near }

-- 차: net 10 = 내 blista, net 11 = 남의 차
local hash = function(s) local h = 0 for i = 1, #s do h = (h * 31 + s:byte(i)) % 4294967296 end return h end
function joaat(s) return hash(s) end
local cars = { [10] = { plate = 'MYCAR001', model = hash('blista'), pos = near, alive = true }, [11] = { plate = 'OTHER001', model = hash('blista'), pos = near, alive = true } }
local db = { MYCAR001 = { citizenid = 'S', vehicle = 'blista' }, OTHER001 = { citizenid = 'X', vehicle = 'blista' } }

MySQL = { single = { await = function(_, a) local r = db[a[1]] if r and r.citizenid == a[2] then return { vehicle = r.vehicle } end end },
  update = { await = function(q, a)
    if q:find('^DELETE') then local r = db[a[1]] if r and r.citizenid == a[2] then db[a[1]] = nil return 1 end return 0 end
    local r = db[a[3]] if r and r.citizenid == a[4] then r.citizenid = a[1] return 1 end return 0 end },
  scalar = { await = function() end }, insert = { await = function() end } }

local CB, EV, notes = {}, {}, {}
local VEH = { blista = { name = 'Blista', brand = 'Dinka', price = 13000000 } }
for _, t in ipairs(Config.Lineup) do for _, c in ipairs(t.cars) do VEH[c.model] = { name = c.model, brand = 'B', price = 1, category = 'sports' } end end
local QB = { Shared = { Vehicles = VEH },
  Functions = { GetPlayer = function(s) return Ps[s] end, GetQBPlayers = function() return Ps end, CreateCallback = function(n, f) CB[n] = f end }, Commands = { Add = function() end } }
exports = setmetatable({}, { __index = function(_, r) if r == 'qb-core' then return { GetCoreObject = function() return QB end } end end })
function RegisterNetEvent(n, f) EV[n] = f end function AddEventHandler() end
function TriggerClientEvent(n, s, m) if n == 'QBCore:Notify' then notes[#notes + 1] = m end end
function GetPlayerPed(s) return s end
function GetEntityCoords(e) if e >= 10 then return cars[e].pos end return pedPos[e] end
function NetworkGetEntityFromNetworkId(n) return cars[n] and n or 0 end
function DoesEntityExist(e) return cars[e] ~= nil and cars[e].alive end
function GetEntityType() return 2 end
function GetPedInVehicleSeat() return 0 end
function GetVehicleNumberPlateText(e) return cars[e].plate .. ' ' end
function GetEntityModel(e) return cars[e].model - 4294967296 end   -- 서버가 부호 있는 해시를 줘도 같아야 해요
function DeleteEntity(e) cars[e].alive = false end
function GetPlayerName() return 'p' end function GetResourceState() return 'missing' end
function GetResourceKvpInt() return 0 end
dofile('QBCoreFramework_18F228.base/resources/[custom]/bnd_dealer/server.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end

local list; CB['bnd_dealer:server:myCars'](1, function(r) list = r end, 'south', { 10, 11 })
check(#list == 1 and list[1].plate == 'MYCAR001' and list[1].sell == 6500000, '근처 내 차만 · 판 값 50%')

_G.source = 1
EV['bnd_dealer:server:offer']('south', 10, 2, 3000000)
_G.source = 2
EV['bnd_dealer:server:answer'](true)
check(db.MYCAR001.citizenid == 'B' and Ps[2].PlayerData.money.bank == 2000000 and Ps[1].PlayerData.money.bank == 3000000, '사람끼리: 돈 · 명의 이동')

_G.source = 1
EV['bnd_dealer:server:sell']('south', 10)
check(cars[10].alive and db.MYCAR001, '이제 남의 차라 못 팜')

_G.source = 2
EV['bnd_dealer:server:sell']('south', 10)
check(not cars[10].alive and not db.MYCAR001 and Ps[2].PlayerData.money.bank == 8500000, '새 주인이 딜러에게 팜')

EV['bnd_dealer:server:sell']('south', 11)
check(cars[11].alive and db.OTHER001.citizenid == 'X', '남의 차 거부')

-- 돈 모자란 사람: 명의 그대로
cars[12] = { plate = 'MYCAR002', model = hash('blista'), pos = near, alive = true } db.MYCAR002 = { citizenid = 'S', vehicle = 'blista' }
Ps[2].PlayerData.money.bank = 10
_G.source = 1 EV['bnd_dealer:server:offer']('south', 12, 2, 1000000)
_G.source = 2 EV['bnd_dealer:server:answer'](true)
check(db.MYCAR002.citizenid == 'S' and Ps[2].PlayerData.money.bank == 10, '돈 모자라면 거래 안 됨')

-- 딜러에서 멀면 못 팜
pedPos[1] = vector3(D.x + 100, D.y, D.z)
_G.source = 1 EV['bnd_dealer:server:sell']('south', 12)
check(cars[12].alive and db.MYCAR002, '딜러에서 멀면 못 팜')

-- 정해진 목록 (Config.Lineup): 12대 · 등급별 값 범위 · 값 순서 · 되팔 때도 판매소 값
local cat; CB['bnd_dealer:server:catalog'](1, function(r) cat = r end, 'north')
local inRange = #cat.cars == 12 and cat.fixed
for i, c in ipairs(cat.cars) do
  local lo, hi = table.unpack(i <= 4 and { 5e7, 8e7 } or i <= 8 and { 1e8, 2e8 } or { 5e8, 1e9 })
  if c.price < lo or c.price > hi or (i > 1 and c.price < cat.cars[i - 1].price) then inRange = false end
end
check(inRange, '판매 차 12대 · 4/4/4 등급 값 범위')
pedPos[1] = near
cars[13] = { plate = 'MYCAR003', model = hash('sultan'), pos = near, alive = true } db.MYCAR003 = { citizenid = 'S', vehicle = 'sultan' }
local l2; CB['bnd_dealer:server:myCars'](1, function(r) l2 = r end, 'south', { 13 })
check(l2[1] and l2[1].sell == 25000000, '되팔기 = 판매소 값 × 50%')

print(('dealer sell: %d passed, %d failed'):format(pass, fail))
