-- 폐차 수리 (bnd_salvage). resources/[custom] 에서 실행
local V = {} V.__index = V V.__sub = function(a, b) return vector3(a.x - b.x, a.y - b.y, a.z - b.z) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end function vector4(x, y, z, w) local v = vector3(x, y, z) v.w = w return v end
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 io.stderr:write('FAIL ' .. l .. '\n') end end
dofile('bnd_salvage/config.lua')
local EV, EX, sent, bank, biz, clock, now = {}, {}, {}, {}, { [1] = 'tuning', [2] = 'tuning', [3] = 'rest_1' }, 0, 1800000000
os.time = function() return now end function GetGameTimer() return clock end function Wait() end function CreateThread() end function SetTimeout() end function print() end
function RegisterNetEvent(n, f) EV[n] = f end function AddEventHandler(n, f) EV[n] = f end function GetCurrentResourceName() return 'bnd_salvage' end
function TriggerClientEvent(n, s, a) sent[#sent + 1] = { n = n, s = s, a = a } end
local cars, pos, seat, eng, states, keysOf = {}, { p1 = vector3(0, 0, 0), p2 = vector3(0, 0, 0), p3 = vector3(0, 0, 0) }, {}, {}, {}, {}
function GetPlayerPed(s) return 'p' .. s end function GetPlayerName() return 'x' end function GetEntityCoords(e) return pos[e] end function GetResourceState() return 'started' end
function GetAllVehicles() local l = {} for v in pairs(cars) do l[#l + 1] = v end return l end
local seq = 100
function CreateVehicleServerSetter(h, _, x, y, z) seq = seq + 1 cars[seq] = true pos[seq] = vector3(x, y, z) eng[seq] = 1000 return seq end
function GetEntityHeading() return 0 end function FreezeEntityPosition() end
function DoesEntityExist(v) return cars[v] == true end function DeleteEntity(v) cars[v] = nil end function joaat(s) return s end
function SetVehicleNumberPlateText() end function NetworkGetNetworkIdFromEntity(v) return v end function GetPedInVehicleSeat(v) return seat[v] or 0 end function GetVehicleEngineHealth(v) return eng[v] end
function Entity(v) states[v] = states[v] or {} return { state = { set = function(_, k, x) states[v][k] = x end } } end
local function mk(s) return { PlayerData = { source = s, citizenid = 'C' .. s, metadata = {} }, Functions = { AddMoney = function(t, n) assert(t == 'bank') bank[s] = (bank[s] or 0) + n end } } end
local Ps, blocked = { mk(1), mk(2), mk(3) }, nil
local QB = { Shared = { Vehicles = {} }, Functions = { GetPlayer = function(s) return Ps[s] end } }
local shop = vector4(-337, -136, 38, 0)
exports = setmetatable({}, { __call = function(_, n, f) EX[n] = f end, __index = function(_, r)
    if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
    if r == 'bnd_group' then return { BusinessOf = function(_, s) return biz[s] end } end
    if r == 'bnd_tuning' then return { Shops = function() return { { name = 'A', pos = shop }, { name = 'B', pos = vector4(1000, 1000, 0, 0) } } end } end
    if r == 'bnd_work' then return { BlockReason = function() return blocked end } end
    if r == 'qb-vehiclekeys' then return { GiveKeys = function(_, s, p) keysOf[s] = p end, RemoveKeys = function(_, s) keysOf[s] = nil end } end
end })
local inv, room, cash, CMD = { {}, {}, {} }, true, 0, {}
QB.Functions.CreateUseableItem = function() end QB.Commands = { Add = function(n, _, _, _, f, perm) CMD[n] = perm end } QB.Shared.Items = {}
function NetworkGetEntityFromNetworkId(n) return n end function GetEntityModel() return 'imp_prop_axel_stand_01a' end
local INV = { GetItemCount = function(_, s, i) return inv[s][i] or 0 end, CanAddItem = function() return room end,
    AddItem = function(_, s, i) if not room then return false end inv[s][i] = (inv[s][i] or 0) + 1 return true end,
    RemoveItem = function(_, s, i) if (inv[s][i] or 0) < 1 then return false end inv[s][i] = inv[s][i] - 1 return true end }
local mt = getmetatable(exports) local base = mt.__index mt.__index = function(t, r) if r == 'qb-inventory' then return INV end return base(t, r) end
for s = 1, 3 do Ps[s].PlayerData.money = { cash = 0, bank = 0 } Ps[s].Functions.RemoveMoney = function(t, n) local m = Ps[s].PlayerData.money if m[t] < n then return false end m[t] = m[t] - n return true end end
for s = 1, 3 do inv[s].jack_stand = 1 end 
local CB, files = {}, {} QB.Functions.CreateCallback = function(n, f) CB[n] = f end
function LoadResourceFile(_, f) return files[f] end function SaveResourceFile(_, f, d) files[f] = d end json = { encode = function(t) local c = {} for i, x in ipairs(t) do c[i] = x end return c end, decode = function(t) return t end }
function GetEntityHeading() return 0 end INV.GetFreeWeight = function() return 1e6 end INV.GetSlots = function() return 0, 40 end
QB.Commands.Add = function(n, _, _, _, f, perm) CMD[n] = { fn = f, perm = perm } end
local function shop(s, act, cart) local r CB['bnd_salvage:server:shop'](s, function(x) r = x end, act, cart) return r end
dofile('bnd_salvage/zones_server.lua') dofile('bnd_salvage/catalog.lua') dofile('bnd_salvage/parts_server.lua')
-- 상점 자리: 기본 자리는 안 나오고, 옮겨 둔 자리만 가져와요
local function shopList() for i = #sent, 1, -1 do if sent[i].n == 'bnd_salvage:client:shops' then return sent[i].a end end end
BndLoadShops() check(#shopList() == 0, '기본 상점 3곳은 안 나옴')
Config.PartsShops[2].pos = vector4(700, 700, 5, 90) BndLoadShops() check(#shopList() == 1 and shopList()[1].x == 700, '/partspoint 로 옮긴 자리만 가져옴')
pos.p1 = vector3(700, 703, 5) CMD['부품상점삭제'].fn(1) check(#shopList() == 0, '상점 삭제') BndLoadShops() check(#shopList() == 0, '지운 뒤 재시작해도 안 돌아옴')
pos.p1 = vector3(500, 500, 5) CMD['부품상점추가'].fn(1) CMD['부품상점추가'].fn(1) check(#shopList() == 1, '상점 추가 · 겹치면 안 됨') BndLoadShops() check(#shopList() == 1, '재시작해도 남음')
check(CMD['부품상점추가'].perm == 'admin' and CMD['부품상점삭제'].perm == 'admin', '상점 명령 관리자')
pos.p1 = vector3(0, 0, 0)
dofile('bnd_salvage/server.lua')
local function st(s) for i = #sent, 1, -1 do if sent[i].n == 'bnd_salvage:client:state' and sent[i].s == s then return sent[i].a end end end
local function ev(n, s, ...) _G.source = s EV['bnd_salvage:server:' .. n](...) end
check(EX.Start(3).ok == false, '다른 사업체 직원은 못 받아요')
blocked = '출근 중' check(EX.Start(1).error == '출근 중', '다른 일 중이면 막힘') blocked = nil
check(EX.Start(1).ok, '의뢰 받기') local a = st(1) local v = a.net
check(states[v].salvageOwner == 'C1' and keysOf[1], '내 차 표시 · 열쇠') check(EX.Start(1).ok == false, '두 번 못 받아요')
-- 도착
ev('arrive', 1) check(st(1).stage == 1, '운전석이 아니면 안 됨') seat[v] = 'p1' ev('arrive', 1) check(st(1).stage == 1, '정비소가 아니면 안 됨')
pos[v] = vector3(-337, -136, 38) pos.p1 = pos[v] ev('begin', 1, 1) check(#sent > 0 and sent[#sent].n ~= 'bnd_salvage:client:game', '도착 전엔 못 고침')
ev('arrive', 1) check(st(1).stage == 2, '도착')
EX.Start(2) local b = st(2) seat[b.net] = 'p2' pos[b.net] = pos[v] pos.p2 = pos[v] ev('arrive', 2) check(st(2).stage == 1, '같은 정비소는 한 대씩')
EX.Quit(2) check(not cars[b.net] and keysOf[2] == nil and EX.Start(2).ok == false, '포기 → 차 · 열쇠 정리 · 쿨타임') now = now + 599 check(EX.Start(2).ok == false, '9분 59초') now = now + 1 check(EX.Start(2).ok, '10분 뒤') EX.Quit(2)
-- 점수
local function raw(s, id, score, ms) ev('begin', s, id) clock = clock + (ms or 5000) ev('score', s, id, score) end
-- 타이어는 말목 → 빼기 → 새 타이어 → 끼우기까지 한 번에
local function play(s, id, score, ms)
    local x = st(s) local t = x and x.tasks[id]
    if t and t.kind:find('door') then inv[s].car_door = 1 end
    if t and t.kind == 'engine_swap' then raw(s, id, score, ms) for _, p in ipairs(Config.Engine.Parts) do inv[s][p.item] = 1 end end
    if not t or t.kind ~= 'tire' then return raw(s, id, score, ms) end
    ev('raise', s) raw(s, id, score, ms) inv[s].old_tire = 0 inv[s].new_tire = 1 raw(s, id, score, ms)
end
ev('score', 1, 1, 100) check(not st(1).tasks[1].done, '시작 없이 점수 못 보냄') play(1, 1, 100, 1000) check(not st(1).tasks[1].done, '너무 빠르면 무효')
pos.p1 = vector3(0, 0, 0) play(1, 1, 100) check(not st(1).tasks[1].done, '멀면 못 고침') pos.p1 = pos[v]
ev('begin', 1, 1) ev('score', 1, 1, 0 / 0)
local tasks = st(1).tasks local g = st(1).max
for _, t in ipairs(tasks) do play(1, t.id, 9999) end
check(bank[1] == g, '9999점을 보내도 등급 최고 보상까지만 ' .. tostring(bank[1])) check(st(1) == nil and EX.Info(1).cooldown == 600, '끝나면 쿨타임')
local paid = bank[1] play(1, 1, 100) check(bank[1] == paid, '두 번 못 받음')
-- 여러 번: 상태 · 보상 범위
local kinds, grades, okR, okT = {}, {}, true, true
local swapped, okS = 0, true
for i = 1, 3000 do
    now = now + 601 cars = {} assert(EX.Start(1).ok) local s = st(1) seat[s.net] = 'p1' pos[s.net] = pos.p1 ev('arrive', 1) s = st(1)
    grades[s.grade] = (grades[s.grade] or 0) + 1
    local want = ({ ['실속형'] = 4, ['중급'] = 5, ['하이엔드'] = 6 })[s.grade] if #s.tasks ~= want then okT = false end
    local tire = {}
    for k, t in ipairs(s.tasks) do kinds[t.kind] = true
        if t.kind == 'paint' and (k ~= #s.tasks or not t.color) then okT = false end
        if t.kind == 'tire' then if tire[t.idx] then okT = false end tire[t.idx] = true end end
    if not s.tasks[1].kind:find('engine') or s.tasks[2].kind ~= 'rust' then okT = false end
    local sc = (i % 3) * 50 bank[1] = 0
    for _, t in ipairs(s.tasks) do
        local net, rusty = s.net, s.rusty
        play(1, t.id, sc)
        local n = st(1) or n
        if t.kind == 'rust' and n then
            if rusty then swapped = swapped + 1 if n.net == net or cars[net] or not cars[n.net] or states[n.net].salvageOwner ~= 'C1' or n.rusty then okS = false end
            elseif n.net ~= net then okS = false end
        end
    end
    if bank[1] ~= math.floor(s.max * (0.4 + 0.6 * sc / 100) + 0.5) or bank[1] > 30000000 then okR = false end
end
check(okS and swapped > 500, '녹을 벗기면 깨끗한 차로 바뀜 ' .. swapped)
for _, m in ipairs(Config.Grades[1].models) do check(Config.RustyModels[m], '녹슨 모델 짝 ' .. m) end
check(okR, '보상 = 등급 × (40% + 점수 60%) · 최대 3천만원') check(okT, '고칠 곳 구성 · 도색은 마지막')
for _, k in ipairs({ 'engine_fix', 'engine_swap', 'tire', 'door_attach', 'door_swap', 'glass', 'rust', 'paint' }) do check(kinds[k], '나온 적 있음 ' .. k) end
for k, p in pairs({ ['실속형'] = 50, ['중급'] = 35, ['하이엔드'] = 15 }) do check(math.abs((grades[k] or 0) / 30 - p) < 4, k .. ' 확률') end
-- 타이어 순서
repeat now = now + 601 EX.Quit(1) now = now + 601 EX.Start(1) local s = st(1) local k for i, t in ipairs(s.tasks) do if t.kind == 'tire' then k = i end end
    if k then
        seat[s.net] = 'p1' pos[s.net] = pos.p1 ev('raise', 1) check(not st(1).raised, '도착 전엔 못 띄움') ev('arrive', 1) inv[1] = {}
        ev('raise', 1) check(not st(1).raised, '말목 아이템 없으면 못 띄움') inv[1].jack_stand = 1
        raw(1, k, 100) check(not st(1).tasks[k].step, '말목 없이는 못 뺌') ev('raise', 1) check(st(1).raised, '말목')
        ev('stands', 1, { 9001, 9002 }) cars[9001] = true cars[9002] = true
        inv[1].old_tire = 2 raw(1, k, 80) check(not st(1).tasks[k].step, '두 개 들고 있으면 못 뺌') inv[1] = { jack_stand = 1 }
        room = false raw(1, k, 80) check(not st(1).tasks[k].step, '가방 꽉 차면 못 뺌') room = true
        raw(1, k, 80) check(st(1).tasks[k].step == 'off' and inv[1].old_tire == 1 and not st(1).tasks[k].done, '폐타이어 지급')
        raw(1, k, 100) check(st(1).tasks[k].step == 'off', '새 타이어 없으면 못 끼움')
        -- 상점
        local spot, was = vector3(500, 500, 5), pos.p1
        shop(1, 'sell') check(inv[1].old_tire == 1, '상점에서 멀면 못 팜') pos.p1 = vector3(spot.x, spot.y, spot.z)
        local got = 0 Ps[1].Functions.AddMoney = function(t, n) got = got + n if t == 'bank' then bank[1] = (bank[1] or 0) + n end end
        shop(1, 'sell') shop(1, 'sell') check(got == 500000 and inv[1].old_tire == 0, '폐타이어 +50만원 한 번만')
        shop(1, 'buy', { { item = 'new_tire', n = 1 } }) check((inv[1].new_tire or 0) == 0, '돈 없으면 못 삼') Ps[1].PlayerData.money.bank = 1500000 shop(1, 'buy', { { item = 'new_tire', n = 1 } })
        check(inv[1].new_tire == 1 and Ps[1].PlayerData.money.bank == 500000, '새 타이어 -100만원') Ps[1].PlayerData.money.cash = 5000000 shop(1, 'buy', { { item = 'new_tire', n = 1 } }) shop(1, 'buy', { { item = 'new_tire', n = 1 } }) check(inv[1].new_tire == 2, '두 개까지만')
        local c0 = Ps[1].PlayerData.money.cash shop(1, 'buy', { { item = 'jack_stand', n = 1 } }) check(inv[1].jack_stand == 1 and Ps[1].PlayerData.money.cash == c0, '이미 있으면 안 삼')
        inv[1].jack_stand = 0 shop(1, 'buy', { { item = 'jack_stand', n = 1 } }) check(inv[1].jack_stand == 1 and Ps[1].PlayerData.money.cash == c0 - 300000, '말목 사기')
        pos.p1 = was ev('begin', 1, k) check(st(1).tasks[k].step == 'mount' and inv[1].new_tire == 1, '끼우면 새 타이어를 씀')
        raw(1, k, 60) check(st(1).tasks[k].done and st(1).tasks[k].score == 70 and inv[1].new_tire == 1, '빼기 · 끼우기 평균 점수 · 두 번 안 씀')
        local more for _, t in ipairs(st(1).tasks) do if t.kind == 'tire' and not t.done then more = true end end
        check(st(1).raised == (more == true), '다 갈면 차를 내림') EX.Quit(1) check(not cars[9001] and not cars[9002], '말목 치움')
    end until k
-- 엔진 교체
repeat now = now + 601 EX.Quit(1) now = now + 601 EX.Start(1) local s = st(1) local e = s.tasks[1]
    if e.kind == 'engine_swap' then
        seat[s.net] = 'p1' pos[s.net] = pos.p1 ev('arrive', 1) inv[1] = {}
        raw(1, 1, 80) check(st(1).tasks[1].step == 'out' and not st(1).tasks[1].done, '분해 → 엔진 들어냄') raw(1, 1, 100) check(st(1).tasks[1].step == 'out', '부품 없으면 조립 못 함')
        local was, m, cart, sum = pos.p1, Ps[1].PlayerData.money, {}, 0 for _, p in ipairs(Config.Engine.Parts) do cart[#cart + 1] = { item = p.item, n = 1 } sum = sum + p.price end
        m.cash, m.bank = 0, 5000000 check(shop(1, 'buy', cart).ok == false, '상점에서 멀면 못 삼') pos.p1 = vector3(500, 500, 5)
        for _, bad in ipairs({ { { item = 'weapon_pistol', n = 1 } }, { { item = 'engine_oil', n = -1 } }, { { item = 'engine_oil', n = 0.5 } }, { { item = 'engine_block', n = 2 } }, { { item = 'engine_oil', n = 1 }, { item = 'engine_oil', n = 1 } }, {}, 'x' }) do check(shop(1, 'buy', bad).ok == false and m.bank == 5000000, '이상한 장바구니 거절') end
        local r = shop(1, 'buy', cart) check(r.ok and m.bank == 5000000 - sum and r.have.engine_oil == 1, '부품 6가지 한 번에 결제 ' .. sum) pos.p1 = was
        inv[1].engine_oil = 0 ev('begin', 1, 1) check(st(1).tasks[1].step == 'out' and inv[1].engine_block == 1, '하나라도 없으면 안 씀') inv[1].engine_oil = 1
        raw(1, 1, 100) check(st(1).tasks[1].done and st(1).tasks[1].score == 90 and inv[1].engine_block == 0 and inv[1].engine_oil == 0, '조립 완료 · 평균 점수 · 부품 사용') EX.Quit(1)
    end until e.kind == 'engine_swap'
-- 문
repeat now = now + 601 EX.Quit(1) now = now + 601 EX.Start(1) local s = st(1) local k for i, t in ipairs(s.tasks) do if t.kind:find('door') then k = i end end
    if k then
        seat[s.net] = 'p1' pos[s.net] = pos.p1 ev('arrive', 1) inv[1] = { jack_stand = 1 }
        raw(1, k, 100) check(not st(1).tasks[k].done and not st(1).tasks[k].step, '새 문 없으면 못 닮')
        local was, sp, m = pos.p1, vector3(500, 500, 5), Ps[1].PlayerData.money pos.p1 = vector3(sp.x, sp.y, sp.z) m.cash = 2000000
        shop(1, 'buy', { { item = 'car_door', n = 1 } }) shop(1, 'buy', { { item = 'car_door', n = 1 } }) check(inv[1].car_door == 1 and m.cash == 1500000, '새 문 -50만원 · 하나만') pos.p1 = was
        ev('begin', 1, k) check(st(1).tasks[k].step == 'fit' and inv[1].car_door == 0, '문을 가져다 댐') raw(1, k, 90) check(st(1).tasks[k].done and st(1).tasks[k].score == 90, '문 완료') EX.Quit(1)
    end until k
-- 네모 판정
local zz = { x = 0, y = 0, z = 0, h = 90, w = 4, l = 10 }
check(BndInZone(zz, vector3(4.9, 1.9, 1)) and not BndInZone(zz, vector3(1.9, 4.9, 1)) and not BndInZone(zz, vector3(0, 0, 9)), '돌아간 네모 · 높이')
-- 구역 나누기
local was = pos.p1
check(CMD['수리구역추가'].perm == 'admin' and CMD['도색구역추가'].perm == 'admin' and CMD['구역삭제'].perm == 'admin', '구역 명령 관리자')
pos.p1 = vector3(2000, 0, 11) CMD['수리구역추가'].fn(1, { '4', '8' }) check(#BndZones('repair') == 1 and BndZones('repair')[1].z == 10, '정하면 튜닝샵 자리는 안 씀') pos.p1 = vector3(3000, 0, 11) CMD['도색구역추가'].fn(1, {})
check(BndZones('paint')[1].w == 5 and BndZones('paint')[1].l == 8 and files['zones.json'], '기본 크기 · 저장')
local function goto_(s, x, y) seat[s.net] = 'p1' pos[s.net] = vector3(x, y, 11) pos.p1 = pos[s.net] ev('arrive', 1) return st(1) end
now = now + 601 EX.Quit(1) now = now + 601 EX.Start(1) local s = st(1) check(s.place == 'repair' and s.zones[1].x == 2000, '먼저 수리 구역')
check(goto_(s, 3000, 0).stage == 1, '도색 구역에 먼저 못 감') check(goto_(s, 2002.5, 0).stage == 1, '네모 밖 (가로)') check(goto_(s, 2001.5, 3.5).stage == 2, '네모 안')
play(1, 2, 100) check(not st(1).tasks[2].done, '수리 구역에서 녹 제거 못 함')
for _, t in ipairs(s.tasks) do if t.kind ~= 'rust' and t.kind ~= 'paint' then play(1, t.id, 100) end end
s = st(1) check(s.stage == 1 and s.place == 'paint' and s.zones[1].x == 3000 and s.left == Config.DriveMinutes * 60, '수리 끝 → 도색 구역으로')
play(1, 2, 100) check(not st(1).tasks[2].done, '가는 중엔 못 함') eng[s.net] = 1000 BndSalvageCheck() check(st(1), '가는 중 정상')
s = goto_(s, 3000, 2) check(s.stage == 2, '도색 구역 도착') bank[1] = 0 Ps[1].Functions.AddMoney = function(t, n) bank[1] = bank[1] + n end
local max = s.max for _, t in ipairs(s.tasks) do if not t.done then play(1, t.id, 100) end end check(st(1) == nil and bank[1] == max, '도색까지 하면 보상 ' .. bank[1])
pos.p1 = vector3(3000, 0, 11) CMD['구역삭제'].fn(1) check(#BndZones('paint') == 0, '구역 삭제') pos.p1 = vector3(2000, 0, 11) CMD['구역삭제'].fn(1) check(#BndZones('repair') == 2, '다 지우면 튜닝샵 자리로') pos.p1 = was
-- 도색 순서
repeat now = now + 601 EX.Start(1) local s = st(1) local p = s.tasks[#s.tasks] seat[s.net] = 'p1' pos[s.net] = pos.p1 ev('arrive', 1)
    if p.kind == 'paint' then play(1, p.id, 100) check(not st(1).tasks[#s.tasks].done, '도색 먼저 못 함') end EX.Quit(1) until p.kind == 'paint'
-- 실패
now = now + 601 EX.Start(1) local s = st(1) eng[s.net] = 50 BndSalvageCheck() check(st(1), '망가뜨리기 전엔 엔진 안 봄') ev('ready', 1) BndSalvageCheck() check(st(1) == nil and not cars[s.net], '엔진이 죽으면 실패')
now = now + 601 EX.Start(1) now = now + 1201 BndSalvageCheck() check(st(1) == nil, '20분 지나면 실패')
now = now + 601 EX.Start(1) s = st(1) _G.source = 1 EV.playerDropped() check(not cars[s.net], '나가면 차 정리')
io.write(('salvage: %d passed, %d failed\n'):format(pass, fail))
