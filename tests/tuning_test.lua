-- 튜닝샵 사업체: 직원이 옆에 있어야 튜닝 · 몫은 옆 직원에게 (bnd_tuning). [custom] 에서 lua5.4 ../../../tests/tuning_test.lua
local V = {} V.__index = V V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
dofile('bnd_tuning/config.lua')
dofile('bnd_tuning/price.lua')

local CB = {}
local money = { [1] = { bank = 1e9, cash = 0 }, [2] = { bank = 0, cash = 0 }, [3] = { bank = 0, cash = 0 } }
local function mk(s) return { PlayerData = { source = s, citizenid = 'C' .. s, money = money[s] },
    Functions = { RemoveMoney = function(t, n) money[s][t] = money[s][t] - n return true end, AddMoney = function(t, n) money[s][t] = money[s][t] + n return true end } } end
local Ps = { [1] = mk(1), [2] = mk(2), [3] = mk(3) }
local biz = {}                                  -- [src] = 사업체 id
local shop = Config.Shops[1].pos
local carAt = vector3(shop.x, shop.y, shop.z)
local pos = { [1] = carAt, [2] = vector3(shop.x + 3, shop.y, shop.z), [3] = vector3(shop.x + 500, shop.y, shop.z) }

local QB = { Functions = { GetPlayer = function(s) return Ps[s] end, CreateCallback = function(n, f) CB[n] = f end },
    Commands = { Add = function() end }, Shared = { Vehicles = { sultan = { price = 100000000 } } } }
exports = setmetatable({}, { __index = function(_, r)
    if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
    if r == 'bnd_group' then return { BusinessOf = function(_, s) return biz[s] end, BusinessDeposit = function() return false end } end
end, __call = function() end })
function TriggerClientEvent() end
function AddEventHandler() end
function print() end
function GetResourceState() return 'started' end
function GetPlayers() return { '1', '2', '3' } end
function GetPlayerPed(s) return 'ped' .. s end
function GetPlayerName() return 'p' end
function NetworkGetEntityFromNetworkId() return 'car' end
function DoesEntityExist() return true end
function GetPedInVehicleSeat() return 'ped1' end
function GetEntityCoords(e) if e == 'car' then return carAt end return pos[tonumber(e:sub(4))] end
function GetVehicleNumberPlateText() return ' ABC123 ' end
MySQL = { single = { await = function() return { vehicle = 'sultan' } end } }
-- exports.bnd_group:BusinessOf(s) 는 콜론 호출이라 첫 인자가 자기 자신이에요
dofile('bnd_tuning/server.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 io.stderr:write('FAIL ' .. l .. '\n') end end
local function pay(cart) local r CB['bnd_tuning:server:pay'](1, function(x) r = x end, 1, cart) return r end
local cart = { engine = 0 }
local cost = BndTuningCost(100000000, cart)

-- 직원 없음 → 못 함
local r = pay(cart)
check(not r.ok and r.error:find('직원'), '직원 없으면 막혀요')
-- 멀리 있는 직원 → 못 함
biz[3] = 'tuning'
check(not pay(cart).ok, '멀리 있는 직원은 안 쳐요')
-- 옆에 직원 → 됨, 몫은 직원 계좌
biz[2] = 'tuning'
r = pay(cart)
check(r.ok and r.cost == cost, '옆 직원 있으면 튜닝')
check(money[1].bank == 1e9 - cost, '손님 돈 빠짐')
check(money[2].bank == math.floor(cost * Config.StaffShare), '직원 몫 들어옴')
-- 손님 본인이 직원 (혼자) → 됨, 몫 없음
biz[2] = nil biz[1] = 'tuning'
local before = money[1].bank
r = pay(cart)
check(r.ok and money[1].bank == before - cost, '직원 본인 차는 혼자 되고 몫 없음')
-- 다른 사업체 직원은 안 쳐요
biz[1] = nil biz[2] = 'rest_1'
check(not pay(cart).ok, '다른 사업체 직원은 안 돼요')

io.write(('tuning_test: %d pass, %d fail\n'):format(pass, fail))
