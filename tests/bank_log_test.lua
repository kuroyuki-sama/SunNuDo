-- bnd_phone 계좌 거래내역 · 큰 결제 카드 테스트 (resources/[custom] 에서 실행: lua5.4 ../../../tests/bank_log_test.lua)
local V = {} V.__index = V
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
json = { encode = function() return '{}' end, decode = function() return {} end }
dofile('bnd_phone/config.lua')

local EV, NET, pushes, logs = {}, {}, {}, {}
function CreateThread() end            -- 반복 스레드는 안 돌려요
function SetTimeout() end
function Wait() end
MySQL = {
  insert = function(q, a) if q:find('bnd_phone_bank_log') then logs[#logs + 1] = { cid = a[1], amount = a[2], label = a[3] } end end,
  query = setmetatable({ await = function() return {} end }, { __call = function() return {} end }),
  scalar = { await = function() return 0 end }, update = { await = function() return 1 end }, single = { await = function() return nil end },
}
MySQL.insert = setmetatable({ await = function(q, a) return MySQL.insert_(q, a) end }, { __call = function(_, q, a) return MySQL.insert_(q, a) end })
MySQL.insert_ = function(q, a) if q:find('bnd_phone_bank_log') then logs[#logs + 1] = { cid = a[1], amount = a[2], label = a[3] } end return 1 end
local P1 = { PlayerData = { source = 1, citizenid = 'CID1', money = { bank = 1000000, cash = 0 }, metadata = {}, charinfo = {}, job = { name = 'unemployed' } } }
P1.Functions = {}
local QB = { Functions = { GetPlayer = function(s) return s == 1 and P1 or nil end, CreateCallback = function() end, CreateUseableItem = function() end, GetQBPlayers = function() return {} end },
  Commands = { Add = function() end }, Shared = { Items = {}, Jobs = {} } }
exports = setmetatable({}, { __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  return setmetatable({}, { __index = function() return function() end end })
end, __call = function() end })
function RegisterNetEvent(n, f) NET[n] = f end
function AddEventHandler(n, f) EV[n] = f end
function TriggerClientEvent(n, s, kind, d) if n == 'bnd_phone:client:push' then pushes[#pushes + 1] = { s = s, kind = kind, d = d } end end
function TriggerEvent() end
function GetResourceState() return 'started' end
function GetCurrentResourceName() return 'bnd_phone' end
function GetConvar(_, d) return d end
function GetPlayers() return {} end
function GetPlayerPed() return 0 end
function GetEntityCoords() return vector3(0, 0, 0) end
dofile('bnd_phone/server/main.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local change = EV['QBCore:Server:OnMoneyChange']
check(change ~= nil, '돈 바뀜 이벤트를 받아요')

-- 1. 작은 EMS 치료비: 기록 O, 카드 X
change(1, 'bank', 30000, 'remove', 'bnd_ems-treat')
check(#logs == 1 and logs[1].amount == -30000 and logs[1].label == 'EMS 치료비', 'EMS 치료비 30,000원 거래내역')
check(#pushes == 0, '10만원 미만은 큰 카드 없음')

-- 2. 큰 택시비: 기록 + 카드
P1.PlayerData.money.bank = 820000
change(1, 'bank', 150000, 'remove', 'bnd_taxi-fare')
check(logs[2].label == '택시 요금' and logs[2].amount == -150000, '택시 요금 기록')
check(#pushes == 1 and pushes[1].kind == 'bankBig' and pushes[1].d.amount == -150000 and pushes[1].d.balance == 820000, '10만원 이상은 큰 카드 (잔액 포함)')

-- 3. 월급 입금 (딱 10만원)
change(1, 'bank', 100000, 'add', 'paycheck')
check(logs[3].label == '월급' and logs[3].amount == 100000 and pushes[2].d.amount == 100000, '월급 100,000원: 기록 + 카드')

-- 4. 이름 모르는 이유는 입금 / 출금
change(1, 'bank', 5000, 'add', 'something-new')
change(1, 'bank', 5000, 'remove', 'unknown')
check(logs[4].label == '입금' and logs[5].label == '출금', '모르는 이유는 입금 · 출금')

-- 5. 휴대폰 송금: 거래내역은 송금 쪽에서 따로 남겨요 (두 번 안 남게), 큰 금액이면 카드
local before = #logs
change(1, 'bank', 500000, 'remove', 'phone-transfer')
check(#logs == before, '휴대폰 송금은 여기서 또 기록 안 함')
check(pushes[#pushes].d.label == '송금', '큰 송금은 카드')
local np = #pushes
change(1, 'bank', 500000, 'add', 'phone-transfer-refund')
check(#logs == before and #pushes == np, '송금 실패 환불은 기록 · 카드 없음')

-- 6. 현금 · 잔액 설정은 무시
change(1, 'cash', 500000, 'remove', 'bnd_taxi-fare')
change(1, 'bank', 999999, 'set', 'admin')
check(#logs == before and #pushes == np, '현금 · set 은 무시')

-- 7. 낚싯대 이유 이름
change(1, 'bank', 50000, 'remove', 'bnd-work-rod')
check(logs[#logs].label == '낚싯대', '낚싯대 구매 이름')

print(('bank_log: %d passed, %d failed'):format(pass, fail))
