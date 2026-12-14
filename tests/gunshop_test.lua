local V = {} V.__index = V V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
dofile('QBCoreFramework_18F228.base/resources/[custom]/bnd_gunshop/config.lua')
local CB, EV, sent, inv = {}, {}, {}, {}
local pos = vector3(23.0, -1105.0, 29.8)
local P = { PlayerData = { citizenid = 'C1', money = { bank = 5000000, cash = 100000 }, metadata = { licences = {} } } }
P.Functions = { RemoveMoney = function(t, a) if P.PlayerData.money[t] < a then return false end P.PlayerData.money[t] = P.PlayerData.money[t] - a return true end, AddMoney = function(t, a) P.PlayerData.money[t] = P.PlayerData.money[t] + a end }
local items = {} for _, it in ipairs(Config.Items) do items[it.item] = { name = it.item } end
local QB = { Shared = { Items = items }, Functions = { GetPlayer = function() return P end, CreateCallback = function(n, f) CB[n] = f end }, Commands = { Add = function() end } }
local full = false
exports = setmetatable({}, { __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  if r == 'qb-inventory' then return { CanAddItem = function() if full then return false, 'weight' end return true end, AddItem = function(_, _, n, c) inv[n] = (inv[n] or 0) + c return true end } end end })
function RegisterNetEvent(n, f) EV[n] = f end function AddEventHandler() end
function TriggerClientEvent(n, s, a) sent[#sent + 1] = { n = n, a = a } end
function GetPlayerPed() return 1 end function GetEntityCoords() return pos end function GetPlayerName() return 'p' end function GetResourceState() return 'missing' end
dofile('QBCoreFramework_18F228.base/resources/[custom]/bnd_gunshop/server.lua')
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local cat; CB['bnd_gunshop:server:catalog'](1, function(r) cat = r end)
local guns = 0 for _, i in ipairs(cat.items) do if i.kind ~= 'ammo' then guns = guns + 1 end end
check(guns == 6 and #cat.items == 10, '총 6종 + 탄약 4종')
_G.source = 1
EV['bnd_gunshop:server:buy']('south', 'weapon_pistol')
check(inv.weapon_pistol == 1 and P.PlayerData.money.bank == 3500000, '권총 은행 결제 1,500,000')
EV['bnd_gunshop:server:buy']('south', 'pistol_ammo', 99)
check(inv.pistol_ammo == 10 and P.PlayerData.money.bank == 3300000, '탄약 최대 10상자')
EV['bnd_gunshop:server:buy']('south', 'weapon_carbinerifle')
check(not inv.weapon_carbinerifle, '돈 모자라면 못 삼')
EV['bnd_gunshop:server:buy']('south', 'weapon_rpg')
check(not inv.weapon_rpg, '안 파는 물건 거부')
pos = vector3(500, 500, 30)
EV['bnd_gunshop:server:buy']('south', 'weapon_combatpistol')
check(not inv.weapon_combatpistol, '점원에게서 멀면 못 삼')
pos = vector3(1692.0, 3761.0, 34.7)
full = true; local before = P.PlayerData.money.bank
EV['bnd_gunshop:server:buy']('north', 'weapon_combatpistol')
check(not inv.weapon_combatpistol and P.PlayerData.money.bank == before, '가방 가득이면 돈 안 빠짐')
full = false; Config.RequireLicense = true
EV['bnd_gunshop:server:buy']('north', 'weapon_combatpistol')
check(not inv.weapon_combatpistol, '면허 켜면 면허 없이 못 삼')
EV['bnd_gunshop:server:buy']('north', 'shotgun_ammo', 2)
check(inv.shotgun_ammo == 2, '탄약은 면허 없이 삼')
P.PlayerData.metadata.licences.weapon = true
EV['bnd_gunshop:server:buy']('north', 'weapon_combatpistol')
check(inv.weapon_combatpistol == 1, '면허 있으면 북부에서 삼')
print(('gunshop: %d passed, %d failed'):format(pass, fail))
