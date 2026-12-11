-- qb-vehiclekeys 스크립트 차 열쇠 테스트 (resources/[qb] 에서 실행: lua5.4 ../../../tests/vehiclekeys_test.lua)
local V = {} V.__index = V
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
local function vec(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
Config = { PersistentKeys = true }
Lang = { t = function(_, k) return k end }
local EV, added, notes = {}, {}, 0
local clock = 0
function GetGameTimer() return clock end
function Wait(ms) clock = clock + ms end
function CreateThread(f) f() end
local players = {}
local function mk(id) local P = { PlayerData = { citizenid = 'C' .. id, metadata = {} } }
  P.SetMetaData = function(k, v) P.PlayerData.metadata[k] = v end return P end
players[1], players[2] = mk(1), mk(2)
local QB = { Functions = {}, Commands = { Add = function() end } }
function QB.Functions.CreateCallback() end
exports = setmetatable({}, { __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end, GetShared = function() return {} end, GetPlayer = function(_, id) return players[id] end } end
  return setmetatable({}, { __index = function() return function() end end })
end, __call = function() end })
function RegisterNetEvent(n, f) EV[n] = f end
function AddEventHandler() end
function TriggerClientEvent(n, s, a) if n == 'qb-vehiclekeys:client:AddKeys' then added[#added + 1] = { s = s, p = a } elseif n == 'QBCore:Notify' then notes = notes + 1 end end
local ppos = { [1] = vec(0, 0, 0), [2] = vec(500, 0, 0) }
function GetPlayerPed(s) return s end
local cars = {}
function NetworkGetEntityFromNetworkId(n) local c = cars[n] if c and clock >= (c.seenAt or 0) then return n end return 0 end
function DoesEntityExist(e) return cars[e] ~= nil end
function GetVehicleNumberPlateText(e) local c = cars[e] if clock >= (c.plateAt or 0) then return c.plate .. '   ' end return 'RANDOM12' end
function NetworkGetEntityOwner(e) return cars[e].owner end
function GetEntityCoords(e) if type(e) == 'number' and cars[e] then return cars[e].pos end return ppos[e] end
dofile('qb-vehiclekeys/server.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local ask = EV['qb-vehiclekeys:server:AcquireSpawnedKeys']
local function step() clock = clock + 1000 end

-- 1. 내가 만든 차가 40m 떨어져 있어도 받아요 (예전 7.5m 제한 때문에 실패하던 경우)
_G.source = 1
cars[11] = { plate = 'WORK1234', owner = 1, pos = vec(40, 0, 0) }
ask(11, 'WORK1234')
check(#added == 1 and added[1].p == 'WORK1234', '내가 만든 40m 밖 차도 열쇠 받음')

-- 2. 서버가 늦게 알고 번호판도 늦게 맞을 때: 기다렸다가 맞는 번호판으로
step(); cars[12] = { plate = 'POL1234', owner = 1, pos = vec(2, 0, 0), seenAt = clock + 700, plateAt = clock + 1400 }
ask(12, 'POL1234')
check(#added == 2 and added[2].p == 'POL1234', '늦게 맞춰진 번호판도 기다렸다가 그 번호판으로 줌')

-- 3. 3초가 지나도 번호판이 다르면 안 줘요 (엉뚱한 번호판으로 저장 안 함)
step(); cars[13] = { plate = 'RENT0001', owner = 1, pos = vec(2, 0, 0), plateAt = clock + 99999 }
ask(13, 'RENT0001')
check(#added == 2, '번호판이 끝까지 다르면 안 줌')

-- 4. 남의 차 · 멀리 있음 → 안 줘요
step(); _G.source = 2
cars[14] = { plate = 'ABC123', owner = 1, pos = vec(0, 0, 0) }
ask(14, 'ABC123')
check(#added == 2, '남이 만든 차가 멀리 있으면 안 줌')

-- 5. 남의 차라도 7.5m 안이면 예전처럼 받아요 (qb 원래 규칙)
step(); ppos[2] = vec(3, 0, 0)
ask(14, 'ABC123')
check(#added == 3 and added[3].s == 2, '7.5m 안이면 예전처럼 받음')

-- 6. 이미 열쇠가 있으면 다시 안 줘요 (알림 두 번 막기)
step(); local n = notes
ask(14, 'ABC123')
check(#added == 3 and notes == n, '이미 있는 열쇠는 다시 안 줌')

-- 7. 너무 잦은 요청 · 이상한 값은 무시
_G.source = 1
cars[15] = { plate = 'FAST01', owner = 1, pos = vec(1, 0, 0) }
step(); ask(15, 'FAST01'); ask(15, 'FAST01')
check(#added == 4, '0.3초 안의 두 번째 요청은 무시')
step(); ask('15', 'FAST01'); ask(15, 12345); ask(15, 'TOOLONGPLATE')
check(#added == 4, '숫자 아닌 netId · 글자 아닌 번호판 · 9글자 이상 번호판 무시')

print(('vehiclekeys: %d passed, %d failed'):format(pass, fail))
