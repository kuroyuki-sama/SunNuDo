-- 직업 대표 보너스 (bnd_mdt server/bonus.lua)
Config = {}
dofile('bnd_mdt/config.lua')
local CB, handlers, sent, now, KV = {}, {}, {}, 100000, {}
os.time = function() return now end
local function mk(id, job, grade, boss) local P = { PlayerData = { source = id, citizenid = 'C' .. id, job = { name = job, label = job, isboss = boss, grade = { level = grade, name = boss and '대표' or '직원' } }, charinfo = { firstname = id, lastname = '김' }, money = { bank = 0 } } }
  P.Functions = { AddMoney = function(_, a) P.PlayerData.money.bank = P.PlayerData.money.bank + a end } return P end
local Ps = { [1] = mk(1, 'police', 1, true), [2] = mk(2, 'police', 0, false), [3] = mk(3, 'unemployed', 0, false) }
local QB = { Shared = { Jobs = { police = { grades = { ['0'] = {}, ['1'] = { isboss = true } } } } },
  Functions = { GetPlayer = function(s) return Ps[s] end, GetQBPlayers = function() return Ps end, CreateCallback = function(n, f) CB[n] = f end,
    GetPlayerByCitizenId = function(c) for _, p in pairs(Ps) do if p.PlayerData.citizenid == c then return p end end end } }
exports = setmetatable({}, { __index = function(_, r) if r == 'qb-core' then return { GetCoreObject = function() return QB end } end end, __call = function() end })
MySQL = { query = { await = function() return { { citizenid = 'C9', charinfo = '{"firstname":"9","lastname":"박"}', job = '{"name":"police","grade":{"name":"순경"}}' } } end } }
json = { encode = function(t) return t end, decode = function(s) if type(s) == 'table' then return s end if s == nil or s == '' then error('x') end if s:find('박') then return { firstname = '9', lastname = '박' } end return { name = 'police', grade = { name = '순경' } } end }
function RegisterNetEvent() end
function AddEventHandler(n, f) handlers[n] = f end
function TriggerClientEvent(n, s, a) sent[#sent + 1] = { n = n, s = s, a = a } end
function GetResourceKvpString(k) return KV[k] end
function GetResourceKvpInt(k) return KV[k] or 0 end
function SetResourceKvp(k, v) KV[k] = v end
function SetResourceKvpInt(k, v) KV[k] = v end
function DeleteResourceKvp(k) KV[k] = nil end
local timers = {} function SetTimeout(_, f) timers[#timers + 1] = f end
dofile('bnd_mdt/server/bonus.lua')
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function call(src, d) local r CB['bnd_mdt:server:bonus'](src, function(x) r = x end, d) return r end

local r = call(1, { action = 'list' })
check(r.ok and #r.staff == 3, '대표: 직원 목록 (접속 2 + 미접속 1) ' .. tostring(r.staff and #r.staff))
check(not call(2, { action = 'list' }).ok, '일반 직원은 못 봄')
check(not call(3, { action = 'give', cid = 'C2', amount = 100 }).ok, '시민은 못 줌')
check(not call(1, { action = 'give', cid = 'C2', amount = 4000001 }).ok, '400만원 넘으면 막힘')
check(not call(1, { action = 'give', cid = 'C1', amount = 100 }).ok, '자기 자신 막힘')
check(not call(1, { action = 'give', cid = 'C3', amount = 100 }).ok, '다른 직업 사람 막힘')
r = call(1, { action = 'give', cid = 'C2', amount = 4000000, reason = '수고' })
check(r.ok and Ps[2].PlayerData.money.bank == 4000000, '400만원 지급 → 은행')
check(not call(1, { action = 'give', cid = 'C2', amount = 10 }).ok, '같은 직원 24시간 대기')
now = now + 24 * 3600
check(call(1, { action = 'give', cid = 'C2', amount = 10 }).ok, '24시간 뒤 다시 가능')
r = call(1, { action = 'give', cid = 'C9', amount = 500 })
check(r.ok and not r.online, '미접속 직원은 대기')
local P9 = mk(9, 'police', 0, false)
handlers['QBCore:Server:PlayerLoaded'](P9) for _, f in ipairs(timers) do f() end
check(P9.PlayerData.money.bank == 500, '접속하면 들어옴')
check(#call(1, { action = 'list' }).history == 3, '지급 내역 3건')
print(('bonus: %d passed, %d failed'):format(pass, fail))
