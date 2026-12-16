-- 스폰 제한 (bnd_start): 시민 = 시청 · 직업 건물 · 집 · 관리자 전부. [custom] 에서 lua5.4 ../../../tests/spawn_rules_test.lua
function vector3(x, y, z) return { x = x, y = y, z = z } end
function vector4(x, y, z, w) return { x = x, y = y, z = z, w = w } end
dofile('bnd_start/config.lua')
local CB, EV, sent, admin, homes = {}, {}, {}, {}, { C2 = { label = '우리 집', x = 1, y = 2, z = 3, w = 0 } }
local rows = {
  { citizenid = 'C1', cid = 1, charinfo = '{}', job = '{"name":"unemployed"}', gang = '{}', metadata = '{}', position = '{}', last_updated = 0 },
  { citizenid = 'C2', cid = 2, charinfo = '{}', job = '{"name":"police"}', gang = '{}', metadata = '{}', position = '{}', last_updated = 0 },
}
local QB = { Functions = { CreateCallback = function(n, f) CB[n] = f end, HasPermission = function(s) return admin[s] == true end, GetPlayer = function() return nil end, GetIdentifier = function() return "license:x" end },
  Commands = { Add = function() end }, Player = { Login = function() return true end } }
exports = setmetatable({}, { __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  if r == 'bnd_property' then return { HomeSpawn = function(_, cid) return homes[cid] end } end
  return setmetatable({}, { __index = function() return function() end end }) end, __call = function() end })
local function dec(v) if type(v) ~= 'string' then return v end local t = {} for k, val in v:gmatch('"(%w+)":"(%w+)"') do t[k] = val end return t end
json = { decode = dec, encode = function() return '' end }
MySQL = { query = { await = function() return rows end }, scalar = { await = function() return 1 end },
  single = { await = function(_, a) for _, r in ipairs(rows) do if r.citizenid == a[1] then return r end end end } }
function RegisterNetEvent(n, f) EV[n] = f end function AddEventHandler() end
function TriggerClientEvent(n, s, a) sent[#sent + 1] = { n = n, a = a } end
function GetResourceState() return 'started' end function GetResourceKvpString() return nil end function SetResourceKvp() end
function GetPlayerIdentifierByType() return 'license:x' end function GetPlayerIdentifiers() return { 'license:x' } end
function GetPlayerName() return 'p' end local _t = 0 function GetGameTimer() _t = _t + 20000 return _t end function Wait() end function CreateThread() end
dofile('bnd_start/server/main.lua')
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function ids(list) local t = {} for _, r in ipairs(list) do for _, p in ipairs(r.points) do t[p.id] = true end end return t end
local data; CB['bnd_start:server:chars'](1, function(d) data = d end)
local civ, cop, new = ids(data.chars[1].spawns), ids(data.chars[2].spawns), ids(data.spawns)
check(civ.cityhall and not civ.police and not civ.beach and not civ.home, '시민: 시청만')
check(cop.cityhall and cop.police and cop.sandyhosp and not cop.hospital and cop.home, '경찰: 시청 · 경찰서 · 집')
check(new.cityhall and not new.police, '새 캐릭터: 시청만')
_G.source = 1; sent = {}
EV['bnd_start:server:play']('C1', 'police')
check(#sent == 0 or sent[#sent].n ~= 'bnd_start:client:spawn', '시민이 경찰서 고르면 막음')
EV['bnd_start:server:play']('C2', 'home')
check(sent[#sent].n == 'bnd_start:client:spawn' and sent[#sent].a.x == 1, '경찰 집 스폰 → 집 좌표')
admin[1] = true; CB['bnd_start:server:chars'](1, function(d) data = d end)
check(ids(data.chars[1].spawns).beach, '관리자는 전부')
print(('spawn_rules_test: %d pass, %d fail'):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
