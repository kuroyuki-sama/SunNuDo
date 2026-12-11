-- bnd_work 일 차 열쇠 테스트 (resources/[custom] 에서 실행: lua5.4 ../../../tests/work_keys_test.lua)
local V = {} V.__index = V
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = (a.z or 0) - (b.z or 0) }, V) end
V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
json = { encode = function() return '{}' end, decode = function() return {} end }
dofile('bnd_work/config.lua')

local EV, notes, keys, removed, deleted = {}, {}, {}, {}, {}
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
local QB = { Functions = { GetPlayer = function(s) return s == 1 and P1 or nil end, CreateCallback = function() end }, Commands = { Add = function() end } }
exports = setmetatable({}, { __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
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
local job = Config.Jobs.garbage
local hub = job.hub
function GetPlayerPed(s) return s end
local pos = vector3(hub.x, hub.y, hub.z)
function GetEntityCoords(e) if cars[e] then return cars[e].pos or pos end return pos end
dofile('bnd_work/server/main.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
_G.source = 1
local truck = 'H:' .. job.vehicle

-- 1. 정상: 차가 6~80m 떨어져 있어도 (예전 7.5m 제한 없이) 열쇠를 받아요
EV['bnd_work:server:routeStart']('garbage')
cars[101] = { model = truck, plate = 'WORK1234', owner = 1, pos = vector3(hub.x + 40, hub.y, hub.z) }
EV['bnd_work:server:routeVehicle'](101, 'WORK1234')
check(#keys == 1 and keys[1].p == 'WORK1234' and keys[1].s == 1, '40m 떨어진 환경미화 차에 열쇠를 줘요')

-- 2. 두 번째 요청은 무시 (다른 차 열쇠 받기 막기)
cars[102] = { model = truck, plate = 'WORK9999', owner = 1 }
EV['bnd_work:server:routeVehicle'](102, 'WORK9999')
check(#keys == 1, '일 하나에 열쇠 요청은 한 번만')

-- 3. 일 끝내기: 서버가 기억한 차를 지우고 열쇠를 회수해요 (손님이 다른 차 번호를 보내도)
cars[101].pos = vector3(hub.x + 5, hub.y, hub.z)
EV['bnd_work:server:routeEnd'](102)
check(deleted[1] == 101 and cars[102] ~= nil, '기억한 일 차(101)만 지우고, 손님이 보낸 다른 차(102)는 안 지워요')
check(removed[1] and removed[1].p == 'WORK1234', '일이 끝나면 열쇠 회수')

-- 4. 서버가 차를 늦게 알고, 번호판도 늦게 맞춰질 때: 기다렸다가 줘요
EV['bnd_work:server:routeStart']('garbage')
cars[201] = { model = truck, plate = 'WORK0001', owner = 1, seenAt = clock + 800, plateAt = clock + 1500 }
EV['bnd_work:server:routeVehicle'](201, 'WORK0001')
check(#keys == 2 and keys[2].p == 'WORK0001', '서버가 늦게 알아도 3초 안이면 열쇠를 줘요')
EV['bnd_work:server:routeQuit'](201)

-- 5. 번호판이 끝까지 다르고, 남이 만든 차면 안 줘요
EV['bnd_work:server:routeStart']('garbage')
cars[301] = { model = truck, plate = 'OTHER123', owner = 7 }
EV['bnd_work:server:routeVehicle'](301, 'WORK5555')
check(#keys == 2, '남의 차 번호판을 적어 보내면 안 줘요')
EV['bnd_work:server:routeQuit'](nil)

-- 6. 다른 모델(일 차가 아님)이면 안 줘요
EV['bnd_work:server:routeStart']('garbage')
cars[401] = { model = 'H:adder', plate = 'WORK4444', owner = 1 }
EV['bnd_work:server:routeVehicle'](401, 'WORK4444')
check(#keys == 2 and notes[#notes]:find('열쇠를 못 줬어요'), '일 차 모델이 아니면 안 줘요')
EV['bnd_work:server:routeQuit'](401)
check(cars[401] ~= nil, '일 차가 아닌 차는 그만둘 때 안 지워요')

-- 7. 이상한 번호판 · 운행 중 아님
EV['bnd_work:server:routeVehicle'](501, 'WORK0002')
EV['bnd_work:server:routeStart']('garbage')
EV['bnd_work:server:routeVehicle'](501, 'POLICE01')
check(#keys == 2, '운행 중이 아니거나 WORK0000 모양이 아니면 무시')

print(('work_keys: %d passed, %d failed'):format(pass, fail))
