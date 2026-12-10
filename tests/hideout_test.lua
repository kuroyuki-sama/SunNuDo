-- bnd_hideout 서버 테스트 (resources/[custom] 에서 실행: lua5.4 ../../../tests/hideout_test.lua)
local V = {} V.__index = V
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
dofile('bnd_hideout/config.lua')
local EV, CB, CMD, notes, sent, now = {}, {}, {}, {}, {}, 1000
os.time = function() return now end
local P0 = Config.DefaultPoints
local pos = {}
local rep = { [1] = -500, [2] = 0, [3] = 0 }
local dirty = { [1] = 1000000, [2] = 0, [3] = 0 }
local inv = {}
local function mk(id, gang) local P = { PlayerData = { source = id, citizenid = 'C' .. id, job = { name = 'unemployed' }, gang = gang or { name = 'none' }, money = { cash = 500000 }, charinfo = {} } }
  P.Functions = {
    AddMoney = function(_, a) P.PlayerData.money.cash = P.PlayerData.money.cash + a return true end,
    RemoveMoney = function(_, a) if P.PlayerData.money.cash < a then return false end P.PlayerData.money.cash = P.PlayerData.money.cash - a return true end,
  } return P end
local Ps = { [1] = mk(1), [2] = mk(2), [3] = mk(3, { name = 'heuksu', label = '흑수협', grade = { name = '조직원' } }) }
local applied, assigned = nil, nil
local QB = { Functions = { GetPlayer = function(s) return Ps[s] end, CreateCallback = function(n, f) CB[n] = f end, HasPermission = function() return false end },
  Commands = { Add = function(n, _, _, _, f) CMD[n] = f end }, Shared = { Items = { electronickit = { name = 'electronickit' }, radio = { name = 'radio' }, advancedlockpick = {}, heavyarmor = {} } } }
exports = setmetatable({}, { __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  if r == 'qb-inventory' then return { AddItem = function(_, s, item) inv[#inv + 1] = { s = s, item = item } return true end } end
  if r == 'bnd_underground' then return { GetRep = function(_, s) return rep[s] end, ClassOf = function(_, r2) if r2 <= -200 then return 3 elseif r2 >= 200 then return 1 end return 2 end,
    ApplyGang = function(_, s, label) applied = { s = s, label = label } end, GetGangRules = function() return { maxRep = -1000 } end } end
  if r == 'bnd_dirtymoney' then return { GetDirtyMoney = function(_, s) return dirty[s] end, RemoveDirtyMoney = function(_, s, a) if dirty[s] < a then return false end dirty[s] = dirty[s] - a return true end, AddDirtyMoney = function(_, s, a) dirty[s] = dirty[s] + a return true end } end
  if r == 'bnd_pve' then return { GetSitesStatus = function() return { { id = 1, name = 'A' } } end, AssignHeistContract = function(_, s, id) assigned = { s = s, id = id } return true end } end
end })
function RegisterNetEvent(n, f) EV[n] = f end
function AddEventHandler() end
function TriggerClientEvent(n, s, a) if n == 'QBCore:Notify' then notes[#notes + 1] = { s = s, msg = a } else sent[#sent + 1] = { n = n, s = s } end end
function GetPlayerPed(s) return s end
function GetEntityCoords(s) return pos[s] end
function GetEntityHeading() return 0.0 end
function GetPlayerName(s) return 'p' .. s end
function GetResourceState() return 'started' end
function GetCurrentResourceName() return 'bnd_hideout' end
function SetTimeout(_, f) f() end
dofile('bnd_hideout/server.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function at(s, key) local p = P0[key] pos[s] = vector3(p.x, p.y, p.z) end

-- 게이트
at(1, 'center'); at(2, 'center'); at(3, 'center')
local ok, why
CB['bnd_hideout:server:CheckAccess'](1, function(a, b) ok, why = a, b end)
check(ok, '3등급(악명)은 게이트 통과')
local opened = false for _, m in ipairs(sent) do if m.n == 'bnd_hideout:client:gateOpen' and m.s == -1 then opened = true end end
check(opened, '게이트가 모두에게 열림')
CB['bnd_hideout:server:CheckAccess'](2, function(a, b) ok, why = a, b end)
check(not ok and why:find('2등급'), '2등급은 출입 거부 · 지금 등급 안내')
CB['bnd_hideout:server:CheckAccess'](3, function(a) ok = a end)
check(ok, '갱단 소속은 등급과 상관없이 통과')
pos[1] = vector3(0, 0, 0)
CB['bnd_hideout:server:CheckAccess'](1, function(a) ok = a end)
check(not ok, '멀리서는 게이트 인증 안 됨')

-- 세탁
at(1, 'launder'); _G.source = 1
EV['bnd_hideout:server:LaunderMoney']({ amount = 100000 })
check(dirty[1] == 900000 and Ps[1].PlayerData.money.cash == 500000 + 85000, '검은돈 100,000 → 현금 85,000 (수수료 15%)')
EV['bnd_hideout:server:LaunderMoney']({ amount = 100000 })
check(dirty[1] == 900000, '세탁 대기시간 중에는 안 됨')
now = now + 31; at(2, 'launder'); _G.source = 2
EV['bnd_hideout:server:LaunderMoney']({ amount = 100000 })
check(dirty[2] == 0 and Ps[2].PlayerData.money.cash == 500000, '출입 못 하는 사람은 세탁 안 됨')
now = now + 31; at(1, 'market'); _G.source = 1
EV['bnd_hideout:server:LaunderMoney']({ amount = 100000 })
check(dirty[1] == 900000, '세탁책에게서 멀면 세탁 안 됨')

-- 암시장
EV['bnd_hideout:server:BuyBlackMarketItem']({ itemId = 1 })
check(dirty[1] == 450000 and inv[1] and inv[1].item == 'electronickit', '검은돈으로 해킹 킷 구매')
EV['bnd_hideout:server:BuyBlackMarketItem']({ itemId = 4 })
check(Ps[1].PlayerData.money.cash == 585000 - 120000 and inv[2].item == 'radio', '현금으로 무전기 구매')
EV['bnd_hideout:server:BuyBlackMarketItem']({ itemId = 99 })
check(#inv == 2, '없는 물건은 안 팔림')

-- 갱단 · PVE
at(1, 'gang'); EV['bnd_hideout:server:CreateGang']({ gangLabel = '선누도파' })
check(applied and applied.s == 1 and applied.label == '선누도파', '갱단 창설은 bnd_underground 로 신청')
at(1, 'pve'); EV['bnd_hideout:server:StartPveBriefing']({ siteId = 1 })
check(assigned and assigned.s == 1 and assigned.id == 1, 'PVE 작전은 bnd_pve 로 배정')

local data; at(1, 'market'); CB['bnd_hideout:server:GetHideoutData'](1, function(d) data = d end)
check(data.authorized and data.dirtyMoney == 450000 and #data.marketItems == 4 and #data.sites == 1, '화면 정보: 검은돈 · 물건 · 작전')

print(('hideout: %d passed, %d failed'):format(pass, fail))
