-- bnd_pandora 서버 시험: 작업대 제작 · 약품 쓰기 · 리미트 오버 · 소생 팩. 실행: 저장소 맨 위에서 lua5.4 tests/pandora_test.lua
local R = 'QBCoreFramework_18F228.base/resources/'
local V = {} V.__index = V
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
dofile(R .. '[custom]/bnd_pandora/config.lua')

-- 실제 아이템 목록 (있는 이름만 쓰는지)
local ok, items = pcall(function()
  local env = setmetatable({ QBCore = { Shared = {} }, QBShared = {} }, { __index = _G })
  assert(loadfile(R .. '[qb]/qb-core/shared/items.lua', 't', env))()
  return env.QBCore.Shared.Items or env.QBShared.Items
end)
assert(ok and items, items)

local ms, now = 100000, 1000
os.time = function() return now end
function GetGameTimer() return ms end
local pos, inv, full, KVP = {}, {}, false, {}
local function mk(cid, gang) local P P = { PlayerData = { citizenid = cid, gang = { name = gang }, metadata = { stress = 10 } }, Functions = { SetMetaData = function(k, v) P.PlayerData.metadata[k] = v end } } return P end
local Ps = { [1] = mk('A', 'pandora'), [2] = mk('B', 'none'), [3] = mk('C', 'ug1') }
for s, P in pairs(Ps) do P.PlayerData.source = s inv[s] = {} end
local CB, EV, USE, CMD, sent, down = {}, {}, {}, {}, {}, {}
local QB = { Shared = { Items = items, Gangs = { ug1 = { label = '미친개 청소부' }, none = { label = '없음' } } },
  Functions = { CreateCallback = function(n, f) CB[n] = f end, GetPlayer = function(s) return Ps[s] end, GetQBPlayers = function() return Ps end, CreateUseableItem = function(n, f) USE[n] = f end },
  Commands = { Add = function(n, _, _, _, f) CMD[n] = f end } }
local benchSaved
exports = setmetatable({}, { __call = function(_, n, f) EV['x:' .. n] = f end, __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end, GetShared = function() return QB.Shared.Gangs end } end
  if r == 'bnd_illegal' then return { OwnerOf = function(_, id) return id == 'pandora' and OWNER or nil end } end
  if r == 'bnd_death' then return { IsDown = function(_, s) return down[s] == true end } end
  if r == 'bnd_dev' then return { CfgSetValue = function(_, _, p, v) assert(p == 'Bench.Coords') benchSaved = v end } end
  if r == 'qb-inventory' then return {
    GetItemCount = function(_, s, it) return inv[s][it] or 0 end,
    RemoveItem = function(_, s, it, n) if (inv[s][it] or 0) < n then return false end inv[s][it] = inv[s][it] - n return true end,
    AddItem = function(_, s, it, n, _, _, why) assert(items[it], it) if full and why ~= 'bnd_pandora:refund' then return false end inv[s][it] = (inv[s][it] or 0) + n return true end } end
end })
function RegisterNetEvent(n, f) EV[n] = f end
AddEventHandler = RegisterNetEvent
function TriggerClientEvent(n, s, ...) sent[#sent + 1] = { n = n, s = s, a = { ... } } end
function GetPlayerPed(s) return s end
function GetEntityCoords(s) return pos[s] end
function GetEntityHeading() return 0.0 end
function GetResourceState() return 'started' end
function GetCurrentResourceName() return 'bnd_pandora' end
function GetResourceKvpString(k) return KVP[k] end
function SetResourceKvp(k, v) KVP[k] = v end
function DeleteResourceKvp(k) KVP[k] = nil end
function CreateThread() end
function SetTimeout(_, f) f() end
dofile(R .. '[custom]/bnd_pandora/server.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function call(n, s, ...) local a, b CB[n](s, function(x, y) a, b = x, y end, ...) return a, b end
local function ev(n, s, ...) source = s EV[n](...) end
local function last(n) for i = #sent, 1, -1 do if sent[i].n == n then return sent[i].a[1], sent[i].a[2] end end end
local function give(s, item) for _, r in ipairs(Config.Recipes) do if r.item == item then for _, p in ipairs(r.parts) do inv[s][p.item] = (inv[s][p.item] or 0) + p.count end return r end end end

for _, r in ipairs(Config.Recipes) do
  check(items[r.item], '아이템 있음 ' .. r.item)
  for _, p in ipairs(r.parts) do check(items[p.item], '재료 아이템 있음 ' .. p.item) end
end
local b = Config.Bench.Coords
local at, far = vector3(b.x, b.y - 1.0, b.z + 1.0), vector3(0, 0, 0)
for s = 1, 3 do pos[s] = at end

-- 권한 · 거리
check(call('bnd_pandora:server:open', 1), '판도라 조직원은 열 수 있음')
check(not call('bnd_pandora:server:open', 2), '시민은 못 엶')
check(not call('bnd_pandora:server:open', 3), '다른 갱단은 못 엶')
OWNER = 'ug1'
check(call('bnd_pandora:server:open', 3), '인수한 갱단은 열 수 있음')
OWNER = nil
check(not call('bnd_pandora:server:open', 3), '인수 취소하면 못 엶')
pos[1] = far check(not call('bnd_pandora:server:open', 1), '멀면 못 엶') pos[1] = at

-- 제작 4종
for _, r in ipairs(Config.Recipes) do
  inv[1] = {}
  check(not call('bnd_pandora:server:start', 1, r.item), '재료 없으면 거절 ' .. r.item)
  give(1, r.item)
  check(call('bnd_pandora:server:start', 1, r.item), '시작 ' .. r.item)
  ms = ms + r.seconds * 1000
  ev('bnd_pandora:server:finish', 1)
  local left = 0 for _, p in ipairs(r.parts) do left = left + inv[1][p.item] end
  check(inv[1][r.item] == 1 and left == 0, '완성 · 재료 소모 ' .. r.item)
  ev('bnd_pandora:server:finish', 1)
  check(inv[1][r.item] == 1, '시작 없이 완성 못 함')
end
-- 빨리 끝내기 · 자리 떠나기 · 가방 꽉 참
local function try(before) inv[1] = {} give(1, 'h_patch') call('bnd_pandora:server:start', 1, 'h_patch') before() ev('bnd_pandora:server:finish', 1) full = false pos[1] = at return not inv[1].h_patch and inv[1].bandage == 3 and inv[1].beehive == 1 and inv[1].chem_reagent == 1 end
check(try(function() ms = ms + 1000 end), '시간 안 지나면 실패 · 재료 그대로')
check(try(function() ms = ms + 10000 pos[1] = far end), '자리 떠나면 실패 · 재료 그대로')
check(try(function() ms = ms + 10000 full = true end), '가방 꽉 차면 재료 환불')

-- 쓰기
local function use(s, item, wait) USE[item](s) ms = ms + (wait or 2000) ev('bnd_pandora:server:used', s) end
inv[2] = { recovery_syringe = 2, h_patch = 1, limit_over_patch = 3, revive_kit = 1 }
use(2, 'recovery_syringe', 100) check(inv[2].recovery_syringe == 2, '너무 빨리 쓰면 무시')
use(2, 'recovery_syringe') check(inv[2].recovery_syringe == 1 and last('bnd_pandora:client:heal') == 'recovery_syringe', '회복 주사 (조직원이 아니어도)')
use(2, 'h_patch') check(inv[2].h_patch == 0 and last('bnd_pandora:client:heal') == 'h_patch', 'H-패치')
ev('bnd_pandora:server:used', 2) check(inv[2].recovery_syringe == 1, '사용 없이 효과 못 받음')

-- 리미트 오버
use(2, 'limit_over_patch')
local on, add = last('bnd_pandora:client:limit')
check(inv[2].limit_over_patch == 2 and on == true and add == 60, '최대 체력 +60')
use(2, 'limit_over_patch') check(inv[2].limit_over_patch == 2, '효과 중에는 또 못 씀')
now = now + 599 LimitTick() check(last('bnd_pandora:client:limit') == true, '10분 전에는 유지')
now = now + 1 LimitTick()
check(last('bnd_pandora:client:limit') == false and Ps[2].PlayerData.metadata.stress == 30, '10분 뒤 끝 · 스트레스 +20')
now = now + 599 use(2, 'limit_over_patch') check(inv[2].limit_over_patch == 2, '쿨타임 20분')
now = now + 1 use(2, 'limit_over_patch') check(inv[2].limit_over_patch == 1, '20분 뒤 다시 가능')
ev('bnd_death:server:downed', 2, 2)
check(last('bnd_pandora:client:limit') == false and Ps[2].PlayerData.metadata.stress == 50, '쓰러지면 끝 · 스트레스 +20')

-- 소생 팩
check(EV['x:UseReviveKit'](2) == true and inv[2].revive_kit == 0, '소생 팩 자동 사용')
check(EV['x:UseReviveKit'](2) == false, '없으면 안 써짐')
-- 자리 옮기기
CMD.pandorabench(1) check(benchSaved and math.abs(benchSaved.y - (at.y + 1.0)) < 0.01 and benchSaved.w == 180.0, '작업대 옮기기')

print(('pandora: %d passed, %d failed'):format(pass, fail))
if fail > 0 then os.exit(1) end
