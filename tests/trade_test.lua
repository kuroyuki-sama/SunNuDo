-- 1:1 거래 (bnd_trade) 서버 시험. 실행: 저장소 맨 위에서 lua5.4 tests/trade_test.lua
local R = 'QBCoreFramework_18F228.base/resources/[custom]/bnd_trade/'
local V = {} V.__index = V V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
dofile(R .. 'config.lua')
local ITEMS = { water = { label = '물', weight = 500, image = 'water.png' }, lockpick = { label = '락픽', weight = 300 }, weapon_pistol = { label = '권총', weight = 1000 } }
local function mkP(src, cid, cash, bank, items)
  local p = { PlayerData = { source = src, citizenid = cid, license = 'lic' .. cid, charinfo = { lastname = cid, firstname = '' }, money = { cash = cash, bank = bank }, items = items } }
  p.Functions = { RemoveMoney = function(t, a) if p.PlayerData.money[t] < a then return false end p.PlayerData.money[t] = p.PlayerData.money[t] - a return true end,
    AddMoney = function(t, a) p.PlayerData.money[t] = p.PlayerData.money[t] + a end }
  return p
end
local Ps = {
  [1] = mkP(1, 'A', 1000, 5000, { [1] = { name = 'water', amount = 5, slot = 1 }, [2] = { name = 'weapon_pistol', amount = 1, slot = 2, info = { serie = 'SN1' } }, [3] = { name = 'lockpick', amount = 1, slot = 3, info = { bnd_duty = true } } }),
  [2] = mkP(2, 'B', 50, 9000, { [1] = { name = 'lockpick', amount = 2, slot = 1 } }),
}
local pos = { [1] = vector3(0, 0, 0), [2] = vector3(1, 0, 0) }
local db = { CAR1 = { plate = 'CAR1', vehicle = 'blista', citizenid = 'A', state = 1, depotprice = 0 } }
local notes, keys, CB, EV, threads = {}, {}, {}, {}, {}
local QB = { Shared = { Items = ITEMS, Vehicles = { blista = { name = 'Blista', brand = 'Dinka' } } },
  Functions = { GetPlayer = function(s) return Ps[s] end, CreateCallback = function(n, f) CB[n] = f end } }
local Inv = {
  GetItemBySlot = function(_, s, slot) return Ps[s].PlayerData.items[slot] end,
  GetFreeWeight = function(_, s) return 100000 end,
  RemoveItem = function(_, s, name, amount, slot) local it = Ps[s].PlayerData.items[slot] if not it or it.name ~= name or it.amount < amount then return false end
    it.amount = it.amount - amount if it.amount == 0 then Ps[s].PlayerData.items[slot] = nil end return true end,
  AddItem = function(_, s, name, amount, _, info) local items = Ps[s].PlayerData.items local i = 1 while items[i] do i = i + 1 end items[i] = { name = name, amount = amount, slot = i, info = info } return true end,
}
exports = setmetatable({}, { __index = function(_, r) if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  if r == 'qb-inventory' then return Inv end
  if r == 'qb-vehiclekeys' then return { GiveKeys = function(_, s, p) keys[#keys + 1] = 'give' .. s .. p end, RemoveKeys = function(_, s, p) keys[#keys + 1] = 'rm' .. s .. p end } end end })
MySQL = { single = { await = function(_, a) local r = db[a[1]] if r and r.citizenid == a[2] then return r end end },
  query = { await = function(_, a) local o = {} for _, r in pairs(db) do if r.citizenid == a[1] then o[#o + 1] = r end end return o end },
  update = { await = function(_, a) local r = db[a[3]] if r and r.citizenid == a[4] then r.citizenid = a[1] return 1 end return 0 end } }
function RegisterNetEvent(n, f) EV[n] = f end function AddEventHandler() end
function TriggerClientEvent(n, s, m) if n == 'QBCore:Notify' then notes[#notes + 1] = s .. ':' .. tostring(m) end end
function GetPlayerPed(s) return s end function GetEntityCoords(e) return pos[e] end
function GetVehiclePedIsIn() return 0 end function GetResourceState() return 'started' end function GetAllVehicles() return {} end
function CreateThread(f) threads[#threads + 1] = f end function Wait() end
dofile(R .. 'server.lua')
local loop = table.remove(threads, 1)   -- 거리 감시 (무한 루프라 안 돌려요)

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function as(s, ev, ...) _G.source = s EV['bnd_trade:server:' .. ev](...) for _ = 1, #threads do table.remove(threads, 1)() end end

as(1, 'request', 2)
as(2, 'answer', true)
check(true, '요청 → 수락')
as(1, 'set', 'item', 3, 1)
check(notes[#notes]:find('거래할 수 없는'), '출근 장비는 못 넣어요')
as(1, 'set', 'item', 1, 3)       -- 물 3
as(1, 'set', 'item', 2, 1)       -- 권총
as(1, 'set', 'cash', 2000)
check(notes[#notes]:find('현금이 모자라요'), '있는 것보다 많은 현금은 거절')
as(1, 'set', 'bank', 4000)       -- 은행 이체 4000
as(2, 'set', 'item', 1, 2)       -- 락픽 2
as(2, 'set', 'car', 'CAR1')
check(notes[#notes]:find('내 차가 아니에요'), '남의 차는 못 넣어요')
as(1, 'set', 'car', 'CAR1')      -- A 가 차도 줘요
as(1, 'lock', true) as(2, 'lock', true)
as(2, 'set', 'cash', 10)         -- 잠근 뒤 바꾸면 둘 다 풀려요
as(1, 'confirm')
check(Ps[1].PlayerData.items[1].amount == 5, '바꾸면 잠금이 풀려서 확정 안 됨')
as(1, 'lock', true) as(2, 'lock', true)
as(1, 'confirm') as(2, 'confirm')
local A, B = Ps[1].PlayerData, Ps[2].PlayerData
local aGun = false for _, it in pairs(A.items) do if it.name == 'weapon_pistol' then aGun = true end end
check(A.items[1].amount == 2 and not aGun and A.money.bank == 1000 and A.money.cash == 1010, 'A: 물 2 남음 · 권총 나감 · 은행 -4000 · 현금 +10')
local gotPistol, gotWater = nil, nil
for _, it in pairs(B.items) do if it.name == 'weapon_pistol' then gotPistol = it end if it.name == 'water' then gotWater = it end end
check(gotPistol and gotPistol.info.serie == 'SN1' and gotWater.amount == 3 and B.money.bank == 13000 and B.money.cash == 40, 'B: 권총(일련번호 그대로) · 물 3 · 은행 +4000 · 현금 -10')
local gotPick = 0 for _, it in pairs(A.items) do if it.name == 'lockpick' and not (it.info and it.info.bnd_duty) then gotPick = gotPick + it.amount end end
check(gotPick == 2, 'A: 락픽 2 받음')
check(db.CAR1.citizenid == 'B' and keys[1] == 'rm1CAR1' and keys[2] == 'give2CAR1', '차 명의 · 열쇠 B 에게')

-- 확정 사이에 가방이 바뀌면 아무것도 안 바뀌어요
as(1, 'request', 2) as(2, 'answer', true)
as(1, 'set', 'item', 1, 2) as(2, 'set', 'bank', 100)
as(1, 'lock', true) as(2, 'lock', true)
A.items[1].amount = 1             -- 몰래 버림
as(1, 'confirm') as(2, 'confirm')
check(A.items[1].amount == 1 and B.money.bank == 13000 and notes[#notes]:find('가방이 바뀌었어요'), '중간에 바뀌면 거래 안 됨 · 아무것도 안 움직임')

-- 멀면 요청 안 됨
pos[2] = vector3(10, 0, 0)
as(1, 'request', 2)
check(notes[#notes]:find('가까이'), '멀면 요청 안 됨')
print(('trade: %d passed, %d failed'):format(pass, fail))
