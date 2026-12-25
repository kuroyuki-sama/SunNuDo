-- bnd_raid 서버: 잠입 · 해킹 · USB · 에이전트 · 추격전
json = dofile('tests/lib_json.lua')
local NOW = 1000
os.time = function() return NOW end
math.randomseed(7)
local pass, fail = 0, 0
local function check(c, m) if c then pass = pass + 1 else fail = fail + 1 print('FAIL: ' .. m) end end

local Handlers, Commands, Log, Threads = {}, {}, {}, {}
local VM = {}
VM.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, VM) end
VM.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, VM) end
function RegisterNetEvent(n, f) if f then Handlers[n] = f end end
function AddEventHandler(n, f) Handlers[n] = f end
function TriggerClientEvent(n, t, ...) Log[#Log + 1] = { name = n, target = t, args = { ... } } end
function CreateThread() end
function SetTimeout(_, f) if RunTimeouts then f() end end
Revived = {}
Kits = {}   -- 긴급 소생 팩 (bnd_pandora)
function Wait() end
function GetPlayerName(s) return Online[s] and ('p' .. s) or nil end
function LoadResourceFile() return nil end
function GetCurrentResourceName() return 'bnd_raid' end
local Started = { bnd_death = true, bnd_dirtymoney = true, bnd_underground = true, bnd_police = true, bnd_party = true }
function GetResourceState(r) return Started[r] and 'started' or 'missing' end
function IsPlayerAceAllowed() return true end
Online = {}
local Pos, InVeh, Ents = {}, {}, {}
function GetPlayerPed(s) return 'ped' .. s end
function GetEntityCoords(e)
    if type(e) == 'string' then local p = Pos[tonumber(e:sub(4))] return vector3(p.x, p.y, p.z) end
    return vector3(Ents[e].x, Ents[e].y, Ents[e].z)
end
function GetVehiclePedIsIn(ped) return InVeh[tonumber(ped:sub(4))] or 0 end
function NetworkGetEntityFromNetworkId(n) return Ents[n] and n or 0 end
function DoesEntityExist(e) return Ents[e] ~= nil end
function DeleteEntity(e) Ents[e] = nil end
function GetEntityHeading() return 90.0 end
Bucket, EntBucket, Seats = {}, {}, {}
function GetPlayerRoutingBucket(s) return Bucket[s] or 0 end
function SetPlayerRoutingBucket(s, b) Bucket[s] = b end
function SetEntityRoutingBucket(e, b) EntBucket[e] = b end
function SetRoutingBucketPopulationEnabled() end
function SetRoutingBucketEntityLockdownMode() end
function GetPedInVehicleSeat(v, seat) return (Seats[v] or {})[seat] or 0 end
function NetworkGetEntityOwner(p) return tonumber(tostring(p):sub(4)) end
function IsPedAPlayer(p) return type(p) == 'string' end
function NetworkGetNetworkIdFromEntity(e) return e end
function SetEntityCoords(e, x, y, z) if type(e) == 'string' then Pos[tonumber(e:sub(4))] = { x = x, y = y, z = z } else Ents[e].x, Ents[e].y, Ents[e].z = x, y, z end end
function SetEntityHeading() end
local Saved = nil
function SaveResourceFile(_, _, data) Saved = data end

local Players, Dirty, Rep, Tracked, Bag = {}, {}, {}, {}, {}
local Party = {}
local function mk(src)
    local P = { PlayerData = { source = src, citizenid = 'C' .. src, job = { name = 'unemployed' }, money = { cash = 0 }, metadata = {} } }
    P.Functions = { AddMoney = function(t, a) P.PlayerData.money[t] = P.PlayerData.money[t] + a end }
    Players[src] = P Online[src] = true Pos[src] = { x = 0, y = 0, z = 0 }
    return P
end
local QB = { Functions = {
    GetPlayer = function(s) return Players[s] end,
    GetQBPlayers = function() return Players end,
    HasPermission = function() return true end,
}, Shared = { Items = {} }, Commands = { Add = function(n, _, _, _, f) Commands[n] = f end } }
exports = setmetatable({}, { __index = function(_, r)
    if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
    if r == 'bnd_dirtymoney' then return { AddDirtyMoney = function(_, s, a) Dirty[s] = (Dirty[s] or 0) + a return true end } end
    if r == 'bnd_underground' then return { AddRep = function(_, s, d) Rep[s] = (Rep[s] or 0) + d end, GetRep = function(_, s) return RepNow and RepNow[s] end } end
    if r == 'bnd_pandora' then return { UseReviveKit = function(_, s) if (Kits[s] or 0) < 1 then return false end Kits[s] = Kits[s] - 1 return true end } end
    if r == 'bnd_death' then return { Revive = function(_, s) Revived[s] = (Revived[s] or 0) + 1 return true end } end
    if r == 'bnd_police' then return { TrackSuspect = function(_, s) Tracked[s] = true end, StopTrack = function(_, s) Tracked[s] = nil end } end
    if r == 'qb-inventory' then return {
        AddItem = function(_, s, it, n) Bag[s] = Bag[s] or {} Bag[s][it] = (Bag[s][it] or 0) + n return true end,
        GetItemCount = function(_, s, it) return (Bag[s] or {})[it] or 0 end,
        HasItem = function(_, s, it, n) return ((Bag[s] or {})[it] or 0) >= (n or 1) end,
        RemoveItem = function(_, s, it, n) local h = (Bag[s] or {})[it] or 0 if h < n then return false end Bag[s][it] = h - n return true end,
    } end
    if r == 'bnd_party' then return { GetPartyMembers = function(_, s) return Party[s] or { s } end } end
    return {}
end, __call = function(self, name, fn) self['__' .. name] = fn end })
-- exports('name', fn) 로 등록
local Exported = {}
setmetatable(exports, { __index = getmetatable(exports).__index, __call = function(_, name, fn) Exported[name] = fn end })
json.encode = json.encode or function() return '{}' end


dofile('bnd_raid/config.lua')
dofile('bnd_raid/server.lua')

local function sent(name, target) local n, last = 0 for _, e in ipairs(Log) do if e.name == name and (target == nil or e.target == target) then n = n + 1 last = e end end return n, last end
local function fire(name, src, ...) source = src Handlers[name](...) end
local function st(s) return select(2, sent('bnd_raid:client:state', s)).args[1] end

-- 자리 정하기 (관리자)
mk(9)
local P0 = Config.DefaultPoints
local function at(s, p) Pos[s] = { x = p.x, y = p.y, z = p.z } end
at(9, { x = P0.inside.x + 2, y = P0.inside.y, z = P0.inside.z }) Commands['raidpoint'](9, { 'loot', 'quest' })
at(9, { x = P0.inside.x + 4, y = P0.inside.y, z = P0.inside.z }) Commands['raidpoint'](9, { 'loot' })
at(9, { x = P0.garage.x + 3, y = P0.garage.y, z = P0.garage.z }) Commands['raidpoint'](9, { 'loot' })
check(Saved and Saved:find('quest'), '노트북 자리 저장')

local A, B = mk(1), mk(2)
Party[1] = { 1, 2 }
check(Exported.AssignHeistContract(1) == true, '배정')
local s0 = st(1)
check(s0.stage == 1 and s0.agent and s0.agent.name and s0.laptop == 1, '1단계 · 에이전트 자리 · 노트북 1번')
check(Exported.AssignHeistContract(2) == false, '한 번에 한 크루')

-- 잠입
at(1, P0.street) at(2, P0.street)
fire('bnd_raid:server:enter', 1) fire('bnd_raid:server:enter', 2)
check(st(1).stage == 2 and Bucket[1] and Bucket[1] >= Config.BucketBase and Bucket[2] == Bucket[1], '잠입 → 2단계 · 크루 전용 세션')
check(st(1).inside and st(1).inside['1'] == 'garage', '잠입하면 지하에서 시작')
at(1, P0.up) fire('bnd_raid:server:move', 1, 'office') at(2, P0.up) fire('bnd_raid:server:move', 2, 'office')
check(st(1).inside['1'] == 'office' and Pos[1] and Pos[1].x == P0.inside.x, '지하 엘리베이터 → 사무실 엘리베이터')
-- 털기: 찾은 사람이 가져요 · 노트북은 못 뒤짐
local L = st(1)
at(2, { x = P0.inside.x + 4, y = P0.inside.y, z = P0.inside.z })
fire('bnd_raid:server:begin', 2, 'loot', 2)
NOW = NOW + Config.LootSeconds
fire('bnd_raid:server:finish', 2, 'loot', 2)
local got2 = 0 for k, v in pairs(Bag[2] or {}) do got2 = got2 + v end
check(got2 > 0, '뒤진 사람 가방에 장물')
at(1, { x = P0.inside.x + 2, y = P0.inside.y, z = P0.inside.z })
fire('bnd_raid:server:begin', 1, 'loot', 1)
check(sent('bnd_raid:client:doProgress', 1) == 0, '노트북은 뒤지기 안 됨 (해킹)')
-- 해킹: 미니게임 없이 진행 막대 · 너무 빨리 끝내면 무시
fire('bnd_raid:server:hackStart', 1)
local _, hk = sent('bnd_raid:client:doProgress', 1)
check(hk and hk.args[1] == 'hack' and hk.args[3] == Config.Hack.Seconds, '해킹 = 진행 막대')
fire('bnd_raid:server:finish', 1, 'hack', 1)
check(not st(1).hacked, '너무 빨리 끝내면 무시')
fire('bnd_raid:server:hackStart', 1)
NOW = NOW + Config.Hack.Seconds
fire('bnd_raid:server:finish', 1, 'hack', 1)
check(st(1).hacked and Bag[1].classified_usb == 1, '해킹 성공 → 기밀 USB')
-- 나오기: USB 없는 사람이 나오면 그대로 · USB 들고 나오면 3단계
at(2, P0.inside) fire('bnd_raid:server:exit', 2)
check(st(1).inside['2'] == 'office', '사무실에서는 못 나가요')
at(2, P0.down) fire('bnd_raid:server:move', 2, 'garage')
check(st(1).inside['2'] == 'garage' and Pos[2].x == P0.up.x, '사무실 다른 엘리베이터 → 지하 엘리베이터')
at(2, P0.garage) fire('bnd_raid:server:exit', 2)
check(st(1).stage == 2 and (Bucket[2] or 0) == 0, 'USB 없이 나오면 아직 2단계')
at(1, P0.down) fire('bnd_raid:server:move', 1, 'garage') at(1, P0.garage) fire('bnd_raid:server:exit', 1)
local s3 = st(1)
check(s3.stage == 3 and (Bucket[1] or 0) == 0, 'USB 들고 나오면 3단계 (에이전트에게)')
-- 전달: 멀면 안 됨 · USB 없는 사람은 안 됨
fire('bnd_raid:server:deliver', 1)
check(st(1).stage == 3, '멀면 전달 안 됨')
at(2, s3.agent) fire('bnd_raid:server:deliver', 2)
check(st(1).stage == 4 == false, 'USB 없는 사람은 못 넘김')
at(1, s3.agent) fire('bnd_raid:server:deliver', 1)
check(st(1).stage == 4 and Bag[1].classified_usb == 0, '전달 → 4단계 · USB 없어짐')
check(sent('bnd_raid:client:celebrate', 1) == 1 and sent('bnd_raid:client:celebrate', 2) == 1, '미션 완료 화면 (크루 모두)')
check(Tracked[1] and Tracked[2] and Rep[1] == -Config.RepLoss, '경찰 추적 10분 · 평판 하락')
check(Players[1].PlayerData.money.cash == math.floor(Config.Reward.Cash / 2) and Players[2].PlayerData.money.cash == math.floor(Config.Reward.Cash / 2), '클리어하면 바로 모두 자기 몫')
local _, cel4 = sent('bnd_raid:client:celebrate', 1) check(cel4.args[1].cash == math.floor(Config.Reward.Cash / 2), '성공 화면에 받은 돈')
-- 추격전: 2번이 잡히면 장물 압수 → 근처 경찰 포상금
local cop = mk(5) cop.PlayerData.job = { name = 'police', type = 'leo', onduty = true } cop.PlayerData.money.bank = 0
at(2, { x = 0, y = 0, z = 0 }) at(5, { x = 3, y = 0, z = 0 }) at(1, { x = 900, y = 900, z = 0 })
Players[2].PlayerData.metadata.ishandcuffed = true
Handlers['bnd_raid:tick']()
local left2 = 0 for k, v in pairs(Bag[2]) do left2 = left2 + v end
check(left2 == 0 and cop.PlayerData.money.bank > 0, '잡히면 장물 압수 · 경찰 포상금 ' .. cop.PlayerData.money.bank)
check(sent('bnd_raid:client:ended', 1) == 0, '한 명 남으면 계속')
check(sent('bnd_raid:client:ended', 2) == 1 and not Tracked[2], '잡힌 사람은 작전 끝 · 추적 끝')
Handlers['bnd_police:server:pursuitGivenUp']({ 99 }, '경찰')
check(sent('bnd_raid:client:ended', 1) == 0, '다른 사건 추격 포기는 상관없음')
Handlers['bnd_police:server:pursuitGivenUp']({ 1, 2 }, '김경찰')
check(Players[1].PlayerData.money.cash == math.floor(Config.Reward.Cash / 2) and Players[2].PlayerData.money.cash == math.floor(Config.Reward.Cash / 2), '추격전이 끝나도 돈은 한 번만 · 잡힌 사람 돈도 그대로')
local _, e = sent('bnd_raid:client:ended', 1)
check(e and e.args[1] == true, '성공으로 끝')
check(sent('bnd_raid:client:celebrate', 1) == 2, '작전 완료 화면')

-- 실패하면 이번에 챙긴 장물 · USB 회수 · F5 포기는 평판 그대로
NOW = NOW + 999999
for k in pairs(Party) do Party[k] = nil end
mk(11) Bag[11] = { rolex = 2 }
RepNow = { [11] = 0 }
check(Exported.AssignHeistContract(11) == false, '평판이 -250 보다 높으면 못 받음')
RepNow = nil
check(Exported.AssignHeistContract(11) == true, '다시 배정')
at(11, P0.street) fire('bnd_raid:server:enter', 11)
at(11, P0.up) fire('bnd_raid:server:move', 11, 'office')
at(11, { x = P0.inside.x + 4, y = P0.inside.y, z = P0.inside.z })
fire('bnd_raid:server:begin', 11, 'loot', 2) NOW = NOW + Config.LootSeconds fire('bnd_raid:server:finish', 11, 'loot', 2)
local r0 = Rep[11] or 0
fire('bnd_raid:server:quit', 11)
local tot = 0 for k, v in pairs(Bag[11]) do if k ~= 'rolex' then tot = tot + v end end
check(Bag[11].rolex == 2 and tot == 0 and (Rep[11] or 0) == r0 and (Bucket[11] or 0) == 0, 'F5 포기: 이번 장물만 회수 · 원래 물건 그대로 · 평판 그대로 · 밖으로')
local rows = Exported.ContractStatus(11)
check(#rows >= 3, '작전 창 조건')
-- 금고: 드릴 없이 열기 · 비우기
NOW = NOW + 999999
mk(12) Bag[12] = {}
check(Exported.AssignHeistContract(12) == true, '금고 테스트 배정')
at(12, P0.street) fire('bnd_raid:server:enter', 12)
at(12, P0.vault) fire('bnd_raid:server:begin', 12, 'vault')
check(sent('bnd_raid:client:doProgress', 12) == 1, '드릴 없이 금고 문 열기 시작')
NOW = NOW + Config.VaultSeconds fire('bnd_raid:server:finish', 12, 'vault')
fire('bnd_raid:server:begin', 12, 'vault') NOW = NOW + Config.LootSeconds fire('bnd_raid:server:finish', 12, 'vault')
check(st(12).vaultTaken and ((Bag[12].goldbar or 0) + (Bag[12].diamond or 0)) > 0, '금고 비우기 → 금괴 · 다이아')
-- 공용 목숨 2개
NOW = NOW + 999999
for k in pairs(Party) do Party[k] = nil end
Commands['raidstop'](9) NOW = NOW + 999999
mk(21) mk(22) Party[21] = { 21, 22 }
check(Exported.AssignHeistContract(21) == true, '목숨 테스트 배정')
check(st(21).lives == 2, '공용 목숨 2개')
RunTimeouts = true
-- 긴급 소생 팩: 목숨 그대로 · 미션마다 크루 전체 1번
Started.bnd_pandora = true Kits = { [21] = 1, [22] = 1 }
Handlers['bnd_death:server:downed'](22)
check(Revived[22] == 1 and Kits[22] == 0 and st(21).lives == 2, '소생 팩: 바로 일어나고 목숨 그대로')
Revived[22] = 0
Handlers['bnd_death:server:downed'](22)
check(Revived[22] == 1 and st(21).lives == 1, '1번째 다시 일어남')
Handlers['bnd_death:server:downed'](21)
check(Revived[21] == 1 and st(21).lives == 0, '2번째 다시 일어남')
check(Kits[21] == 1, '소생 팩은 미션마다 한 번만')
Started.bnd_pandora = nil
Handlers['bnd_death:server:downed'](22)
local _, e2 = sent('bnd_raid:client:ended', 21)
check(e2 and e2.args[1] == false and Revived[22] == 2, '3번째 게임 오버')
RunTimeouts = false
-- 잠입 위치 바꾸기
at(9, { x = 10, y = 20, z = 30 }) Commands['raidentry'](9)
check(Saved:find('"street"') and Saved:find('10'), '잠입 위치 저장')
check(Config.TimeLimit == 20 * 60, '시간 제한 20분')
-- 끝나면 크루 모두 30분 대기 · 다른 크루는 바로
do
    for k in pairs(Party) do Party[k] = nil end
    Commands['raidstop'](9)
    mk(31) mk(32)
    check(Exported.AssignHeistContract(31) == true, '끝나자마자 다른 사람은 바로 (전체 대기 없음)')
    Commands['raidstop'](9)
    local ok, err = Exported.AssignHeistContract(31)
    check(ok == false and tostring(err):find('분 뒤'), '끝낸 크루는 30분 대기')
    check(Exported.AssignHeistContract(32) == true, '다른 사람은 바로')
    Commands['raidstop'](9)
end
print(('raid tests: %d passed, %d failed'):format(pass, fail))
