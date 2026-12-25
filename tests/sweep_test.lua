-- bnd_sweep 서버: 자리 저장 · 조건 · 소탕 · 상자 · 실패 · 나가기. 실행: 저장소 맨 위에서 lua5.4 tests/sweep_test.lua
local R = 'QBCoreFramework_18F228.base/resources/[custom]/bnd_sweep/'
local NOW, pass, fail = 1000, 0, 0
os.time = function() return NOW end
local function check(c, m) if c then pass = pass + 1 else fail = fail + 1 print('FAIL: ' .. m) end end
local VM = {}
VM.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, VM) end
VM.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, VM) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, VM) end
local H, C, X, Log, Pos, Bucket, Ents, Bag, Players = {}, {}, {}, {}, {}, {}, {}, {}, {}
json = { encode = function() return '{}' end, decode = function() return {} end }
function RegisterNetEvent(n, f) if f then H[n] = f end end AddEventHandler = RegisterNetEvent
function TriggerClientEvent(n, t, ...) Log[#Log + 1] = { n, t, ... } end
function CreateThread() end function Wait() end function SetTimeout(_, f) f() end
function GetCurrentResourceName() return 'bnd_sweep' end function LoadResourceFile() end function SaveResourceFile() end
function GetResourceState() return 'started' end function GetPlayerName(s) return Players[s] and 'p' .. s end
function GetPlayerPed(s) return s end function GetEntityHeading() return 90.0 end function GetVehiclePedIsIn() return 0 end
function GetEntityCoords(s) local p = Pos[s] return vector3(p.x, p.y, p.z) end
function SetEntityCoords(s, x, y, z) Pos[s] = { x = x, y = y, z = z } end function SetEntityHeading() end
function SetPlayerRoutingBucket(s, b) Bucket[s] = b end function GetPlayerRoutingBucket(s) return Bucket[s] or 0 end
function SetRoutingBucketPopulationEnabled() end function SetRoutingBucketEntityLockdownMode() end
function NetworkGetEntityFromNetworkId(n) return Ents[n] and n or 0 end function DoesEntityExist(e) return Ents[e] ~= nil end
function DeleteEntity(e) Ents[e] = nil end function GetEntityHealth(e) return Ents[e].hp end function GetEntityType() return 1 end
function IsPedAPlayer() return false end function GetEntityRoutingBucket(e) return Ents[e].b end
local Admin, Party, Owner, Full, Revived, Kit = {}, nil, 'g', false, 0, false
local function mk(s, gang) Players[s] = { PlayerData = { citizenid = 'C' .. s, gang = { name = gang } } } Pos[s] = { x = 0, y = 0, z = 0 } Bag[s] = {} end
local QB = { Shared = { Items = { weapon_smg = { label = 'SMG' } } }, Commands = { Add = function(n, _, _, _, f) C[n] = f end },
  Functions = { GetPlayer = function(s) return Players[s] end, GetQBPlayers = function() return Players end, HasPermission = function(s) return Admin[s] or false end } }
exports = setmetatable({}, { __call = function(_, n, f) X[n] = f end, __index = function(_, r) return ({
  ['qb-core'] = { GetCoreObject = function() return QB end },
  bnd_illegal = { OwnerOf = function(_, id) return id == 'gunmaker' and Owner or nil end },
  bnd_party = { GetPartyMembers = function(_, s) return Party or { s } end },
  bnd_death = { Revive = function() Revived = Revived + 1 end },
  bnd_pandora = { UseReviveKit = function() local k = Kit Kit = false return k end },
  ['qb-inventory'] = { AddItem = function(_, s, i, n) if Full then return false end Bag[s][i] = (Bag[s][i] or 0) + n return true end,
    GetItemCount = function(_, s, i) return Bag[s][i] or 0 end, RemoveItem = function(_, s, i, n) Bag[s][i] = Bag[s][i] - n return true end } })[r] end })
local p0 = print print = function(s) if not tostring(s):find('%[bnd_') then p0(s) end end
dofile(R .. 'config.lua') dofile(R .. 'server.lua')
local function ev(n, s, ...) source = s H['bnd_sweep:' .. n](...) end
local function sent(n, t) for i = #Log, 1, -1 do if Log[i][1] == 'bnd_sweep:client:' .. n and Log[i][2] == t then return Log[i] end end end
local function state(s) return sent('state', s)[3] end
local function total(s) local n = 0 for _, v in pairs(Bag[s]) do n = n + v end return n end
local function at(s, p, dx) Pos[s] = { x = p.x + (dx or 0), y = p.y, z = p.z } end
local A = Config.Sites.armory
mk(1, 'g') mk(2, 'g') mk(3, 'x') mk(4, 'pandora') mk(9, 'none') Admin[9] = true

local ok = X.AssignHeistContract(1, 'sweep_armory') check(not ok, '상자 자리 없으면 시작 안 됨')
C.sweepgo(9, { '총기' }) check(#(GetEntityCoords(9) - A.Inside) < 0.1, '/sweepgo')
at(9, A.Inside, 5) C.sweeppoint(9, { 'loot' }) at(9, A.Inside, 8) C.sweeppoint(9, { 'loot' })
at(9, A.Inside, 10) C.sweeppoint(9, { 'guard', 'smg', '300' }) at(9, A.Inside, 12) C.sweeppoint(9, { 'guard' }) C.sweeppoint(9, { 'guard', 'nope' })
local P = sent('points', -1)[3].armory
check(#P.loot == 2 and #P.guards == 2 and P.guards[1].weapon == 'weapon_smg' and P.guards[1].health == 300 and not P.guards[2].weapon, '자리 · 스펙 저장')
C.sweeppoint(9, { 'guard' }) C.sweeppoint(9, { 'undo', 'guard' }) check(#sent('points', -1)[3].armory.guards == 2, 'undo')
C.sweepgo(9, { '총기', '밖' }) C.sweeppoint(9, { 'street' }) check(#sent('points', -1)[3].armory.loot == 2, '길에서 이름 없으면 거절')

check(not X.AssignHeistContract(3, 'sweep_armory'), '다른 갱단은 안 됨') check(not X.AssignHeistContract(4, 'sweep_armory'), '판도라는 총기 창고 안 됨')
C.sweeppoint(9, { 'loot', '약국' }) check(X.AssignHeistContract(4, 'sweep_pharmacy'), '판도라 갱은 약국 가능') C.sweepstop(9)
check(#X.ContractStatus(1, 'sweep_armory') == 6 and #X.ContractStatus(1, nil) == 0, '조건 목록')
do
    local keep = Owner Owner = 'ztest' Players[77] = { PlayerData = { citizenid = 'Z', gang = { name = 'ztest' } } } Players[78] = { PlayerData = { citizenid = 'Y', gang = { name = 'other' } } } Players[79] = { PlayerData = { citizenid = 'W', gang = { name = 'none' } } }
    check(X.CanSeeContract(77, 'sweep_armory') == true and X.CanSeeContract(78, 'sweep_armory') == false and X.CanSeeContract(79, 'sweep_armory') == false, '목록은 그 사업체 갱단에게만')
    check(X.CanSeeContract(77, 'sweep_pharmacy') == false and X.CanSeeContract(77, nil) == false, '다른 사업체 작전은 안 보임')
    Players[77], Players[78], Players[79] = nil, nil, nil Owner = keep
end

local net = 100
local function begin()
  Party = { 1, 2 } check(X.AssignHeistContract(1, 'sweep_armory'), '시작') Pos[1] = { x = 0, y = 0, z = 0 }
  ev('server:enter', 1) check(not Bucket[1] or Bucket[1] == 0, '멀면 못 들어감')
  for s = 1, 2 do at(s, A.Street) ev('server:enter', s) end
  check(Bucket[1] == Bucket[2] and Bucket[1] > 0, '같은 세션')
  H['bnd_sweep:tick']()
end
local function guards(s)
  local l = {} for i = 1, 2 do net = net + 1 Ents[net] = { hp = 200, b = Bucket[s] } l[i] = net end
  ev('server:guardNets', s, l) H['bnd_sweep:tick']() return l
end
local function spawner() for i = #Log, 1, -1 do if Log[i][1] == 'bnd_sweep:client:spawnGuards' then return Log[i][2] end end end
local function loot(s, i, wait) at(s, P.loot[i]) ev('server:begin', s, i) NOW = NOW + (wait or 6) ev('server:finish', s) end

begin() check(not X.AssignHeistContract(1, 'sweep_armory'), '두 번 시작 안 됨')
local g = guards(spawner()) check(state(1).guards == 2 and not state(1).cleared, '경비 2명')
loot(1, 1) check(total(1) == 0, '소탕 전엔 못 뒤짐')
Ents[g[1]].hp = 0 H['bnd_sweep:tick']() check(state(1).guards == 1, '1명 남음')
Ents[g[2]] = nil H['bnd_sweep:tick']() check(state(1).cleared, '모두 소탕')
loot(1, 1, 2) check(total(1) == 0, '너무 빨리 끝내면 안 됨')
Full = true loot(1, 1) Full = false check(state(1).lootTaken == 0, '가방 꽉 차면 상자 그대로')
loot(1, 1) check(total(1) > 0 and state(1).lootTaken == 1, '재료 받음') local n = total(1) loot(2, 1) check(total(2) == 0, '같은 상자 두 번 안 됨')
at(1, A.Inside) ev('server:exit', 1) check(Bucket[1] == 0 and not sent('ended', 1), '한 명 나가도 계속')
loot(2, 2) at(2, A.Inside) ev('server:exit', 2) check(sent('ended', 1)[3] == true and total(1) == n and total(2) > 0, '모두 나가면 성공 · 재료 유지')
check(not X.AssignHeistContract(1, 'sweep_armory'), '대기 시간') NOW = NOW + 1801 Log = {} Bag[1], Bag[2] = {}, {}

begin() local s0 = spawner() guards(s0) for s = 1, 2 do at(s, A.Inside) ev('server:exit', s) end
check(not sent('ended', 1) and next(Ents) == nil, '소탕 전에 다 나가면 경비 치움')
at(1, A.Street) ev('server:enter', 1) H['bnd_sweep:tick']() check(spawner() == 1, '다시 들어오면 다시 만듦')
g = guards(1) for _, e in ipairs(g) do Ents[e].hp = 0 end H['bnd_sweep:tick']() loot(1, 1) check(total(1) > 0, '재료')
local extra = { 999 } Ents[999] = { hp = 200, b = Bucket[1] } ev('server:guardNets', 1, extra) check(not Ents[999], '늦게 온 경비는 치움')
Kit = true for _ = 1, 3 do H['bnd_death:server:downed'](1) end check(Revived == 3 and not sent('ended', 1), '소생 팩 + 목숨 2')
H['bnd_death:server:downed'](1) check(sent('ended', 1)[3] == false and total(1) == 0 and Bucket[1] == 0, '목숨 다 쓰면 실패 · 재료 회수')
NOW = NOW + 1801 Log = {} begin() NOW = NOW + 901 H['bnd_sweep:tick']() check(sent('ended', 2)[3] == false, '시간 초과')
NOW = NOW + 1801 begin() Players[1] = nil ev('server:sync', 2) source = 1 H.playerDropped() check(state(2).crew == 1, '접속 끊김') source = 2 ev('server:quit', 2) check(sent('ended', 2)[3] == false, '포기')
at(3, A.Inside) at(9, A.Inside) H['bnd_sweep:rescue']() check(#(GetEntityCoords(3) - A.Street) < 0.1 and #(GetEntityCoords(9) - A.Inside) < 0.1, '안에 갇힌 사람 꺼내기 (관리자는 그대로)')
Bag[9] = {} C['재료지급'](9, { '총기', '7' }) check(Bag[9].gun_frame == 7 and Bag[9].wood == 7 and not Bag[9].chem_reagent, '재료 지급')
C['재료지급'](9, { '약국' }) check(Bag[9].chem_reagent == 10 and Bag[9].beehive == 10, '기본 10개') C['재료지급'](9, { '총기', '3', '3' }) check(Bag[3].gun_barrel == 3, '다른 사람에게')
p0(('sweep: %d passed, %d failed'):format(pass, fail))
if fail > 0 then os.exit(1) end
