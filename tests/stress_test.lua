-- bnd_drunk 스트레스 풀기 테스트 (resources/[custom] 에서 실행: lua5.4 ../../../tests/stress_test.lua)
local V = {} V.__index = V
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
local function vec(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
local EV, notes, now = {}, {}, 1000
os.time = function() return now end
local states = { [1] = { bac = 0 } }
function Player(s) return { state = states[s] } end
local P1 = { PlayerData = { source = 1, metadata = { stress = 50 }, job = { name = 'unemployed' } } }
P1.Functions = { SetMetaData = function(k, v) P1.PlayerData.metadata[k] = v end }
local QB = { Functions = { CreateUseableItem = function() end, GetPlayer = function(s) return s == 1 and P1 or nil end, GetQBPlayers = function() return {} end }, Shared = { Items = {} } }
exports = setmetatable({}, { __index = function(_, r) if r == 'qb-core' then return { GetCoreObject = function() return QB end } end end })
function RegisterNetEvent(n, f) EV[n] = f end
function AddEventHandler() end
function TriggerClientEvent(n, s, a) if n == 'QBCore:Notify' then notes[#notes + 1] = a end end
local pos, inCar = vec(0, 0, 0), 0
function GetPlayerPed(s) return s end
function GetEntityCoords() return pos end
function GetVehiclePedIsIn() return inCar end
function GetResourceState() return 'missing' end
dofile('bnd_drunk/config.lua'); dofile('bnd_drunk/server.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function stress() return P1.PlayerData.metadata.stress end
_G.source = 1
local calm = EV['bnd_drunk:server:calm']

calm('rest')
check(stress() == 50 - Config.RestStress, '가만히 쉬면 스트레스가 풀림')
now = now + 5; calm('rest')
check(stress() == 48, '너무 자주 보내면 무시')
now = now + Config.RestSeconds; calm('rest')
check(stress() == 46, '계속 쉬면 또 풀림')
now = now + Config.RestSeconds; pos = vec(20, 0, 0); calm('rest')
check(stress() == 46, '자리를 옮겼으면 안 풀림')
now = now + Config.RestSeconds; inCar = 5; calm('rest')
check(stress() == 46, '차 안에서는 안 풀림')
inCar = 0

-- 술
calm('drink')
check(stress() == 46, '취기가 안 올랐으면 (안 마셨으면) 안 풀림')
now = now + 10; states[1].bac = 0.03; calm('drink')
check(stress() == 46 - Config.DrinkStress, '술 한 잔에 스트레스가 풀림')
now = now + 10; states[1].bac = 0.06; calm('drink')
check(stress() == 46 - 2 * Config.DrinkStress, '두 잔째도 풀림')
now = now + 10; states[1].bac = 0.09; calm('drink')
check(stress() == 46 - 2 * Config.DrinkStress and notes[#notes]:find('많이 취해서'), '취함(0.08)을 넘으면 더 안 풀림')
-- 많이 깬 뒤에 다시 마시면 풀림
now = now + 60 * 15; states[1].bac = 0.03; calm('drink')
check(stress() == 46 - 3 * Config.DrinkStress, '술이 깬 뒤에 다시 마시면 풀림')
P1.PlayerData.metadata.stress = 0; now = now + 60; states[1].bac = 0.05; calm('drink')
check(stress() == 0, '스트레스는 0 아래로 안 내려감')

print(('stress: %d passed, %d failed'):format(pass, fail))
