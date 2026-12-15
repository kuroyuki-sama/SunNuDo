-- ATM: 드릴 → 해킹 → 돈 (bnd_crime). [custom] 에서 lua5.4 ../../../tests/atm_test.lua
local V = {} V.__index = V V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
function vector2(x, y) return setmetatable({ x = x, y = y, z = 0 }, V) end
dofile('bnd_crime/config.lua')
local EV, sent, now, cash = {}, {}, 1000, 0
os.time = function() return now end
local P = { PlayerData = { source = 1, citizenid = 'C1', job = { name = 'unemployed' }, metadata = {}, items = { { name = 'drill', amount = 1, slot = 1, info = {} } } },
  Functions = { AddMoney = function(_, n) cash = cash + n end, SetMetaData = function() end, GetItemByName = function() return { amount = 1 } end } }
local Cop = { PlayerData = { source = 2, job = { name = 'police', type = 'leo', onduty = true }, metadata = {}, items = {} }, Functions = {} }
local Ps = { [1] = P, [2] = Cop }
local QB = setmetatable({ Functions = { GetPlayer = function(s) return Ps[s] end, GetQBPlayers = function() return Ps end, CreateCallback = function() end, CreateUseableItem = function() end },
  Commands = { Add = function() end }, Shared = { Items = {} } }, { __index = function() return {} end })
exports = setmetatable({}, { __index = function(_, r) if r == 'qb-core' then return { GetCoreObject = function() return QB end } end return setmetatable({}, { __index = function() return function() return true end end }) end, __call = function() end })
function RegisterNetEvent(n, f) EV[n] = f end
function AddEventHandler() end
function TriggerClientEvent(n, s, a, b, c) sent[#sent + 1] = { n = n, s = s, a = a, b = b, c = c } end
function TriggerEvent() end
function GetPlayerPed(s) return s end
local at = vector3(100, 100, 30)
function GetEntityCoords() return at end
function GetPlayerName() return 'p' end
function GetResourceState() return 'missing' end
function GetCurrentResourceName() return 'bnd_crime' end
function GetResourceKvpString() return nil end
function SetResourceKvp() end
function CreateThread() end
json = { decode = function() return nil end, encode = function() return "{}" end }
function SetTimeout() end
function GetSelectedPedWeapon() return 0 end
MySQL = setmetatable({}, { __index = function() return setmetatable({}, { __index = function() return function() end end, __call = function() end }) end })
dofile('bnd_crime/server/main.lua')
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function last() return sent[#sent] end
_G.source = 1
EV['bnd_crime:server:holdDrill'](true)
EV['bnd_crime:server:atmStart']({ x = 100, y = 100, z = 30 })
local m = last()
check(m.n == 'bnd_crime:client:atmLoot' and m.b == true, '먼저 드릴 진행 막대')
EV['bnd_crime:server:atmLoot']()
check(last().n ~= 'bnd_crime:client:atmHack', '드릴 시간이 안 지났으면 해킹 안 나옴')
-- 다시 (세션이 지워졌으니 쿨타임 피해서 새 플레이어처럼)
now = now + 100000
EV['bnd_crime:server:atmStart']({ x = 100, y = 100.5, z = 30 })
now = now + Config.Atm.DrillSeconds
EV['bnd_crime:server:atmLoot']()
m = last()
check(m.n == 'bnd_crime:client:atmHack' and #m.a == Config.Atm.HackLength, '드릴 끝 → 해킹')
check(cash == 0, '해킹 전엔 돈 없음')
EV['bnd_crime:server:atmHackResult'](m.a)
check(cash >= Config.Atm.Dirty[1] * 10000 and cash <= Config.Atm.Dirty[2] * 10000, '해킹 성공 → 돈')
-- 실패
now = now + 100000; cash = 0
EV['bnd_crime:server:atmStart']({ x = 100, y = 101, z = 30 })
now = now + Config.Atm.DrillSeconds
EV['bnd_crime:server:atmLoot']()
local wrong = {} for i, v in ipairs(last().a) do wrong[i] = v % 4 + 1 end
EV['bnd_crime:server:atmHackResult'](wrong)
check(cash == 0, '해킹 틀리면 돈 없음')
print(('atm_test: %d pass, %d fail'):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
