-- bnd_illegal 서버 시험: 인수 조건 · 인수 · 포기 · 해체 · 저장. 실행: 저장소 맨 위에서 lua5.4 tests/illegal_test.lua
local R = 'QBCoreFramework_18F228.base/resources/[custom]/bnd_illegal/'
dofile(R .. 'config.lua')
local KVP, CB, CMD, EX, near, rep = {}, {}, {}, {}, true, {}
json = { encode = function(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end, decode = function(t) return t end }
function GetResourceKvpString(k) return KVP[k] end
function SetResourceKvp(k, v) KVP[k] = v end
function TriggerClientEvent() end
print = (function(p) return function(s) if not tostring(s):find('bnd_illegal') then p(s) end end end)(print)
local Gangs = { none = { label = '없음' }, a = { label = '미친개 청소부' }, b = { label = '비파' } }
local function mk(gang, boss, cash) local P P = { PlayerData = { gang = { name = gang, label = Gangs[gang].label, isboss = boss }, money = { cash = cash }, charinfo = {} } }
  P.Functions = { RemoveMoney = function(t, n) if P.PlayerData.money[t] < n then return false end P.PlayerData.money[t] = P.PlayerData.money[t] - n return true end } return P end
local Ps = { [1] = mk('a', false, 150e6), [2] = mk('a', true, 150e6), [3] = mk('b', true, 150e6), [4] = mk('none', false, 150e6) }
for i = 1, 4 do rep[i] = -1200 end
local QB = { Shared = { Items = {}, Gangs = Gangs }, Commands = { Add = function(n, _, _, _, f) CMD[n] = f end },
  Functions = { GetPlayer = function(s) return Ps[s] end, GetQBPlayers = function() return Ps end, CreateCallback = function(n, f) CB[n:match('%w+$')] = f end } }
exports = setmetatable({}, { __call = function(_, n, f) EX[n] = f end, __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end, GetShared = function() return Gangs end } end
  if r == 'bnd_underground' then return { NearBroker = function() return near end, GetRep = function(_, s) return rep[s] end } end
end })
dofile(R .. 'server.lua')
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function call(n, s, id) local r CB[n](s, function(x) r = x end, id) return r end
local cost = Config.Businesses[1].cost
near = false check(call('open', 1) == nil and not call('buy', 1, 'pandora').ok, '멀면 안 됨') near = true
check(#call('open', 1).list == 7 and call('open', 1).list[1].can, '목록 7개 · 조건 충족')
check(not call('buy', 4, 'pandora').ok, '갱단 없으면 안 됨')
rep[1] = -999 check(not call('buy', 1, 'pandora').ok, '극악이 아니면 안 됨') rep[1] = -1000
Ps[1].PlayerData.money.cash = cost - 1 check(not call('buy', 1, 'pandora').ok and Ps[1].PlayerData.money.cash == cost - 1, '돈 부족') Ps[1].PlayerData.money.cash = 150e6
check(not call('buy', 1, 'whisper').ok and not call('buy', 1, 'zzz').ok, '준비 중 · 없는 사업체는 안 됨')
check(EX.OwnerOf('pandora') == nil, '아직 주인 없음')
local r = call('buy', 1, 'pandora')
check(r.ok and r.data.list[1].mine and Ps[1].PlayerData.money.cash == 150e6 - cost and EX.OwnerOf('pandora') == 'a', '인수 (보스가 아니어도) · 돈 차감')
check(not call('buy', 3, 'pandora').ok and Ps[3].PlayerData.money.cash == 150e6, '다른 갱단은 못 뺏음')
Config.Businesses[2].ready = true Config.Businesses[2].cost = 1000
check(not call('buy', 2, 'smuggle').ok, '갱단마다 하나만')
check(not call('drop', 1, 'pandora').ok and not call('drop', 3, 'pandora').ok, '보스 아님 · 남의 갱단은 포기 못 함')
dofile(R .. 'server.lua') check(EX.OwnerOf('pandora') == 'a', '재시작해도 유지')
check(call('drop', 2, 'pandora').ok and EX.OwnerOf('pandora') == nil, '보스가 포기')
call('buy', 2, 'pandora') Gangs.a = nil
check(EX.OwnerOf('pandora') == nil and call('buy', 3, 'pandora').ok and EX.OwnerOf('pandora') == 'b', '해체되면 다른 갱단이 인수')
CMD.illegalowner(1, { 'pandora', 'none' }) check(EX.OwnerOf('pandora') == nil, '관리자: 없애기')
CMD.illegalowner(1, { '판도라연구소', '비파' }) check(EX.OwnerOf('pandora') == 'b', '관리자: 이름으로 정하기')
print(('illegal: %d passed, %d failed'):format(pass, fail))
if fail > 0 then os.exit(1) end
