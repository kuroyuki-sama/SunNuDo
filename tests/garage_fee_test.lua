-- 공영 주차장 원격 주차 요금 = 기본 + km + 차량 가치(차 값 + 튜닝) × 0.2% (최대 30만 + 가치 × 0.5%). 실행: 저장소 맨 위에서 lua5.4 tests/garage_fee_test.lua
local R = 'QBCoreFramework_18F228.base/resources/[custom]/qb-garages/'
local V = {} V.__index = V V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
setmetatable(_G, { __index = function(_, k) if type(k) == 'string' and k:match('^%u') then return function() end end end })
Lang = setmetatable({}, { __index = function() return function() return '' end end })
Locales = {}
dofile(R .. 'config.lua')
local CB = {}
local VAL = { CHEAP = { base = 10000000, tuning = 0, total = 10000000 }, RICH = { base = 500000000, tuning = 500000000, total = 1000000000 } }
exports = setmetatable({}, { __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return { Functions = { CreateCallback = function(n, f) CB[n] = f end } } end, GetShared = function() return {} end,
    GetPlayer = function() return { PlayerData = { citizenid = 'C1' } } end } end
  if r == 'bnd_tuning' then return { VehicleValue = function(_, p) return VAL[p] end } end end, __call = function() end })
function GetResourceState() return 'started' end
local carPos = {}
function GetAllVehicles() local o = {} for k in pairs(carPos) do o[#o + 1] = k end return o end
function DoesEntityExist() return true end
function GetVehicleNumberPlateText(e) return e end
function GetEntityCoords(e) return carPos[e] end
local rows
MySQL = { rawExecute = { await = function() return rows end }, update = function() end, query = { await = function() return {} end } }
dofile(R .. 'server.lua')
local gid = 'pillboxgarage'
local g = Config.Garages[gid].takeVehicle
carPos.CHEAP = vector3(g.x + 2000, g.y, g.z)   -- 2km
carPos.RICH = vector3(g.x + 2000, g.y, g.z)
rows = { { plate = 'CHEAP', state = 0, depotprice = 0, garage = gid }, { plate = 'RICH', state = 0, depotprice = 0, garage = gid } }
local got; CB['qb-garages:server:GetGarageVehicles'](1, function(v) got = v end, gid, 'public')
local c, r = got[1], got[2]
local cfg = Config.SndRemotePark
local ok = 0
local function check(cond, l) if cond then ok = ok + 1 else print('FAIL ' .. l, c.remoteFee, r.remoteFee) os.exit(1) end end
check(c.remoteFee == cfg.Base + 2 * cfg.PerKm + 20000 and c.sndValue == 10000000, '싼 차: 2만 + 2km 3만 + 1000만 × 0.2% = 7만')
check(r.remoteFee == 2050000 and r.sndTuning == 500000000, '10억 차(튜닝 5억 포함): 2만 + 3만 + 200만 = 205만 (최대 530만 안)')
print('garage fee: ' .. ok .. ' passed')
