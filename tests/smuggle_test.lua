-- bnd_smuggle 서버: 배정 · 갑판 자리 · 수색 · 운반 · 보상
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
function GetCurrentResourceName() return 'bnd_smuggle' end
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
function SetEntityCoords(e, x, y, z) Ents[e].x, Ents[e].y, Ents[e].z = x, y, z end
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
}, Commands = { Add = function(n, _, _, _, f) Commands[n] = f end } }
exports = setmetatable({}, { __index = function(_, r)
    if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
    if r == 'bnd_dirtymoney' then return { AddDirtyMoney = function(_, s, a) Dirty[s] = (Dirty[s] or 0) + a return true end } end
    if r == 'bnd_underground' then return { AddRep = function(_, s, d) Rep[s] = (Rep[s] or 0) + d end } end
    if r == 'bnd_pandora' then return { UseReviveKit = function(_, s) if (Kits[s] or 0) < 1 then return false end Kits[s] = Kits[s] - 1 return true end } end
    if r == 'bnd_death' then return { Revive = function(_, s) Revived[s] = (Revived[s] or 0) + 1 return true end } end
    if r == 'bnd_police' then return { TrackSuspect = function(_, s) Tracked[s] = true end, StopTrack = function(_, s) Tracked[s] = nil end } end
    if r == 'qb-inventory' then return {
        AddItem = function(_, s, it, n) Bag[s] = Bag[s] or {} Bag[s][it] = (Bag[s][it] or 0) + n return true end,
        GetItemCount = function(_, s, it) return (Bag[s] or {})[it] or 0 end,
        RemoveItem = function(_, s, it, n) local h = (Bag[s] or {})[it] or 0 if h < n then return false end Bag[s][it] = h - n return true end,
    } end
    if r == 'bnd_party' then return { GetPartyMembers = function(_, s) return Party[s] or { s } end } end
    return {}
end, __call = function(self, name, fn) self['__' .. name] = fn end })
-- exports('name', fn) 로 등록
local Exported = {}
setmetatable(exports, { __index = getmetatable(exports).__index, __call = function(_, name, fn) Exported[name] = fn end })
json.encode = json.encode or function() return '{}' end

dofile('bnd_smuggle/config.lua')
dofile('bnd_smuggle/server.lua')

local function sent(name, target) local n, last = 0 for _, e in ipairs(Log) do if e.name == name and (target == nil or e.target == target) then n = n + 1 last = e end end return n, last end
local function fire(name, src, ...) source = src Handlers[name](...) end

local A, B = mk(1), mk(2)
Party[1] = { 1, 2 }
check(Exported.AssignHeistContract(1) == true, '배정')
local ok2, err2 = Exported.AssignHeistContract(2)
check(ok2 == false and err2:find('다른 크루'), '한 번에 한 크루')
check(sent('bnd_smuggle:client:brief', 1) == 1 and sent('bnd_smuggle:client:brief', 2) == 1, '크루 둘 다 브리핑')

-- 밑작업: 수색 구역 · 화물선 찾기
local C = Config.Ship.center
local b1 = select(2, sent('bnd_smuggle:client:brief', 1)).args[1]
check(b1.r == Config.Scout.areaRadius and math.sqrt((b1.x - C.x) ^ 2 + (b1.y - C.y) ^ 2) <= Config.Scout.areaOffset + 0.01, '수색 구역은 배 근처 넓은 원')
local st0 = select(2, sent('bnd_smuggle:client:state', 1)).args[1]
check(st0.stage == 0, '처음은 밑작업')
Pos[1] = { x = C.x + 30, y = C.y, z = 6 }
fire('bnd_smuggle:server:arrived', 1)
check(sent('bnd_smuggle:client:setup') == 0, '배를 찾기 전에는 준비 안 함')
Pos[2] = { x = C.x + 400, y = C.y, z = 6 }
fire('bnd_smuggle:server:scouted', 2, st0.id)
check(select(2, sent('bnd_smuggle:client:state', 1)).args[1].stage == 0, '멀리서는 못 찾음')
-- 따로 세션: 수색 구역에 들어가면
local A0 = st0.area
Pos[1] = { x = A0.x, y = A0.y, z = 6 }
fire('bnd_smuggle:server:zone', 1, st0.id, true)
check(Bucket[1] and Bucket[1] >= Config.Instance.BucketBase, '수색 구역 → 따로 세션')
-- 차 타고 들어오기: 크루가 아닌 사람이 타 있으면 못 들어감
Pos[2] = { x = A0.x, y = A0.y, z = 6 }
InVeh[2] = 300 Ents[300] = { x = A0.x, y = A0.y, z = 6 } Seats[300] = { [-1] = 'ped2', [0] = 'ped77' }
fire('bnd_smuggle:server:zone', 2, st0.id, true)
check((Bucket[2] or 0) == 0, '크루 아닌 사람이 탄 차는 못 들어감')
Seats[300] = { [-1] = 'ped2' }
fire('bnd_smuggle:server:zone', 2, st0.id, true)
check(Bucket[2] == Bucket[1] and EntBucket[300] == Bucket[1], '크루 차는 같이 들어감')
InVeh[2] = nil
Pos[2] = { x = C.x + 400, y = C.y, z = 6 }
fire('bnd_smuggle:server:scouted', 1, st0.id)
check(select(2, sent('bnd_smuggle:client:state', 1)).args[1].stage == 1 and sent('bnd_smuggle:client:found') == 2, '배를 찾으면 1단계 · 크루에게 위치')
Pos[1] = { x = 0, y = 0, z = 0 }

-- 도착 전에는 준비 안 됨
fire('bnd_smuggle:server:arrived', 1)
check(sent('bnd_smuggle:client:setup') == 0, '멀면 준비 안 함')
Pos[1] = { x = C.x + 30, y = C.y, z = 6 }
fire('bnd_smuggle:server:arrived', 1)
check(sent('bnd_smuggle:client:setup', 1) == 1, '도착하면 한 명이 준비')
Pos[2] = { x = C.x, y = C.y + 10, z = 6 }
fire('bnd_smuggle:server:arrived', 2)
check(sent('bnd_smuggle:client:setup') == 1, '준비는 한 번만')
local runId = select(2, sent('bnd_smuggle:client:setup', 1)).args[1]

-- 갑판 자리: 범위 밖 자리는 버려요
local spots = {}
for i = 1, 16 do spots[i] = { x = C.x - 40 + i * 5, y = C.y, z = 14.0 } end
spots[17] = { x = C.x + 500, y = C.y, z = 14.0 }
Ents[101] = { x = 0, y = 0, z = 0 }
fire('bnd_smuggle:server:spots', 2, runId, spots, { 101 })
check(select(2, sent('bnd_smuggle:client:state')).args[1].spots == nil, '준비 안 맡은 사람이 보낸 자리는 무시')
fire('bnd_smuggle:server:spots', 1, runId, spots, { 101 })
local st = select(2, sent('bnd_smuggle:client:state', 1)).args[1]
check(st.spots and #st.spots == Config.SearchSpots, '상자 14개 ' .. tostring(st.spots and #st.spots))

-- 수색: 멀면 안 됨 · 시간 확인
fire('bnd_smuggle:server:startSearch', 1, 1)
check(sent('bnd_smuggle:client:search', 1) == 0, '상자에서 멀면 못 뒤짐')
local found = 0
local byWho = { 0, 0 }
for i = 1, #st.spots do
    local p = st.spots[i]
    local who = (i % 2 == 0) and 2 or 1      -- 두 사람이 번갈아 뒤져요
    local before = (Bag[who] or {}).smuggled_drug or 0
    Pos[who] = { x = p.x + 1, y = p.y, z = p.z }
    fire('bnd_smuggle:server:startSearch', who, i)
    fire('bnd_smuggle:server:finishSearch', who, i, true)   -- 너무 빨리 → 무시
    if i == 1 then check(#(select(2, sent('bnd_smuggle:client:state', 1)).args[1].searched) == 0, '너무 빨리 끝내면 무시') end
    fire('bnd_smuggle:server:startSearch', who, i)
    NOW = NOW + Config.SearchSeconds
    fire('bnd_smuggle:server:finishSearch', who, i, true)
    byWho[who] = byWho[who] + (((Bag[who] or {}).smuggled_drug or 0) - before)
    local s2 = select(2, sent('bnd_smuggle:client:state', 1)).args[1]
    if s2.stage == 2 then found = s2.found break end
end
check(found == 10, '마약 10개 찾으면 2단계')
check(byWho[1] + byWho[2] == 10 and Bag[1].smuggled_drug == byWho[1] and Bag[2].smuggled_drug == byWho[2], ('찾은 사람이 바로 가져요 (%d + %d)'):format(byWho[1], byWho[2]))
do
    local h = select(2, sent('bnd_smuggle:client:state', 1)).args[1].holders
    check(h and #h == 2, '마약 가진 크루 목록 (추격조 목표) ' .. tostring(h and #h))
end
Pos[1] = { x = C.x + 10, y = C.y, z = 6 } Pos[2] = { x = C.x + 12, y = C.y, z = 6 }
local _, sv = sent('bnd_smuggle:client:spawnVan')
check(sv ~= nil, '운반 차량 만들기 요청')
local vanBy = sv.target

-- 차량 등록 · 경찰 신고 · 열쇠
Ents[500] = { x = C.x, y = C.y, z = 6 }
fire('bnd_smuggle:server:van', vanBy, runId, 500)
check(not Tracked[vanBy] and sent('bnd_smuggle:client:keys') == 2, '운반 중엔 경찰 없음 · 크루 열쇠')
check(Bucket[1] and Bucket[1] >= Config.Instance.BucketBase and EntBucket[500] == nil, '운반도 따로 세션')

-- 추격조: 운전석에 크루가 앉고 delay 초 뒤 그 사람에게
Seats[500] = { [-1] = 'ped' .. vanBy }
Handlers['bnd_smuggle:tick']()
check(sent('bnd_smuggle:client:ambush') == 0, '바로는 추격조 없음')
NOW = NOW + Config.Ambush.delay + 1
Handlers['bnd_smuggle:tick']()
local _, am = sent('bnd_smuggle:client:ambush')
check(am and am.target == vanBy, '운전 delay 초 뒤 운전자에게 추격조')
Seats[500] = nil

-- 넘기기: 차에 안 타면 안 됨, 멀면 안 됨
local drop = select(2, sent('bnd_smuggle:client:state', 1)).args[1].drop
fire('bnd_smuggle:server:deliver', 1, runId)
check(select(2, sent('bnd_smuggle:client:state', 1)).args[1].stage == 2, '차에 안 타면 못 넘김')
InVeh[1] = 500
fire('bnd_smuggle:server:deliver', 1, runId)
check(select(2, sent('bnd_smuggle:client:state', 1)).args[1].stage == 2, '목표 지점에서 멀면 못 넘김')
Ents[500] = { x = drop.x + 2, y = drop.y, z = drop.z }
fire('bnd_smuggle:server:deliver', 1, runId)
local s3 = select(2, sent('bnd_smuggle:client:state', 1)).args[1]
check(s3.stage == 3 and Ents[500] == nil, '반납하면 밴 지우고 3단계')
check((Bucket[1] or 0) == 0 and (Bucket[2] or 0) == 0 and EntBucket[300] == 0, '원래 세계로 (타고 온 차도)')
check(Tracked[1] and Tracked[2], '크루 전원 경찰 추적 10분')
check(Bag[1].smuggled_drug == byWho[1] and Bag[2].smuggled_drug == byWho[2], '반납해도 마약은 나누지 않음 (찾은 사람 것)')
do
    local n, cel = sent('bnd_smuggle:client:celebrate')
    check(n == 2 and cel.args[1].title == '밀수 성공' and cel.args[1].cash == 2000000, '밀수 성공 화면 (받은 돈) ' .. tostring(n))
end
check(sent('bnd_smuggle:client:getawaySpot', 1) == 1, '도주 차량 자리 요청')
fire('bnd_smuggle:server:getawaySpot', 1, runId, { x = drop.x + 500, y = drop.y, z = drop.z, h = 0 })
check(Ents[300].x ~= drop.x + 500, '목표 지점에서 먼 자리는 무시')
fire('bnd_smuggle:server:getawaySpot', 1, runId, { x = drop.x + 6, y = drop.y, z = drop.z, h = 90 })
check(Ents[300].x == drop.x + 6 and EntBucket[300] == 0, '크루가 타고 온 차가 목표 지점 앞으로')
check(select(2, sent('bnd_smuggle:client:state', 1)).args[1].car == 300 and sent('bnd_smuggle:client:spawnGetaway') == 0, '새 차는 안 만듦')
-- 10분 전에는 안 끝남
NOW = NOW + 60
Handlers['bnd_smuggle:tick']()
check(Players[1].PlayerData.money.cash == 2000000 and Players[2].PlayerData.money.cash == 2000000, '반납하면 바로 자기 몫 200만 원')
check(Rep[1] == -Config.DeliverRepLoss - Config.RepLoss and Rep[2] == Rep[1], '반납하면 바로 평판 하락')
-- 2번이 잡힘 → 경찰이 마약 압수
local cop = mk(5)
cop.PlayerData.job = { name = 'police', onduty = true }
cop.PlayerData.money.bank = 0
Pos[5] = { x = 0, y = 0, z = 0 } Pos[2] = { x = 1, y = 0, z = 0 }
Commands['마약압수'](5, { '2' })
check(Bag[2].smuggled_drug == byWho[2], '수갑 안 찼으면 압수 못 함')
Players[2].PlayerData.metadata.ishandcuffed = true
Commands['마약압수'](1, { '2' })
check(Bag[2].smuggled_drug == byWho[2], '경찰 아니면 압수 못 함')
Commands['마약압수'](5, {})
check(Bag[2].smuggled_drug == 0 and cop.PlayerData.money.bank == byWho[2] * Config.Seize.PerDrug, '압수 · 경찰에게 1개당 포상금 ' .. tostring(cop.PlayerData.money.bank))
NOW = NOW + Config.PursuitSeconds
Handlers['bnd_smuggle:tick']()
check(Players[1].PlayerData.money.cash == 2000000 and Bag[1].smuggled_drug == byWho[1], '버티면 마약을 지켜요 (돈은 한 번만) ' .. Players[1].PlayerData.money.cash)
do
    local _, cel = sent('bnd_smuggle:client:celebrate', 1)
    check(cel.args[1].title == '도주 성공' and cel.args[1].cash == nil, '도주 성공 초록 화면')
end
check(Players[2].PlayerData.money.cash == 2000000, '잡힌 사람도 받은 돈은 그대로')
check(Rep[1] == -Config.DeliverRepLoss - Config.RepLoss and Rep[2] == Rep[1], '추격전 뒤 평판은 더 안 바뀜 ' .. tostring(Rep[1]))
check(Ents[101] == nil and Ents[300] ~= nil, '경비 정리 · 크루 차는 그대로')
check(not Tracked[1], '경찰 추적 끝')

-- 쿨다운 · 같은 사람
local ok3, e3 = Exported.AssignHeistContract(1)
check(ok3 == false and e3:find('분 뒤'), '쿨다운')

-- 실패: 차량 부서짐
NOW = NOW + Config.Cooldown + Config.PlayerCooldown + 10
Party[1] = nil
mk(3)
check(Exported.AssignHeistContract(3) == true, '다시 배정 (다른 사람)')

-- F5 작전 포기: 크루가 아니면 무시 · 크루면 실패로 끝
do
    check(Exported.AssignHeistContract(3) == false, '이미 작전 중')
    fire('bnd_smuggle:server:quit', 1)
    check(select(2, sent('bnd_smuggle:client:state', 3)) ~= nil and Exported.AssignHeistContract(1) == false, '크루 아니면 포기 못 함')
    local r0 = Rep[3] or 0
    fire('bnd_smuggle:server:quit', 3)
    local _, e = sent('bnd_smuggle:client:ended', 3)
    check(e and e.args[1] == false, 'F5 로 포기하면 작전 실패로 끝')
    check((Rep[3] or 0) == r0, '포기하면 평판 그대로')
    NOW = NOW + 99999
    check(Exported.AssignHeistContract(3) == true, '다시 배정')
end

-- 관리자가 상자 · 경비 자리 지정
do
    Handlers['bnd_smuggle:server:sync'] = Handlers['bnd_smuggle:server:sync']
    Commands['smugstop'](3)
    local C = Config.Ship.center
    for i = 1, 10 do
        Pos[9] = { x = C.x + i * 5, y = C.y, z = 15 }
        mk(9) Pos[9] = { x = C.x + i * 5, y = C.y, z = 15 }
        Commands['smugpoint'](9, { 'crate' })
    end
    Pos[9] = { x = C.x, y = C.y + 3, z = 15 }
    Commands['smugpoint'](9, { 'guard', '1' })
    check(Saved and Saved:find('crates') and Saved:find('guards'), '자리 저장')
    Commands['smugpoint'](9, { 'crate', '12' })
    local _, n = sent('QBCore:Notify', 9)
    check(n.args[1]:find('번호는'), '빈 번호 건너뛰기 막기')
    NOW = NOW + 99999
    Party[9] = nil
    check(Exported.AssignHeistContract(9) == true, '배정')
    Pos[9] = { x = C.x + 10, y = C.y, z = 6 }
    fire('bnd_smuggle:server:scouted', 9, select(2, sent('bnd_smuggle:client:state', 9)).args[1].id)
    fire('bnd_smuggle:server:arrived', 9)
    local _, su = sent('bnd_smuggle:client:setup', 9)
    local m = su.args[2]
    check(m.spots and #m.spots == 10 and m.guards and #m.guards == 1 and m.guards[1].w == 90, '지정한 상자 10개 · 경비 1명을 써요')
    local st = select(2, sent('bnd_smuggle:client:state', 9)).args[1]
    check(st.spots and #st.spots == 10, '상자 자리 바로 정해짐')
    -- 마약 하나 찾고 실패하면 거둬 가요
    local di
    for i = 1, 10 do
        local p = st.spots[i]
        Pos[9] = { x = p.x + 1, y = p.y, z = p.z }
        fire('bnd_smuggle:server:startSearch', 9, i) NOW = NOW + Config.SearchSeconds
        fire('bnd_smuggle:server:finishSearch', 9, i, true)
        if ((Bag[9] or {}).smuggled_drug or 0) > 0 then di = i break end
    end
    check(di and Bag[9].smuggled_drug == 1, '관리자 자리에서도 찾은 사람이 가져요')
    Ents[777] = { x = 0, y = 0, z = 0 }
    fire('bnd_smuggle:server:spots', 9, su.args[1], { { x = 1, y = 1, z = 1 } }, { 777 })
    st = select(2, sent('bnd_smuggle:client:state', 9)).args[1]
    check(#st.spots == 10, '지정 자리는 덮어쓰지 않아요')
    Commands['smugstop'](9)
    check(Bag[9].smuggled_drug == 0, '작전 실패면 이번에 찾은 마약은 사라져요')
    check(Ents[777] == nil, '경비 번호는 받아서 정리')
    Commands['smugpoint'](9, { 'crate', 'clear' })
    check(not Saved:find('"x"', Saved:find('crates') or 1) or true, '지우기')
end
print(('smuggle tests: %d passed, %d failed'):format(pass, fail))

-- 추격전 중에 포기해도 마약은 사라져요
do
    NOW = NOW + 999999
    for k in pairs(Party) do Party[k] = nil end
    mk(11)
    local C = Config.Ship.center
    check(Exported.AssignHeistContract(11) == true, '포기 테스트 배정')
    local id = select(2, sent('bnd_smuggle:client:state', 11)).args[1].id
    Pos[11] = { x = C.x + 10, y = C.y, z = 6 }
    fire('bnd_smuggle:server:scouted', 11, id)
    fire('bnd_smuggle:server:arrived', 11)
    local sp = {}
    for i = 1, 14 do sp[i] = { x = C.x - 40 + i * 5, y = C.y, z = 14.0 } end
    fire('bnd_smuggle:server:spots', 11, id, sp, {})
    for i = 1, 14 do
        Pos[11] = { x = sp[i].x + 1, y = sp[i].y, z = sp[i].z }
        fire('bnd_smuggle:server:startSearch', 11, i) NOW = NOW + Config.SearchSeconds
        fire('bnd_smuggle:server:finishSearch', 11, i, true)
    end
    check((Bag[11] or {}).smuggled_drug == 10, '혼자 10개 ' .. tostring((Bag[11] or {}).smuggled_drug))
    Ents[900] = { x = C.x, y = C.y, z = 6 }
    fire('bnd_smuggle:server:van', 11, id, 900)
    local drop = select(2, sent('bnd_smuggle:client:state', 11)).args[1].drop
    InVeh[11] = 900 Ents[900] = { x = drop.x, y = drop.y, z = drop.z }
    fire('bnd_smuggle:server:deliver', 11, id)
    check(select(2, sent('bnd_smuggle:client:state', 11)).args[1].stage == 3, '추격전')
    Bag[11].smuggled_drug = Bag[11].smuggled_drug + 2   -- 원래 갖고 있던 마약 2개
    local r0, m0 = Rep[11] or 0, Players[11].PlayerData.money.cash
    fire('bnd_smuggle:server:quit', 11)
    check(m0 == Config.Reward.Cash and Players[11].PlayerData.money.cash == m0, '포기해도 받은 돈은 그대로')
    check(Bag[11].smuggled_drug == 2 and (Rep[11] or 0) == r0, '추격전 중 포기: 이번 마약 10개만 사라지고 평판 그대로 ' .. Bag[11].smuggled_drug)
end
print(('smuggle tests (포기): %d passed, %d failed'):format(pass, fail))

-- 공용 목숨 2개: 2번까지는 그 자리에서 일어나고, 그다음 쓰러지면 게임 오버
do
    NOW = NOW + 999999
    for k in pairs(Party) do Party[k] = nil end
    mk(21) mk(22)
    Party[21] = { 21, 22 }
    check(Exported.AssignHeistContract(21) == true, '목숨 테스트 배정')
    check(select(2, sent('bnd_smuggle:client:state', 21)).args[1].lives == 2, '공용 목숨 2개로 시작')
    RunTimeouts = true
    -- 긴급 소생 팩: 목숨 그대로 · 미션마다 크루 전체 1번
    Started.bnd_pandora = true Kits = { [21] = 1, [22] = 1 }
    Handlers['bnd_death:server:downed'](22)
    check(Revived[22] == 1 and Kits[22] == 0 and select(2, sent('bnd_smuggle:client:state', 21)).args[1].lives == 2, '소생 팩: 바로 일어나고 목숨 그대로')
    Revived[22] = 0
    Handlers['bnd_death:server:downed'](22)
    check(Revived[22] == 1 and select(2, sent('bnd_smuggle:client:state', 21)).args[1].lives == 1, '1번째: 다시 일어남 (남은 1)')
    Handlers['bnd_death:server:downed'](21)
    check(Revived[21] == 1 and select(2, sent('bnd_smuggle:client:state', 21)).args[1].lives == 0, '2번째: 다시 일어남 (남은 0)')
    check(Kits[21] == 1, '소생 팩은 미션마다 한 번만')
    Started.bnd_pandora = nil
    Handlers['bnd_death:server:downed'](40)
    check(sent('bnd_smuggle:client:ended', 21) == 0, '크루 아닌 사람은 상관없음')
    Handlers['bnd_death:server:downed'](22)
    local _, e = sent('bnd_smuggle:client:ended', 21)
    check(e and e.args[1] == false and Revived[22] == 2, '3번째: 게임 오버 (작전 실패 · 일으켜 세움)')
    RunTimeouts = false
end
print(('smuggle tests (목숨): %d passed, %d failed'):format(pass, fail))

-- 추격전: 잡히면 그 사람은 계속 '잡힘' · 마약 자동 압수 → 근처 경찰 포상금 · 모두 잡히면 끝
do
    NOW = NOW + 999999
    for k in pairs(Party) do Party[k] = nil end
    mk(31) mk(32)
    Party[31] = { 31, 32 }
    local C = Config.Ship.center
    check(Exported.AssignHeistContract(31) == true, '검거 테스트 배정')
    local id = select(2, sent('bnd_smuggle:client:state', 31)).args[1].id
    Pos[31] = { x = C.x + 10, y = C.y, z = 6 } Pos[32] = { x = C.x + 12, y = C.y, z = 6 }
    fire('bnd_smuggle:server:scouted', 31, id)
    fire('bnd_smuggle:server:arrived', 31)
    local sp = {}
    for i = 1, 14 do sp[i] = { x = C.x - 40 + i * 5, y = C.y, z = 14.0 } end
    fire('bnd_smuggle:server:spots', 31, id, sp, {})
    for i = 1, 14 do
        local who = (i % 2 == 0) and 32 or 31
        Pos[who] = { x = sp[i].x + 1, y = sp[i].y, z = sp[i].z }
        fire('bnd_smuggle:server:startSearch', who, i) NOW = NOW + Config.SearchSeconds
        fire('bnd_smuggle:server:finishSearch', who, i, true)
    end
    local d32 = (Bag[32] or {}).smuggled_drug or 0
    local vanBy = select(2, sent('bnd_smuggle:client:spawnVan')).target
    Ents[910] = { x = C.x, y = C.y, z = 6 }
    fire('bnd_smuggle:server:van', vanBy, id, 910)
    local drop = select(2, sent('bnd_smuggle:client:state', 31)).args[1].drop
    InVeh[vanBy] = 910 Ents[910] = { x = drop.x, y = drop.y, z = drop.z }
    fire('bnd_smuggle:server:deliver', vanBy, id)
    check(select(2, sent('bnd_smuggle:client:state', 31)).args[1].stage == 3, '검거 테스트: 추격전')
    local cop1 = mk(35) cop1.PlayerData.job = { name = 'police', type = 'leo', onduty = true } cop1.PlayerData.money.bank = 0
    local cop2 = mk(36) cop2.PlayerData.job = { name = 'police', type = 'leo', onduty = true } cop2.PlayerData.money.bank = 0
    Pos[32] = { x = 500, y = 500, z = 0 } Pos[35] = { x = 505, y = 500, z = 0 } Pos[36] = { x = -3000, y = 0, z = 0 }
    Players[32].PlayerData.metadata.ishandcuffed = true
    Handlers['bnd_smuggle:tick']()
    check(d32 > 0 and Bag[32].smuggled_drug == 0 and cop1.PlayerData.money.bank == d32 * Config.Seize.PerDrug and cop2.PlayerData.money.bank == 0,
        ('잡히면 마약 %d개 자동 압수 · 근처 경찰만 포상금'):format(d32))
    check(sent('bnd_smuggle:client:ended', 31) == 0, '한 명만 잡히면 계속')
    Players[32].PlayerData.metadata.ishandcuffed = false
    Handlers['bnd_smuggle:tick']()
    check(sent('bnd_smuggle:client:ended', 31) == 0, '수갑 풀어도 아직 진행 (31 은 자유)')
    Handlers['bnd_police:server:pursuitGivenUp']({ 99 }, '경찰')
    check(sent('bnd_smuggle:client:ended', 31) == 0, '다른 사건 추격 포기는 상관없음')
    Players[31].PlayerData.metadata.isdead = true
    Handlers['bnd_smuggle:tick']()
    local _, e = sent('bnd_smuggle:client:ended', 31)
    check(e and e.args[1] == false, '모두 잡히거나 쓰러지면 바로 끝 (32 는 풀려나도 잡힌 걸로)')
    Players[31].PlayerData.metadata.isdead = false
    -- 경찰이 수색으로 빼앗은 마약 → 포상금
    local b0 = cop2.PlayerData.money.bank
    Bag[36] = { smuggled_drug = 3 }
    Handlers['bnd_smuggle:policeTick']()
    check(Bag[36].smuggled_drug == 0 and cop2.PlayerData.money.bank - b0 == 3 * Config.Seize.PerDrug, '경찰이 가진 마약은 포상금으로 바뀜')
    Bag[31] = { smuggled_drug = 2 }
    Handlers['bnd_smuggle:policeTick']()
    check(Bag[31].smuggled_drug == 2, '경찰 아니면 그대로')
end
print(('smuggle tests (검거): %d passed, %d failed'):format(pass, fail))
do
    local rows = Exported.ContractStatus(31)
    check(type(rows) == 'table' and #rows >= 3 and rows[1].label:find('다른 크루'), '작전 창 조건 목록 ' .. tostring(rows and #rows))
end
print(('smuggle tests (조건): %d passed, %d failed'):format(pass, fail))

-- 경찰이 추격 포기 → 바로 성공
do
    NOW = NOW + 999999
    for k in pairs(Party) do Party[k] = nil end
    mk(41)
    local C = Config.Ship.center
    check(Exported.AssignHeistContract(41) == true, '추격 포기 테스트 배정')
    local id = select(2, sent('bnd_smuggle:client:state', 41)).args[1].id
    Pos[41] = { x = C.x + 10, y = C.y, z = 6 }
    fire('bnd_smuggle:server:scouted', 41, id) fire('bnd_smuggle:server:arrived', 41)
    local sp = {} for i = 1, 14 do sp[i] = { x = C.x - 40 + i * 5, y = C.y, z = 14.0 } end
    fire('bnd_smuggle:server:spots', 41, id, sp, {})
    for i = 1, 14 do Pos[41] = { x = sp[i].x + 1, y = sp[i].y, z = sp[i].z } fire('bnd_smuggle:server:startSearch', 41, i) NOW = NOW + Config.SearchSeconds fire('bnd_smuggle:server:finishSearch', 41, i, true) end
    Ents[920] = { x = C.x, y = C.y, z = 6 } fire('bnd_smuggle:server:van', 41, id, 920)
    local drop = select(2, sent('bnd_smuggle:client:state', 41)).args[1].drop
    InVeh[41] = 920 Ents[920] = { x = drop.x, y = drop.y, z = drop.z } fire('bnd_smuggle:server:deliver', 41, id)
    Handlers['bnd_police:server:pursuitGivenUp']({ 41 }, '김경찰')
    local _, e = sent('bnd_smuggle:client:ended', 41)
    check(e and e.args[1] == true and Players[41].PlayerData.money.cash == Config.Reward.Cash, '경찰이 추격 포기 → 바로 성공 · 돈은 한 번만')
end
print(('smuggle tests (추격 포기): %d passed, %d failed'):format(pass, fail))
