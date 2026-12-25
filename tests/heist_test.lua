-- 습격 T3 은행 · T4 군사기지 (bnd_raid heist_server.lua) 시험. 실행: 저장소 맨 위에서 lua5.4 tests/heist_test.lua
local R = 'QBCoreFramework_18F228.base/resources/[custom]/bnd_raid/'
local V = {} V.__index = V V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
dofile(R .. 'config.lua') dofile(R .. 'heist_config.lua')
local NOW = 1000
os.time = function() return NOW end
local Ps, pos, bucket, inv, dirty, rep, police, notes, CB, EV, CMD, tracked = {}, {}, {}, {}, {}, {}, 0, {}, {}, {}, {}, {}
local function mkP(src, cid, job)
  inv[src], dirty[src] = {}, 0
  Ps[src] = { PlayerData = { source = src, citizenid = cid, charinfo = { lastname = cid, firstname = '' }, job = job or { name = 'unemployed' }, metadata = {} },
    Functions = { AddMoney = function(t, a) Ps[src].bank = (Ps[src].bank or 0) + a end } }
end
for i = 1, 4 do mkP(i, 'C' .. i) end
mkP(9, 'COP', { name = 'police', onduty = true })
local party = { 1, 2, 3 }
local QB = { Shared = { Items = setmetatable({}, { __index = function(_, k) return { label = k } end }) },
  Functions = { GetPlayer = function(s) return Ps[s] end, GetQBPlayers = function() local o = {} for k, v in pairs(Ps) do o[k] = v end for i = 1, police do o[100 + i] = { PlayerData = { source = 100 + i, job = { name = 'police', onduty = true } }, Functions = { AddMoney = function() end } } end return o end,
    CreateCallback = function(n, f) CB[n] = f end }, Commands = { Add = function(n, _, _, _, f) CMD[n] = f end } }
local INV = {
  GetItemCount = function(_, s, it) return inv[s][it] or 0 end,
  AddItem = function(_, s, it, n) inv[s][it] = (inv[s][it] or 0) + n return true end,
  RemoveItem = function(_, s, it, n) if (inv[s][it] or 0) < n then return false end inv[s][it] = inv[s][it] - n return true end,
}
exports = setmetatable({}, { __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  if r == 'qb-inventory' then return INV end
  if r == 'qb-doorlock' then return { DoorPos = function(_, id) return id == 7 and vector3(257.4, 220.2, 106.4) or nil end } end
  if r == 'bnd_party' then return { GetPartyMembers = function() return party end } end
  if r == 'bnd_underground' then return { GetRep = function(_, s) return rep[s] or -2000 end, AddRep = function(_, s, d) rep[s] = (rep[s] or -2000) + d end } end
  if r == 'bnd_police' then return { TrackSuspect = function(_, s) tracked[s] = true end, StopTrack = function(_, s) tracked[s] = nil end } end
  if r == 'bnd_dirtymoney' then return { AddDirtyMoney = function(_, s, a) dirty[s] = dirty[s] + a return true end, GetDirtyMoney = function(_, s) return dirty[s] end, RemoveDirtyMoney = function(_, s, a) dirty[s] = dirty[s] - a return true end } end
  if r == 'bnd_raid' then return { AgencyBusy = function() return false end } end
  return setmetatable({}, { __index = function() return function() end end })
end, __call = function() end })
function GetResourceState() return 'started' end
function GetCurrentResourceName() return 'bnd_raid' end
function LoadResourceFile() return nil end function SaveResourceFile() end
json = { decode = function() return nil end, encode = function() return '' end }
function GetPlayerPed(s) return s end function GetEntityCoords(e) return pos[e] or vector3(0, 0, 0) end function GetEntityHeading() return 0 end
function GetPlayerName(s) return Ps[s] and ('P' .. s) or nil end
function SetPlayerRoutingBucket(s, b) bucket[s] = b end
function SetEntityCoords(e, x, y, z) pos[e] = vector3(x, y, z) end function SetEntityHeading() end
function GetVehiclePedIsIn() return 0 end
function SetRoutingBucketPopulationEnabled() end function SetRoutingBucketEntityLockdownMode() end
function NetworkGetEntityFromNetworkId() return 0 end function DoesEntityExist() return false end function DeleteEntity() end
function TriggerClientEvent(n, s, m) if n == 'QBCore:Notify' then notes[#notes + 1] = tostring(m) elseif n == 'bnd_raid:h:state' then LAST = m end end
function RegisterNetEvent(n, f) EV[n] = f end
local HANDLERS = {} function AddEventHandler(n, f) HANDLERS[n] = f end
function CreateThread() end function SetTimeout() end function Wait() end
math.random = function(a, b) if not a then return 0.5 end if not b then return a end return b end   -- 언제나 최대
dofile(R .. 'heist_server.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l, notes[#notes]) end end
local function as(s, ev, ...) _G.source = s EV['bnd_raid:h:' .. ev](...) end
local B = Config.Heists.op_bank
local P = B.points
local function at(s, p) pos[s] = vector3(p.x, p.y, p.z) end

-- 조건
police = 0   -- 출근 경찰 9번 1명뿐
local ok, err = HeistAssign(1, 'op_bank')
check(not ok and err:find('경찰'), '경찰 2명 미만이면 못 함')
police = 4 party = { 1, 2, 3, 4, 5 }
ok, err = HeistAssign(1, 'op_bank')
check(not ok and err:find('1~4'), '크루 4명 넘으면 못 함')
party = { 1, 2, 3 } rep[1] = -100
ok, err = HeistAssign(1, 'op_bank')
check(not ok and err:find('평판'), '평판 부족')
rep[1] = -2000
local rows = HeistStatus(1, 'op_bank')
check(#rows == 6, '강실장 창 조건 6줄')
party = { 1 } check(HeistStatus(1, 'op_bank')[5].ok and HeistStatus(1, 'op_military')[5].ok, '혼자서도 인원 조건 통과') party = { 1, 2, 3 }
ok = HeistAssign(1, 'op_bank')
check(ok, '은행 습격 시작')
check(not HeistAssign(4, 'op_bank'), '한 번에 한 크루')

-- 잠입 · 잠금 (드릴 필요 없음) · 금고는 잠금 뒤
local W = B.walkIn
at(1, { x = W.x - 60, y = W.y, z = 106 }) as(1, 'enter') check((bucket[1] or 0) == 0, '멀면 세션에 안 들어가요')
at(1, { x = W.x - 25, y = W.y, z = 106 }) as(1, 'enter')
check(pos[1].x == W.x - 25, '순간이동 없음')
at(1, { x = W.x - 30, y = W.y, z = 106 }) as(1, 'exit') check(bucket[1] == 0 and not next(LAST.inside), '안 털고 나가면 원래 세계')
at(1, { x = W.x - 25, y = W.y, z = 106 }) as(1, 'enter') as(1, 'exit') check(LAST.inside['1'], '건물 안에서는 안 나가져요')
check(bucket[1] and bucket[1] > 7500, '잠입 → 크루 인스턴스')
at(1, P.loot[1]) as(1, 'begin', 'loot', 1)
NOW = NOW + 20 as(1, 'finish', 'loot', 1)
check(dirty[1] == 0, '잠금 전엔 금고 사물함 못 털어요')
at(1, P.lock) as(1, 'begin', 'lock')
check(not notes[#notes]:find('있어야 열 수'), '드릴 없어도 해킹 시작')
inv[1].drill = 1
as(1, 'begin', 'lock') NOW = NOW + 2 as(1, 'finish', 'lock')
check(inv[1].drill == 1, '너무 빨리 끝내면 안 열려요')
as(1, 'begin', 'lock') NOW = NOW + B.lock.typing.seconds + 20 as(1, 'finish', 'lock')
check(inv[1].drill == 1, '제한 시간을 넘기면 안 열려요')
as(1, 'door', 7) check(#LAST.doors == 0, '멀면 문 못 따요')
at(1, { x = 257, y = 220, z = 106 }) as(1, 'door', 7) as(1, 'door', 7) as(1, 'door', 99) check(#LAST.doors == 1 and LAST.doors[1] == 7, '딴 문은 크루 상태에 한 번만')
as(2, 'door', 7) at(1, P.lock)
as(1, 'begin', 'lock') NOW = NOW + 30 as(1, 'finish', 'lock')
check(inv[1].drill == 1, '드릴 없이 잠금 열림 (가진 드릴도 그대로)')
at(1, P.loot[1]) as(1, 'begin', 'loot', 1) NOW = NOW + B.lootSeconds as(1, 'finish', 'loot', 1)
check(dirty[1] == 6000000 and inv[1].goldbar == 1, '금고 사물함: 검은돈 600만 + 금괴')

-- 빠져나가기 → 추격전 · 평판
at(1, { x = W.x - 60, y = W.y, z = 106 }) HANDLERS['bnd_raid:htick']()   -- 나가기 알림이 없어도 서버가 정리
check(pos[1].x == W.x - 60, '나갈 때도 순간이동 없음')
check(bucket[1] == 0 and tracked[1] and rep[1] == -2000 - B.repLoss, '빠져나오면 추격전 · 경찰 추적 · 평판 ↓')
check(dirty[1] == 6000000 + B.bonus and dirty[2] == 0, '빠져나오면 바로 보상 (잠입한 사람만)')
-- 2번은 잠입 안 했으니 보너스 대상 아님 · 1번이 끝까지 버팀
NOW = NOW + B.pursuit + 1 HANDLERS['bnd_raid:htick']()
check(dirty[1] == 6000000 + B.bonus, '추격전이 끝나도 보상은 한 번만')
check(not HeistAssign(1, 'op_bank'), '끝나면 대기 시간')

-- 군사기지: 잡히면 압수 + 경찰 포상금
police = 5 party = { 1, 2, 3, 4 }
for i = 1, 4 do Ps[i].PlayerData.citizenid = 'N' .. i end
local M = Config.Heists.op_military.points
ok = HeistAssign(2, 'op_military')
check(ok, '군사기지 습격 시작')
at(2, M.street) as(2, 'enter')
at(2, M.lock) as(2, 'begin', 'lock') NOW = NOW + 60 as(2, 'finish', 'lock')
at(2, M.loot[1]) as(2, 'begin', 'loot', 1) NOW = NOW + 10 as(2, 'finish', 'loot', 1)
check(inv[2].weapon_carbinerifle == 1 and dirty[2] == 8000000, '무기 상자: 카빈 + 검은돈 800만')
at(2, M.spawn) as(2, 'exit')
Ps[2].PlayerData.metadata.ishandcuffed = true
HANDLERS['bnd_raid:htick']()
check(inv[2].weapon_carbinerifle == 0 and dirty[2] == Config.Heists.op_military.bonus, '잡히면 챙긴 것만 압수 · 보상은 그대로')
check((Ps[9].bank or 0) > 0, '근처 출근 경찰 포상금')
print(('heist: %d passed, %d failed'):format(pass, fail))
