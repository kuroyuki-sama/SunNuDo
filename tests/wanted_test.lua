local V = {} V.__index = V V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
dofile('bnd_police/config.lua')
local now = 1000 os.time = function() return now end
local sent, EX, threads = {}, {}, {}
local function mk(id, job, lvl) return { PlayerData = { source = id, citizenid = 'C' .. id, job = job and { name = job, onduty = true, grade = { level = lvl or 0 } } or { name = 'unemployed' }, charinfo = { lastname = '김', firstname = tostring(id) }, metadata = {} } } end
local Ps = { [1] = mk(1, 'police', 1), [2] = mk(2, 'police', 4), [3] = mk(3) }
local QB = { Functions = { GetPlayer = function(s) return Ps[tonumber(s)] end, GetQBPlayers = function() return Ps end, CreateCallback = function() end }, Commands = { Add = function() end } }
exports = setmetatable({}, { __index = function(_, r) if r == 'qb-core' then return { GetCoreObject = function() return QB end } end end, __call = function(_, n, f) EX[n] = f end })
function RegisterNetEvent() end function AddEventHandler() end
function TriggerClientEvent(n, s, a) sent[#sent + 1] = { n = n, s = s, a = a } end
function GetPlayerPed(s) return s end function GetEntityCoords() return vector3(0, 0, 0) end function GetPlayerName(s) return Ps[s] and 'p' end
function GetVehiclePedIsIn() return 0 end function GetResourceState() return 'missing' end
function CreateThread(f) threads[#threads + 1] = f end function SetTimeout() end function Wait() coroutine.yield() end
dofile('bnd_police/server.lua')
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local ok, why = EX.WantedRequest(1, 3, '강도', 30)
check(ok and why == 'requested', '순경 요청 → 승인 대기')
local L = EX.WantedList()
check(#L.requests == 1 and #L.wanted == 0, '요청 목록에 있음')
check(EX.WantedDecide(1, L.requests[1].id, true) == false, '순경은 승인 못 함')
check(EX.WantedDecide(2, L.requests[1].id, true) == true, '청장 승인')
L = EX.WantedList()
check(#L.wanted == 1 and L.wanted[1].left == 1800 and L.wanted[1].approvedBy == '김2', '수배 중 30분')
local tracked = false for _, m in ipairs(sent) do if m.n == 'bnd_police:client:alert' then tracked = true end end
check(tracked, '경찰에게 추적 알림')
check(EX.WantedRequest(1, 3, '또', 30) == false, '이미 수배 중이면 요청 불가')
check(EX.WantedClear(1, 'C3') == true, '요청한 순경은 해제 가능')
check(#EX.WantedList().wanted == 0, '해제됨')
local ok2, w2 = EX.WantedRequest(2, 3, '청장 직권', 10)
check(ok2 and w2 == 'issued' and #EX.WantedList().wanted == 1, '청장이 내리면 바로 수배')
_G.BND_WantedClearByCid('C3', '구금')
check(#EX.WantedList().wanted == 0, '구금되면 수배 해제')
print(('wanted: %d passed, %d failed'):format(pass, fail))
