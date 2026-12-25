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
function TriggerClientEvent(n, s, m) if n == 'bnd_raid:h:cops' then COPS = s end if n == 'bnd_raid:h:reinforce' then BACKUP = (BACKUP or 0) + 1 end if n == 'QBCore:Notify' then notes[#notes + 1] = tostring(m) elseif n == 'bnd_raid:h:state' then LAST = m end end
function RegisterNetEvent(n, f) EV[n] = f end
local HANDLERS = {} function AddEventHandler(n, f) HANDLERS[n] = f end
function CreateThread() end function SetTimeout() end function Wait() end
-- 차 (번호 = 1000 부터)
local VEH, nextVeh, seat, lockState = {}, 1000, {}, {}
function joaat(m) return m end function GetGameTimer() return 0 end
function CreateVehicleServerSetter(m, _, x, y, z, w) nextVeh = nextVeh + 1 VEH[nextVeh] = { model = m, bucket = 0, hp = 1000, w = w } pos[nextVeh] = vector3(x, y, z) return nextVeh end
function NetworkGetNetworkIdFromEntity(e) return e end function NetworkGetEntityFromNetworkId(n) return VEH[n] and n or 0 end
function DoesEntityExist(e) return VEH[e] ~= nil end function DeleteEntity(e) VEH[e] = nil end
function SetEntityRoutingBucket(e, b) VEH[e].bucket = b end function GetEntityRoutingBucket(e) return VEH[e].bucket end function GetEntityType() return 2 end
function SetVehicleNumberPlateText() end function GetVehicleEngineHealth(e) return VEH[e].hp end
function GetPedInVehicleSeat(e, i) return i == -1 and seat[e] or 0 end
function GetEntityHeading(e) return VEH[e] and VEH[e].w or 0 end
function Entity() return { state = { set = function() end } } end
GlobalState = {}
function GetEntityModel(e) return VEH[e].model end function GetVehicleNumberPlateText(e) return VEH[e].plate or 'X' end function GetVehicleType() return 'bike' end
TriggerEvent = function(n, p, net) if n:find('UpdateOutside') then MOVED = { p, net } end end
function Player(s) return { state = { set = function(_, k, v) lockState[s] = v end } } end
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
function loadRest(s, van, from) for i = from, 8 do at(s, P.loot[i]) as(s, 'begin', 'loot', i) NOW = NOW + B.lootSeconds as(s, 'finish', 'loot', i) pos[van] = pos[s] as(s, 'bagLoad') end end
function mainBags(b) local n = 0 for _, l in ipairs(b.points.loot) do if l.main then n = n + 1 end end return n end
at(1, { x = W.x - 60, y = W.y, z = 106 }) as(1, 'enter') check((bucket[1] or 0) == 0, '멀면 세션에 안 들어가요')
at(1, { x = W.x - 25, y = W.y, z = 106 }) as(1, 'enter')
check(pos[1].x == W.x - 25, '순간이동 없음')
at(1, { x = W.x - 30, y = W.y, z = 106 }) as(1, 'exit') check(bucket[1] == 0 and not next(LAST.inside), '안 털고 나가면 원래 세계')
VEH[900] = { model = 777, plate = 'MYCAR 1 ', bucket = 0, hp = 1000 } pos[900] = vector3(W.x - 50, W.y, 106)
at(1, { x = W.x - 25, y = W.y, z = 106 }) as(1, 'enter', 900, { color1 = 5 }) check(VEH[900].bucket == bucket[1], '타고 온 차도 세션으로') as(1, 'exit') check(LAST.inside['1'], '건물 안에서는 안 나가져요')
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
check(dirty[1] == 0 and inv[1].goldbar == 1 and LAST.held['1'], '금고 사물함: 검은돈 대신 돈주머니를 손에 + 금괴')
-- 트럭: 해킹한 사람이 도로 자리를 알려 주면 크루 세션에 나와요
as(2, 'vanSpot', { x = 225, y = 210, z = 105, w = 90 }) check(not LAST.vanNet, '다른 사람 자리는 무시')
as(1, 'vanSpot', { x = 225, y = 210, z = 105, w = 90 })
local van = LAST.vanNet
check(van and VEH[van].model == 'stockade' and VEH[van].bucket == bucket[1] and pos[van].x == 225, '은행 트럭이 크루 세션에')
-- 한 번에 1개 · 내려놓기 · 다시 들기
at(1, P.loot[2]) as(1, 'begin', 'loot', 2) NOW = NOW + 20 as(1, 'finish', 'loot', 2) check(not LAST.taken['2'], '들고 있으면 더 못 챙겨요')
as(1, 'bagDrop') check(not LAST.held['1'] and #LAST.ground == 1, '[X] 내려놓기')
as(1, 'bagDrop') check(#LAST.ground == 1, '빈손이면 안 늘어나요')
at(1, { x = 0, y = 0, z = 0 }) as(1, 'bagPick', LAST.ground[1].id) check(#LAST.ground == 1, '멀면 못 들어요')
at(1, P.loot[2]) as(1, 'bagPick', LAST.ground[1].id) check(LAST.held['1'] and #LAST.ground == 0, '[E] 다시 들기')
as(1, 'bagLoad') check(LAST.vanBags == 0, '트럭에서 멀면 못 실어요')
at(1, { x = 226, y = 211, z = 105 }) as(1, 'bagLoad') as(1, 'bagLoad') check(LAST.vanBags == 1 and not LAST.held['1'], '한 개 싣기')
at(1, P.loot[2]) as(1, 'begin', 'loot', 2) NOW = NOW + B.lootSeconds as(1, 'finish', 'loot', 2) check(LAST.held['1'], '두 번째 주머니') check(BACKUP == 1, '증원은 첫 주머니 때 한 번만')
EV['x'] = nil HANDLERS['bnd_death:server:downed'](1) check(not LAST.held['1'] and #LAST.ground == 1, '쓰러지면 떨어뜨려요')
as(1, 'bagPick', LAST.ground[1].id) at(1, { x = 226, y = 211, z = 105 }) as(1, 'bagLoad') check(LAST.vanBags == 2, '두 개')
-- 금고를 연 뒤에는 밖으로 나가도 세션 유지
at(1, { x = 1000, y = 900, z = 60 }) as(1, 'exit') HANDLERS['bnd_raid:htick']() check(bucket[1] ~= 0 and LAST.stage == 2, '운송 중엔 세션 유지')
-- 운송
as(1, 'deliver') check(LAST.stage == 2, '트럭을 안 몰면 안 돼요')
seat[van] = 1 pos[van] = vector3(1000, 900, 60) as(1, 'deliver') check(LAST.stage == 2, '목표 지점에서 멀면 안 돼요')
HANDLERS['bnd_raid:htick']() check(COPS == nil, '출발 바로는 추격조 없음')
NOW = NOW + 29 HANDLERS['bnd_raid:htick']() check(COPS == nil, '30초 전엔 없음') NOW = NOW + 2 HANDLERS['bnd_raid:htick']()
check(COPS == 1 and GlobalState.bndHeistCops == true, '30초 뒤 운전자에게 경찰 추격조')
COPS = nil HANDLERS['bnd_raid:htick']() check(COPS == nil, '한 번만')
as(1, 'copNets', {}) HANDLERS['bnd_raid:htick']() check(COPS == 1, '못 만들었으면 다시')
VEH[2001], VEH[2002] = {}, {} as(1, 'copNets', { 2001, 2002 })
pos[van] = vector3(2835, 1465, 25) as(1, 'deliver') check(LAST.stage == 2 and notes[#notes]:find('2/8'), '덜 실으면 운송 완료 안 됨')
loadRest(1, van, 3)
pos[van] = vector3(2835 + 8, 1465, 25) as(1, 'deliver') check(LAST.stage == 2, '네모 칸 옆이면 안 돼요')
pos[van] = vector3(2835, 1465, 25) as(1, 'deliver')
check(not VEH[2001] and not VEH[2002] and GlobalState.bndHeistCops == false, '운송을 끝내면 추격조가 사라져요')
check(LAST.stage == 3 and not VEH[van] and bucket[1] == 0 and tracked[1] and not tracked[2], '운송 성공 · 원래 세계 · 추격전')
check(LAST.left == 15 * 60, '추격전 15분')
check(not VEH[900] and MOVED[1] == 'MYCAR 1' and VEH[MOVED[2]].model == 777 and VEH[MOVED[2]].bucket == 0 and #(pos[MOVED[2]] - vector3(2835, 1465, 25)) < 10, '타고 온 차가 운송 지점으로 (다시 만들고 원래 차는 삭제)')
check(Ps[1].bank == 10000000 and (Ps[2].bank or 0) == 0, '계좌로 1000만 (잠입한 크루만)')
check(dirty[1] == 120000000 and lockState[1] == true, '파티장 검은돈 1.2억 · 추격전 동안 잠금')
check(rep[1] == -2040 and B.repLoss == 40 and mainBags(B) == 8, '평판 -40')
local d0 = dirty[1]
NOW = NOW + B.pursuit + 1 HANDLERS['bnd_raid:htick']()
check(dirty[1] == d0 and lockState[1] == false and Ps[1].bank == 10000000, '추격전이 끝나면 잠금 해제 · 보상은 한 번만')
check(not HeistAssign(1, 'op_bank'), '끝나면 대기 시간')
-- 잡히면 검은돈 압수 · 트럭이 부서지면 실패
NOW = NOW + 99999 party = { 3 }
check(HeistAssign(3, 'op_bank'), '다시 시작') at(3, { x = W.x - 25, y = W.y, z = 106 }) as(3, 'enter')
at(3, P.lock) as(3, 'begin', 'lock') NOW = NOW + 20 as(3, 'finish', 'lock') NOW = NOW + 9 HANDLERS['bnd_raid:htick']() as(3, 'vanSpot', {})
van = LAST.vanNet check(van, '도로를 못 찾아도 트럭은 나와요')
at(3, P.loot[1]) as(3, 'begin', 'loot', 1) NOW = NOW + B.lootSeconds as(3, 'finish', 'loot', 1) pos[van] = pos[3] as(3, 'bagLoad') loadRest(3, van, 2)
pos[van] = vector3(2835, 1465, 25) seat[van] = 3 as(3, 'deliver') check(dirty[3] == 120000000, '혼자 운송') local n0 = 0 for _, x in pairs(VEH) do if x.model == 'buffalo2' then n0 = n0 + 1 end end check(n0 == 1, '타고 온 차가 없으면 기본 차 (앞 습격에는 안 나옴)')
Ps[3].PlayerData.metadata.ishandcuffed = true HANDLERS['bnd_raid:htick']() Ps[3].PlayerData.metadata.ishandcuffed = nil
check(dirty[3] == 0 and lockState[3] == false and Ps[3].bank == 10000000, '잡히면 검은돈만 압수 · 계좌 돈은 그대로')
NOW = NOW + 99999 HeistAssign(3, 'op_bank') at(3, { x = W.x - 25, y = W.y, z = 106 }) as(3, 'enter')
at(3, P.lock) as(3, 'begin', 'lock') NOW = NOW + 20 as(3, 'finish', 'lock') as(3, 'vanSpot', {}) VEH[LAST.vanNet].hp = -4000 HANDLERS['bnd_raid:htick']()
check(notes[#notes]:find('부서져서') and bucket[3] == 0, '트럭이 부서지면 실패')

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
-- 경비 · 장물 자리 명령
local BP, m0 = {}, mainBags(B)
HeistStatus(1, 'op_bank')
at(1, { x = 240, y = 220, z = 106 }) CMD['은행경비삭제'](1, { '전부' }) CMD['은행경비추가'](1, {}) CMD['은행경비추가'](1, {})
check(notes[#notes]:find('모두 2곳'), '경비: 전부 지우고 2곳 추가') CMD['은행경비삭제'](1, {}) check(notes[#notes]:find('남은 1곳'), '가까운 경비 하나 삭제')
CMD['은행장물삭제'](1, { '전부' }) check(notes[#notes]:find('남은 0곳') and mainBags({ points = { loot = B.points.loot } }) == m0, '장물만 지우고 돈주머니 자리는 그대로')
CMD['은행장물추가'](1, {}) check(notes[#notes]:find('모두 1곳'), '장물 추가')
at(1, { x = 0, y = 0, z = 0 }) CMD['은행장물삭제'](1, {}) check(notes[#notes]:find('5m 안에'), '멀면 못 지워요')
print(('heist: %d passed, %d failed'):format(pass, fail))
