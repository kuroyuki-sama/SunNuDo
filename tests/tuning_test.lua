-- 튜닝샵 값 · 결제 시험. 실행: 저장소 맨 위에서 lua5.4 tests/tuning_test.lua
local V = {} V.__index = V V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
local R = 'QBCoreFramework_18F228.base/resources/[custom]/bnd_tuning/'
dofile(R .. 'config.lua') dofile(R .. 'price.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end

-- 값
check(BndTuningPartCost(280000000, 'engine', 3) == 112000000 and BndTuningPartCost(1e9, 'engine', 3) == 200000000, '슈퍼카 엔진 4단계 = 40% · 최고 2억')
check(BndTuningPartCost(2500000, 'engine', 0) == 1000000, '싼 차는 최저값')
check(BndTuningPartCost(0, 'engine', 0) == 1000000, '모르는 차는 UnknownCarPrice')
check(BndTuningPartCost(280000000, 'engine', -1) == 0, '순정은 무료')
check(BndTuningPartCost(280000000, 'engine', 4) == nil, '없는 단계 거부')
check(BndTuningPartCost(280000000, 'engine', 1.5) == nil, '소수 단계 거부')
check(BndTuningPartCost(280000000, 'turbo', 'yes') == nil, '켜기 값은 true/false 만')
check(BndTuningPartCost(1, 'color1', 27) == 300000 and BndTuningPartCost(1, 'color1', 999) == nil, '색은 목록에 있는 것만')
check(BndTuningPartCost(1, 'tint', 1) == 1000000 and BndTuningPartCost(1, 'tint', 6) == nil, '틴트는 목록에 있는 것만')
check(BndTuningCost(13000000, { engine = 1, turbo = true, color1 = 0 }) == 2080000 + 2600000 + 300000, '장바구니 합계')
check(BndTuningPartCost(1e9, 'armor', 1) == 200000000 and BndTuningPartCost(2e8, 'armor', 0) == 50000000 and BndTuningPartCost(1e9, 'armor', 2) == nil and BndTuningPartCost(1, 'armor', 0) == 20000000, '방탄은 1 · 2단계만 · 비싸게')
check(BndTuningCost(13000000, { engine = 1, hacked = 1 }) == nil, '모르는 부품 있으면 전부 거부')

-- 튜닝 가치 (색 빼고 · 지금 값으로)
check(BndTuningValue(13000000, { modEngine = 1, modTurbo = true, color1 = 27, windowTint = 1, modArmor = 4 }) == 2080000 + 2600000 + 1000000 + 20000000
  and BndTuningValue(13000000, { modEngine = -1, modTurbo = false, windowTint = 0 }) == 0 and BndTuningValue(1, nil) == 0, '튜닝 가치 (엔진 2 · 터보 · 틴트 · 예전 방탄 5단계 = 2단계 값)')

-- 서버 결제
local shop = Config.Shops[1].pos
local P = { PlayerData = { citizenid = 'C1', money = { bank = 5340000, cash = 0 } } }
P.Functions = { RemoveMoney = function(t, a) if P.PlayerData.money[t] < a then return false end P.PlayerData.money[t] = P.PlayerData.money[t] - a return true end }
local CB = {}
local QB = { Shared = { Vehicles = { blista = { price = 13000000 } } }, Functions = { GetPlayer = function() return P end, CreateCallback = function(n, f) CB[n] = f end }, Commands = { Add = function() end } }
local EXP = {}
exports = setmetatable({}, { __index = function(_, r) if r == 'qb-core' then return { GetCoreObject = function() return QB end } end end, __call = function(_, n, f) EXP[n] = f end })
json = { decode = function(t) return t == 'TUNED' and { modEngine = 1, modTurbo = true } or nil end }
local owner, driver, carPos = 'C1', 5, vector3(shop.x + 1, shop.y, shop.z)
MySQL = { single = { await = function(q, a) if q:find('mods') then return a[1] == 'MYCAR001' and { vehicle = 'blista', mods = 'TUNED' } or nil end if a[1] == 'MYCAR001' and a[2] == owner then return { vehicle = 'blista' } end end } }
function RegisterNetEvent() end function AddEventHandler() end function TriggerClientEvent() end
function GetPlayerPed() return 5 end function NetworkGetEntityFromNetworkId() return 9 end function DoesEntityExist() return true end
function GetPedInVehicleSeat() return driver end function GetEntityCoords() return carPos end
function GetVehicleNumberPlateText() return 'MYCAR001' end function GetPlayerName() return 'p' end
dofile(R .. 'server.lua')

local vv = EXP.VehicleValue('MYCAR001 ')
check(vv and vv.base == 13000000 and vv.tuning == 2080000 + 2600000 and vv.total == 13000000 + 4680000 and EXP.VehicleValue('NOPE') == nil, 'VehicleValue: 차 값 + 저장된 튜닝')
local r; CB['bnd_tuning:server:pay'](1, function(x) r = x end, 9, { engine = 1, turbo = true })
check(r.ok and r.cost == 4680000 and P.PlayerData.money.bank == 660000, '결제: 서버가 다시 계산')
CB['bnd_tuning:server:pay'](1, function(x) r = x end, 9, { engine = 3 })
check(not r.ok and P.PlayerData.money.bank == 660000, '돈 모자라면 안 빠짐')
owner = 'C2'
CB['bnd_tuning:server:pay'](1, function(x) r = x end, 9, { color1 = 0 })
check(not r.ok and P.PlayerData.money.bank == 660000, '남의 차 거부')
owner, driver = 'C1', 0
CB['bnd_tuning:server:pay'](1, function(x) r = x end, 9, { color1 = 0 })
check(not r.ok, '운전석이 아니면 거부')
driver, carPos = 5, vector3(0, 0, 0)
CB['bnd_tuning:server:pay'](1, function(x) r = x end, 9, { color1 = 0 })
check(not r.ok, '튜닝샵 밖이면 거부')

print(('tuning: %d passed, %d failed'):format(pass, fail))
