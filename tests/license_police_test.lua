-- 경찰 면허 취소 · 되돌리기 (bnd_license PoliceSetLicense). [custom] 에서 lua5.4 ../../../tests/license_police_test.lua
function vector3(x, y, z) return { x = x, y = y, z = z } end
function vector4(x, y, z, w) return { x = x, y = y, z = z, w = w } end
dofile('bnd_license/config.lua')
local EXP = {}
local function mk(id, md) local P = { PlayerData = { source = id, citizenid = 'C' .. id, charinfo = { firstname = '수', lastname = '김' }, metadata = md } }
  P.Functions = { SetMetaData = function(k, v) P.PlayerData.metadata[k] = v end } return P end
local Ps = { [1] = mk(1, { licences = { driver = true }, bnd_lic = 'passed' }), [2] = mk(2, { licences = { driver = false }, bnd_lic = 'none' }) }
local QB = { Functions = { GetPlayer = function(s) return Ps[s] end, GetQBPlayers = function() return {} end, CreateCallback = function() end }, Commands = { Add = function() end }, Shared = { Items = {} } }
exports = setmetatable({}, { __index = function(_, r) if r == 'qb-core' then return { GetCoreObject = function() return QB end } end return setmetatable({}, { __index = function() return function() return 0 end end }) end,
  __call = function(_, n, f) EXP[n] = f end })
function RegisterNetEvent() end function AddEventHandler() end function TriggerClientEvent() end function CreateThread() end
function GetResourceState() return 'missing' end function GetCurrentResourceName() return 'bnd_license' end
function LoadResourceFile() return nil end function SaveResourceFile() end function GetResourceKvpString() return nil end function SetResourceKvp() end
json = { decode = function() return nil end, encode = function() return '{}' end }
dofile('bnd_license/server/main.lua')
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local f = EXP.PoliceSetLicense
check(f ~= nil, 'export 있음')
check(select(1, f(2, true)) == false, '시험 안 본 사람은 되돌리기 안 됨')
check(select(1, f(1, false)) == true and Ps[1].PlayerData.metadata.licences.driver == false and Ps[1].PlayerData.metadata.bnd_lic == 'revoked', '취소')
check(select(1, f(1, false)) == false, '이미 없으면 취소 안 됨')
check(select(1, f(1, true)) == true and Ps[1].PlayerData.metadata.licences.driver == true, '취소한 면허 되돌리기')
check(select(1, f(1, true)) == false, '이미 있으면 되돌리기 안 됨')
check(select(1, f(9, false)) == false, '없는 사람')
print(('license_police_test: %d pass, %d fail'):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
