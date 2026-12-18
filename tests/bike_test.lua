-- 자전거 대여 (따릉이식 시간 요금). [custom] 에서 lua5.4 ../../../tests/bike_test.lua
function vector3(x, y, z) return { x = x, y = y, z = z } end
function vector4(x, y, z, w) return { x = x, y = y, z = z, w = w } end
dofile('bnd_bike/config.lua')
local REAL_UNIT = Config.Unit
Config.Unit = 10   -- 아래 계산 시험은 10분 단위 기준
local EV, EXP, KVP, now, bank, sent = {}, {}, {}, 1000, 0, {}
os.time = function() return now end
local P = { PlayerData = { source = 1, citizenid = 'C1' }, Functions = { RemoveMoney = function(_, n) bank = bank - n return true end } }
local QB = { Functions = { GetPlayer = function(s) return s == 1 and P or nil end, CreateCallback = function() end }, Commands = { Add = function() end } }
exports = setmetatable({}, { __index = function(_, r) return { GetCoreObject = function() return QB end } end, __call = function(_, n, f) EXP[n] = f end })
local handlers = {}
function RegisterNetEvent(n, f) EV[n] = f end
function AddEventHandler(n, f) handlers[n] = f end
function TriggerClientEvent(n, s, a) sent[#sent + 1] = { n = n, a = a } end
local st = Config.Stations[1].coords
local pos = { x = st.x, y = st.y, z = st.z }
function GetPlayerPed(s) return s end
function GetEntityCoords(e) return e == 99 and pos or pos end
function GetEntityHeading() return 0 end
function GetResourceKvpString() return nil end
function GetResourceKvpInt(k) return KVP[k] or 0 end
function SetResourceKvpInt(k, v) KVP[k] = v end
function DeleteResourceKvp(k) KVP[k] = nil end
function SetResourceKvp() end
local bikeAlive = true
function NetworkGetEntityFromNetworkId() return 99 end
function DoesEntityExist() return bikeAlive end
function DeleteEntity() bikeAlive = false end
function GetEntityModel() return 'cruiser' end
function GetHashKey(m) return m end
json = { decode = function() return nil end, encode = function() return '' end }
dofile('bnd_bike/server/main.lua')
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
check(BikeCost(2000, 30) == 2000, '30초도 처음 10분 요금')
check(BikeCost(2000, 600) == 2000, '딱 10분 = 한 번')
check(BikeCost(2000, 601) == 4000, '10분 1초 = 두 번')
check(BikeCost(2000, 99999) == 2000 * 24, '240분 넘으면 안 올라가요')
_G.source = 1
EV['bnd_bike:server:rent'](1)
check(bank == 0 and sent[1].n == 'bnd_bike:client:spawn', '빌릴 때는 돈 안 냄')
EV['bnd_bike:server:spawned'](5)
check(EXP.PhoneStatus(1).renting.fee == 2000, '앱: 지금 요금')
now = now + 25 * 60
EV['bnd_bike:server:return']()
check(bank == -6000, '25분 = 3번 (6,000원, 계좌 마이너스 가능)')
-- 자전거 없이 반납: 자전거가 없어져도 대여소에서 반납 (분실 요금 없음)
bikeAlive = true; bank = 0
EV['bnd_bike:server:rent'](1); EV['bnd_bike:server:spawned'](5)
bikeAlive = false; now = now + 5 * 60
EV['bnd_bike:server:return']()
check(bank == -2000, '자전거 없이도 반납 (이용 요금만)')
check(sent[#sent - 1].n == 'bnd_bike:client:returned', '반납하면 클라이언트 기록 지움')
-- 잃어버림: 다시 빌리면 분실 요금
bikeAlive = true; bank = 0
EV['bnd_bike:server:rent'](1); EV['bnd_bike:server:spawned'](5)
bikeAlive = false; now = now + 5 * 60
EV['bnd_bike:server:rent'](1)
check(bank == -(2000 + Config.LostFee), '잃어버리면 요금 + 분실 요금')
-- 나가면 다음 접속 때
EV['bnd_bike:server:spawned'](5); bikeAlive = true; bank = 0; now = now + 11 * 60
handlers.playerDropped()
check(KVP['owed:C1'] == 4000 and bank == 0, '나가면 빚으로 남김')
handlers['QBCore:Server:PlayerLoaded'](P)
check(bank == -4000 and not KVP['owed:C1'], '다시 들어오면 빠짐')
check(EXP.PhoneLost(1).ok == false, '빌린 게 없으면 분실 신고 안 됨')
Config.Unit = REAL_UNIT
check(REAL_UNIT == 1 and BikeCost(2000, 30) == 2000 and BikeCost(2000, 601) == 2000 * 11, '실제 설정: 분당 요금 (10분 1초 = 11분)')
print(('bike_test: %d pass, %d fail'):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
