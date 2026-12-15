-- 기자 근무 장비 (방송 카메라 · 마이크 · 붐 마이크) 시험 (resources/[custom] 에서 실행: lua5.4 ../../../tests/press_items_test.lua)
local V = {} V.__index = V V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
dofile('bnd_press/config.lua')
local inv, H, timers = {}, {}, {}
local P = { PlayerData = { source = 1, citizenid = 'C1', job = { name = 'reporter', onduty = true }, metadata = {} } }
P.Functions = { SetMetaData = function(k, v) P.PlayerData.metadata[k] = v end }
local QB = { Shared = { Items = { newscam = { label = '방송 카메라' }, newsmic = { label = '방송 마이크' }, newsbmic = { label = '붐 마이크' } } },
  Functions = { GetPlayer = function() return P end, CreateCallback = function() end }, Commands = { Add = function() end } }
exports = setmetatable({}, { __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  if r == 'qb-inventory' then return {
    GetItemCount = function(_, _, n) return inv[n] or 0 end,
    AddItem = function(_, _, n, c) inv[n] = (inv[n] or 0) + c return true end,
    RemoveItem = function(_, _, n, c) inv[n] = (inv[n] or 0) - c return true end } end
end })
function RegisterNetEvent() end function CreateThread() end function TriggerClientEvent() end
function AddEventHandler(n, f) H[n] = H[n] or {} table.insert(H[n], f) end
function SetTimeout(_, f) timers[#timers + 1] = f end
function GetResourceState() return 'started' end
function GetResourceKvpString() end function SetResourceKvp() end
dofile('bnd_press/server/main.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function fire(n, a) timers = {} for _, f in ipairs(H[n] or {}) do pcall(f, a) end for _, f in ipairs(timers) do f() end end

inv.newsmic = 1
fire('QBCore:Server:SetDuty', 1)
check(inv.newscam == 1 and inv.newsmic == 1 and inv.newsbmic == 1 and P.PlayerData.metadata.bnd_press_kit, '출근: 없는 것만 받음')
fire('QBCore:Server:SetDuty', 1)
check(inv.newscam == 1, '두 번 받지 않음')
P.PlayerData.job.onduty = false
fire('QBCore:Server:SetDuty', 1)
check(inv.newscam == 0 and inv.newsmic == 0 and inv.newsbmic == 0 and not P.PlayerData.metadata.bnd_press_kit, '퇴근: 반납')
inv.newscam = 1
fire('QBCore:Server:OnJobUpdate', 1)
check(inv.newscam == 1, '받은 적 없으면 안 가져감 (다른 데서 얻은 카메라)')
P.PlayerData.job = { name = 'reporter', onduty = true }
fire('QBCore:Server:PlayerLoaded', P)
check(inv.newsmic == 1 and inv.newsbmic == 1, '접속하면 (근무 중 기자) 받음')
P.PlayerData.job = { name = 'police', onduty = true }
fire('QBCore:Server:OnJobUpdate', 1)
check(inv.newscam == 0 and inv.newsmic == 0, '기자가 아니게 되면 반납')
print(('press items: %d passed, %d failed'):format(pass, fail))
