-- 크리스마스 선물상자 (bnd_xmas). resources/[custom] 에서 실행
local V = {} V.__index = V V.__sub = function(a, b) return vector3(a.x - b.x, a.y - b.y, a.z - b.z) end
V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
function GetCurrentResourceName() return 'bnd_xmas' end
function LoadResourceFile() return nil end function SaveResourceFile() end
local kvp = {}
function GetResourceKvpInt(k) return kvp[k] or 0 end function SetResourceKvpInt(k, v) kvp[k] = v end
function GetResourceKvpString(k) return kvp[k] end function SetResourceKvp(k, v) kvp[k] = v end
json = { encode = function() return 'x' end, decode = function() return nil end }
local clock, now = 0, 1800000000
os.time = function() return now end
function GetGameTimer() return clock end function CreateThread() end function Wait() end
local EV, CMD, sent = {}, {}, {}
function RegisterNetEvent(n, f) EV[n] = f end function AddEventHandler() end
function TriggerClientEvent(n, s, a, b) sent[#sent + 1] = { n = n, s = s, a = a, b = b } end
function GetPlayerName(s) return 'P' .. s end function GetPlayerPed(s) return s end function GetEntityHeading() return 0 end
local pos = { [1] = vector3(0, 0, 0), [2] = vector3(0, 0, 0) }
function GetEntityCoords(e) return pos[e] end
local env = {} local f = io.open('../[qb]/qb-core/shared/items.lua'):read('a')
local Items = {}
for name in f:gmatch("\n%s+([%w_]+)%s*=%s*{%s*name") do Items[name] = { label = name, weight = 100 } end
local cash, bag, free, slots = {}, {}, 1e6, 40
local function mk(id) return { PlayerData = { source = id, citizenid = 'C' .. id, metadata = {} }, Functions = { AddMoney = function(t, n) cash[id] = (cash[id] or 0) + n end } } end
local Ps = { mk(1), mk(2) }
local QB = { Shared = { Items = Items }, Functions = { GetPlayer = function(s) return Ps[s] end }, Commands = { Add = function(n, _, _, _, fn, perm) CMD[n] = { fn = fn, perm = perm } end } }
local carMode, cars = 'ok', 0
exports = setmetatable({}, { __index = function(_, r)
    if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
    if r == 'qb-inventory' then return { GetFreeWeight = function() return free end, GetSlots = function() return 0, slots end,
        AddItem = function(_, s, it, n) bag[#bag + 1] = it return true end } end
    if r == 'bnd_dealer' then return { GiveRandomCar = function(_, s, max) assert(max == 60000000) if carMode == 'err' then error('꺼짐') end if carMode == 'none' then return nil end cars = cars + 1 return { name = '차', plate = 'P', garage = 'G' } end } end
end })
print_ = print local realprint = print print = function() end
dofile('bnd_xmas/config.lua') dofile('bnd_xmas/server.lua')
print = realprint
local quiet = function(fn, ...) print = function() end fn(...) print = realprint end
-- 설정 확인
local sum, by = 0, {}
for _, r in ipairs(Config.Rewards) do sum = sum + r.chance by[r.label] = r
    for _, it in ipairs(r.items or {}) do check(Items[it], '아이템 있음: ' .. it) end end
check(sum == 100, '확률 합 100')
check(by['음식'].chance == 40 and by['음식'].pick == 2 and by['현금'].chance == 30 and by['현금'].cash == 10000000 and by['총기'].chance == 10 and by['의료용품'].chance == 15 and by['차량'].chance == 5 and by['차량'].carMax == 60000000, '요청한 확률')
check(Items.christmas_cookie and Items.christmas_candy, '쿠키 · 사탕 아이템')
local _, n = f:gsub("christmas_%w+', label = '크리스마스 [^']+'.-description = '메리 크리스마스!'", '') check(n == 2, '설명 메리 크리스마스!')
for _, c in ipairs({ '선물추가', '선물삭제', '선물보기', '크리스마스' }) do check(CMD[c] and CMD[c].perm == 'admin', '관리자 전용 ' .. c) end
-- 자리 없이 시작
local function boxes() local b for _, m in ipairs(sent) do if m.n == 'bnd_xmas:client:boxes' then b = m.a end end local k = 0 for _ in pairs(b or {}) do k = k + 1 end return k, b end
CMD['크리스마스'].fn(1, { '시작' }) check(kvp.on ~= 1, '자리 없으면 시작 안 됨')
for i = 1, 15 do pos[1] = vector3(i * 10, 0, 0) CMD['선물추가'].fn(1, {}) end
CMD['선물추가'].fn(1, {}) check(boxes() == 0, '꺼져 있으면 상자 없음')
CMD['크리스마스'].fn(1, { '시작' }) local k, B = boxes() check(k == 10, '15곳 중 10개만 나옴')
for _, b in pairs(B) do local d = math.sqrt((b.ax - b.x) ^ 2 + (b.ay - b.y) ^ 2) check(d >= 19.9 and d <= 80.1, '원 안 · 가운데는 아님') end
-- 열기
local function openOne(src, id, b)
    pos[src] = vector3(b.x, b.y, b.z) _G.source = src
    EV['bnd_xmas:server:begin'](id) clock = clock + 3000 EV['bnd_xmas:server:finish'](id)
end
local id, b = next(B)
_G.source = 1 pos[1] = vector3(b.x + 50, 0, 0) EV['bnd_xmas:server:begin'](id) clock = clock + 3000 EV['bnd_xmas:server:finish'](id) check(#bag == 0, '멀면 못 염')
pos[1] = vector3(b.x, 0, 0) EV['bnd_xmas:server:finish'](id) check(#bag == 0, '시작 없이 끝내기 안 됨')
EV['bnd_xmas:server:begin'](id) clock = clock + 500 EV['bnd_xmas:server:finish'](id) check(#bag == 0, '너무 빨리 끝내기 안 됨')
free = 0 openOne(1, id, b) check(#bag == 0 and B[id], '가방 무거우면 못 열고 상자는 남음') free = 1e6
slots = 1 openOne(1, id, b) check(#bag == 0, '빈칸 없으면 못 염') slots = 40
-- 두 사람이 같은 상자
pos[2] = vector3(b.x, 0, 0) _G.source = 1 EV['bnd_xmas:server:begin'](id) _G.source = 2 EV['bnd_xmas:server:begin'](id) clock = clock + 3000
quiet(function() _G.source = 1 EV['bnd_xmas:server:finish'](id) end) local before = #bag
_G.source = 2 EV['bnd_xmas:server:finish'](id) check(before >= 2 and #bag == before, '먼저 연 사람만')
check(bag[1] == 'christmas_cookie' and bag[2] == 'christmas_candy', '쿠키 · 사탕 무조건')
-- 하루 제한
Config.ActiveCount = 15
local function restart() quiet(CMD['크리스마스'].fn, 1, { '시작' }) local _, x = boxes() return x end
local cnt = 1
for i, bb in pairs(restart()) do local was = #bag quiet(openOne, 1, i, bb) if #bag > was then cnt = cnt + 1 end end
check(cnt == 10, '하루 10개까지 (연 수 ' .. cnt .. ')')
now = now + 86400 local x = restart() local i1, b1 = next(x) local was = #bag quiet(openOne, 1, i1, b1) check(#bag > was, '다음 날 다시')
-- 확률 (20000번)
Config.DailyLimit = 0
local N, c = 20000, { food = 0, cash = 0, gun = 0, med = 0, car = 0 }
local kind = {} for _, i in ipairs(by['음식'].items) do kind[i] = 'food' end for _, i in ipairs(by['총기'].items) do kind[i] = 'gun' end for _, i in ipairs(by['의료용품'].items) do kind[i] = 'med' end
local done, okItems, seen = 0, true, {}
while done < N do
    for i, bb in pairs(restart()) do
        if done >= N then break end
        bag = {} local c0, k0 = cash[1] or 0, cars quiet(openOne, 1, i, bb) done = done + 1
        local t = kind[bag[3]] if t then c[t] = c[t] + 1 seen[bag[3]] = true elseif cars > k0 then c.car = c.car + 1 elseif (cash[1] or 0) - c0 == 10000000 then c.cash = c.cash + 1 else okItems = false end
        if t == 'food' and (#bag ~= 4 or bag[3] == bag[4]) then okItems = false end
        if (t == 'gun' or t == 'med') and #bag ~= 3 then okItems = false end
    end
end
check(okItems, '보상 모양 (음식은 서로 다른 2개)')
for k2, want in pairs({ food = 40, cash = 30, gun = 10, med = 15, car = 5 }) do check(math.abs(c[k2] / N * 100 - want) < 1.5, k2 .. ' 확률 ' .. c[k2] / N * 100) end
for it in pairs(kind) do check(seen[it], '나온 적 있음 ' .. it) end
-- 차가 없거나 판매소가 꺼져 있으면 현금
Config.Rewards = { by['차량'] }
for _, m in ipairs({ 'none', 'err' }) do carMode = m cash[1] = 0 local i, bb = next(restart()) quiet(openOne, 1, i, bb) check(cash[1] == 10000000, '차 대신 현금 ' .. m) end
local function trees() local t, to for _, m in ipairs(sent) do if m.n == 'bnd_xmas:client:trees' then t, to = m.a, m.s end end return #(t or {}), to, t end
for _, m in ipairs(Config.Models) do check(m:find('giftbox_small') or m:find('giftbox_long'), '작은 · 긴 상자만') end check(#Config.Models == 2, '상자 2종')
CMD['크리스마스'].fn(1, { '종료' }) pos[1] = vector3(500, 0, 30) CMD['트리추가'].fn(1, {}) local tn, to, tl = trees()
check(tn == 1 and to == 1 and math.abs(tl[1].y - 4) < 1e-6, '꺼져 있으면 관리자만 미리보기 · 4m 앞')
quiet(CMD['크리스마스'].fn, 1, { '시작' }) tn, to = trees() check(tn == 1 and to == -1, '시작하면 모두에게 트리')
pos[1] = vector3(900, 0, 30) CMD['트리삭제'].fn(1, {}) check(trees() == 1, '멀면 안 지움') pos[1] = vector3(500, 0, 30) CMD['트리삭제'].fn(1, {}) check(trees() == 0, '트리 삭제')
CMD['트리추가'].fn(1, {}) CMD['크리스마스'].fn(1, { '종료' }) check(trees() == 0, '종료하면 트리도 사라짐')
check(CMD['트리추가'].perm == 'admin' and CMD['트리삭제'].perm == 'admin', '트리 명령 관리자 전용')
CMD['크리스마스'].fn(1, { '종료' }) check(boxes() == 0 and kvp.on == 0, '종료')
print(('xmas: %d passed, %d failed'):format(pass, fail))
