local EV, USE, sent = {}, {}, {}
local states = { [1] = {}, [2] = { bac = 0.091 } }
function Player(s) return { state = states[s] or {} } end
local jobs = { [1] = { name = 'police', onduty = true }, [2] = { name = 'unemployed' }, [3] = { name = 'police', onduty = true } }
local function P(s) return jobs[s] and { PlayerData = { job = jobs[s], charinfo = { firstname = '철수', lastname = '김' } } } end
local QB = { Functions = { CreateUseableItem = function(n, f) USE[n] = f end, GetPlayer = P, GetQBPlayers = function() return { [1] = P(1), [2] = P(2), [3] = P(3) } end }, Shared = { Items = {} } }
local inv = { breathalyzer = { [1] = true }, lighter = {} }
exports = setmetatable({}, { __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  if r == 'qb-inventory' then return { HasItem = function(_, s, i) return inv[i] and inv[i][s] or false end, RemoveItem = function() return true end } end end })
function RegisterNetEvent(n, f) EV[n] = f end
function AddEventHandler() end
function TriggerClientEvent(n, s, a, b) sent[#sent + 1] = { n = n, s = s, a = a, b = b } end
local pos = { [1] = vector3 and nil }
function GetPlayerPed(s) return s end
function GetEntityCoords(s) return { x = s, y = 0, z = 0, __sub = nil } end
-- 간단 벡터
local V = {} V.__index = V V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
GetEntityCoords = function(s) return setmetatable({ x = s * 0.5, y = 0, z = 0 }, V) end
local veh = { [2] = 99 }
function GetVehiclePedIsIn(p) return veh[p] or 0 end
function GetPedInVehicleSeat(v) return 2 end
function GetVehicleNumberPlateText() return 'AB12CD34' end
function GetResourceState() return 'missing' end
dofile('bnd_drunk/config.lua'); dofile('bnd_drunk/server.lua')
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
_G.source = 1; EV['bnd_drunk:server:measure'](2)
check(sent[1] and sent[1].s == 1 and sent[1].a.bac == 0.091 and sent[1].a.verdict:find('취소') and sent[1].a.me == 'officer', '경찰 화면 → 0.091 면허 취소')
check(sent[2] and sent[2].s == 2 and sent[2].a.phase == 'result' and sent[2].a.me == 'subject', '대상 화면에도 결과')
sent = {}; _G.source = 1; EV['bnd_drunk:server:measureStart'](2)
check(#sent == 2 and sent[2].s == 2 and sent[2].a.phase == 'blow', '측정 시작하면 대상도 측정기 화면')
sent = {}; EV['bnd_drunk:server:measureCancel']()
check(#sent == 2 and sent[2].a.phase == 'cancel', '취소하면 둘 다 닫힘')
sent = {}; _G.source = 2; EV['bnd_drunk:server:measure'](1)
check(#sent == 0 or (sent[1].a.phase == 'cancel'), '경찰 아니면 측정 못 함')
sent = {}; _G.source = 3; EV['bnd_drunk:server:measure'](2)
check(#sent == 0 or (sent[1].a.phase == 'cancel'), '측정기 없으면 못 함')
sent = {}; _G.source = 2; EV['bnd_drunk:server:report']({ street = '알타 스트리트', car = '술탄', color = '파랑' })
local n = 0 for _, m in ipairs(sent) do if m.n == 'bnd_drunk:client:alert' then n = n + 1 check(m.a.plate == 'AB******', '번호판 일부만') end end
check(n == 2, '출근 경찰 2명에게 신고 ' .. n)
sent = {}; EV['bnd_drunk:server:report']({})
check(#sent == 0, '쿨타임 동안 재신고 안 됨')
states[1].bac = 0.01; sent = {}; _G.source = 1; veh[1] = 5; EV['bnd_drunk:server:report']({})
check(#sent == 0, '기준 미만이면 신고 안 됨')
print(('drunk: %d passed, %d failed'):format(pass, fail))
