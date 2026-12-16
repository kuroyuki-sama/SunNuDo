local V = {} V.__index = V V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
dofile('bnd_police/config.lua')
local EV, CB, CMD, sent, now = {}, {}, {}, {}, 1000
os.time = function() return now end
local pos = { [1] = vector3(461, -989, 24.9), [2] = vector3(462, -989, 24.9), [3] = vector3(0, 0, 0) }
local function mk(id, job, cuffed) local P = { PlayerData = { source = id, citizenid = 'C' .. id, job = job, charinfo = { firstname = '수' .. id, lastname = '김' }, metadata = { ishandcuffed = cuffed }, items = { { name = 'weapon_pistol', type = 'weapon', amount = 1, slot = 1 } } } }
  P.PlayerData.money = { bank = 0 }
  P.Functions = { SetMetaData = function(k, v) P.PlayerData.metadata[k] = v end, AddMoney = function(_, a) P.PlayerData.money.bank = P.PlayerData.money.bank + a end } return P end
local Ps = { [1] = mk(1, { name = 'police', onduty = true }), [2] = mk(2, { name = 'unemployed' }, true), [3] = mk(3, { name = 'unemployed' }, true) }
local removed = 0
Added = {}
local QB = { Functions = { GetPlayer = function(s) return Ps[s] end, GetQBPlayers = function() return Ps end, CreateCallback = function(n, f) CB[n] = f end }, Commands = { Add = function(n, _, _, _, f) CMD[n] = f end } }
exports = setmetatable({}, { __index = function(_, r) if r == 'qb-core' then return { GetCoreObject = function() return QB end } end if r == 'qb-inventory' then return { RemoveItem = function() removed = removed + 1 return true end, AddItem = function(_, s, n) Added[#Added + 1] = { s = s, n = n } return true end } end end, __call = function() end })
function RegisterNetEvent(n, f) EV[n] = f end
local handlers = {}
function AddEventHandler(n, f) handlers[n] = f end
function TriggerClientEvent(n, s, a, b) sent[#sent + 1] = { n = n, s = s, a = a, b = b } end
function GetPlayerPed(s) return s end
function GetEntityCoords(s) return pos[s] end
function GetPlayerName(s) return Ps[s] and ('p' .. s) end
function GetEntityHeading() return 0 end
function GetResourceState() return 'missing' end
function CreateThread(f) end
local timers = {} function SetTimeout(_, f) timers[#timers + 1] = f end
dofile('bnd_police/jail_server.lua')
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local res; CB['bnd_police:server:jailCandidates'](1, function(r) res = r end)
check(res.ok and #res.list == 1 and res.list[1].id == 2, '접수 데스크 근처 수갑 찬 사람만 목록')
_G.source = 1; EV['bnd_police:server:jail'](2, 999, '음주운전')
check(Ps[2].PlayerData.metadata.bnd_jail and Ps[2].PlayerData.metadata.bnd_jail.minutes == 60, '최대 60분으로 맞춤')
check(Ps[2].PlayerData.metadata.ishandcuffed == false, '수갑 풀림')
check(removed == 1, '무기 압수')
check(#Added == 1 and Added[1].s == 1 and Added[1].n == 'weapon_pistol', '압수한 무기는 구금한 경찰 가방으로')
check(Ps[1].PlayerData.money.bank == 2000000, '구금 포상금 200만원')
for _, f in ipairs(timers) do f() end
local gotJail = false for _, m in ipairs(sent) do if m.n == 'bnd_police:client:jail' and m.s == 2 then gotJail = m.a.left == 3600 end end
check(gotJail, '유치장으로 보냄 · 남은 3600초')
_G.source = 1; EV['bnd_police:server:jail'](3, 5, 'x')
check(not Ps[3].PlayerData.metadata.bnd_jail, '멀리 있는 사람은 구금 안 됨')
_G.source = 2; Ps[2].PlayerData.metadata.ishandcuffed = true; EV['bnd_police:server:jail'](1, 5, 'x')
check(not Ps[1].PlayerData.metadata.bnd_jail, '경찰 아니면 구금 못 함')
sent = {}; CMD.unjail(1, { '2' })
local rel = false for _, m in ipairs(sent) do if m.n == 'bnd_police:client:release' and m.s == 2 then rel = m.a ~= nil end end
check(rel and Ps[2].PlayerData.metadata.bnd_jail == false, '/unjail 로 일찍 풀기')
-- 재접속: 남은 시간 있음
Ps[3].PlayerData.metadata.bnd_jail = { untilT = now + 120, cell = 2, reason = 'r', officer = 'o', minutes = 5 }
timers = {}; sent = {}; handlers['QBCore:Server:PlayerLoaded'](Ps[3]); for _, f in ipairs(timers) do f() end
local back = false for _, m in ipairs(sent) do if m.n == 'bnd_police:client:jail' and m.s == 3 then back = m.a.left == 120 and m.a.cell == 2 end end
check(back, '다시 접속하면 남은 시간으로 유치장')
-- 샌디 경찰서 접수 자리에서 구금 → 미션로우 유치장 칸으로
local sb = Config.Jail.OtherBookings[1]
Ps[4] = mk(4, { name = 'unemployed' }, true)
pos[1], pos[4] = vector3(sb.x + 0.5, sb.y, sb.z), vector3(sb.x + 1, sb.y, sb.z)
CB['bnd_police:server:jailCandidates'](1, function(r) res = r end)
check(res.ok and #res.list == 1 and res.list[1].id == 4, '샌디 접수 자리 근처 용의자 목록')
timers = {}; sent = {}; _G.source = 1; EV['bnd_police:server:jail'](4, 10, '샌디에서 체포')
for _, f in ipairs(timers) do f() end
local toMR = false for _, m in ipairs(sent) do if m.n == 'bnd_police:client:jail' and m.s == 4 then toMR = Config.Jail.Cells[m.a.cell] ~= nil end end
check(Ps[4].PlayerData.metadata.bnd_jail and toMR, '샌디에서 구금해도 미션로우 유치장 칸으로')
check(Ps[1].PlayerData.money.bank == 4000000, '다른 사람 구금 → 포상금 또')
pos[1] = vector3(1000, 1000, 0)
CB['bnd_police:server:jailCandidates'](1, function(r) res = r end)
check(not res.ok, '접수 자리가 아니면 못 함')
-- 접수 데스크에서 풀어 주기 (4번은 샌디에서 구금된 상태)
local mr = Config.Jail.Booking
pos[1] = vector3(mr.x, mr.y, mr.z)
CB['bnd_police:server:jailedList'](1, function(r) res = r end)
local found = false for _, p in ipairs(res.list or {}) do if p.src == 4 then found = true end end
check(res.ok and found, '접수 데스크에서 구금된 사람 목록 (다른 경찰서에서 구금한 사람도)')
Ps[1].PlayerData.job.onduty = false
CB['bnd_police:server:jailedList'](1, function(r) res = r end)
check(not res.ok, '퇴근한 경찰은 목록 못 봄')
sent = {}; _G.source = 1; EV['bnd_police:server:unjail'](4)
check(Ps[4].PlayerData.metadata.bnd_jail, '퇴근한 경찰은 못 풀어 줌')
Ps[1].PlayerData.job.onduty = true
pos[1] = vector3(1000, 1000, 0); EV['bnd_police:server:unjail'](4)
check(Ps[4].PlayerData.metadata.bnd_jail, '접수 데스크가 아니면 못 풀어 줌')
pos[1] = vector3(mr.x, mr.y, mr.z); sent = {}; EV['bnd_police:server:unjail'](4)
local freed = false for _, m in ipairs(sent) do if m.n == 'bnd_police:client:release' and m.s == 4 then freed = m.a ~= nil end end
check(freed and Ps[4].PlayerData.metadata.bnd_jail == false, '출근한 경찰이 데스크에서 풀어 줌')
print(('jail: %d passed, %d failed'):format(pass, fail))
