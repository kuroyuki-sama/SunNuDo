-- 언더그라운드 출입: 습격 뒤 추격전 중에는 못 들어가요 · 업무차 구분. 실행: 저장소 맨 위에서 lua5.4 tests/pursuit_test.lua
local R = 'QBCoreFramework_18F228.base/resources/'
local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local nop = function() end
local stub = setmetatable({}, { __index = function() return nop end })
function vector3() return {} end vector4 = vector3 json = { decode = function() return {} end, encode = function() return '' end }
for _, n in ipairs({ 'RegisterNetEvent', 'AddEventHandler', 'CreateThread', 'TriggerClientEvent', 'SaveResourceFile', 'LoadResourceFile' }) do _G[n] = nop end
function GetCurrentResourceName() return 'bnd_hideout' end function IsPlayerAceAllowed() return false end
local admin, gang, chase, on = false, 'ballas', {}, 'started'
local QB = { Shared = { Items = {} }, Commands = { Add = nop }, Functions = setmetatable({ HasPermission = function() return admin end,
  GetPlayer = function() return { PlayerData = { gang = { name = gang }, metadata = {}, job = {}, money = {}, citizenid = 'A' } } end }, { __index = function() return nop end }) }
local X = {}
exports = setmetatable({}, { __call = function(_, n, f) X[n] = f end, __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  return setmetatable({}, { __index = function(_, k) return function(_, src) return chase[r .. ':' .. k] == src end end }) end })
function GetResourceState() return on end
dofile(R .. '[custom]/bnd_hideout/config.lua') dofile(R .. '[custom]/bnd_hideout/server.lua')
check(X.CanEnter(1) == true, '평소에는 조직원 들어감')
for _, c in ipairs(Config.PursuitChecks) do
  chase = { [c[1] .. ':' .. c[2]] = 1 }
  local ok, why = X.CanEnter(1)
  check(ok == false and type(why) == 'string', c[2] .. ' 추격 중 막음') check(X.CanEnter(2) == true, c[2] .. ' 다른 사람은 들어감')
end
check(#Config.PursuitChecks == 5, '습격 5종류')
admin = true check(X.CanEnter(1) == false, '관리자도 막음') on = 'stopped' check(X.CanEnter(1) == true, '모드가 꺼져 있으면 안 막음')
-- 확인하는 export 가 그 모드에 정말 있는지
local files = { bnd_raid = { 'server.lua', 'heist_server.lua' }, bnd_smuggle = { 'server.lua' }, bnd_pve = { 'server.lua' }, bnd_underground = { 'server/heist.lua' } }
for _, c in ipairs(Config.PursuitChecks) do
  local found = false
  for _, f in ipairs(files[c[1]]) do local h = io.open(R .. '[custom]/' .. c[1] .. '/' .. f) if h:read('a'):find("exports('" .. c[2] .. "'", 1, true) then found = true end h:close() end
  check(found, c[1] .. ' 에 ' .. c[2])
end
-- 업무차 번호판
local h = io.open(R .. '[qb]/qb-vehiclekeys/config.lua') local s = h:read('a') h:close()
local pats = load('return ' .. s:match('Config.WorkVehiclePlates = (%b{})'))()
local function work(p) for _, q in ipairs(pats) do if p:match(q) then return true end end return false end
for _, p in ipairs({ 'WORK0123', 'SND1234', 'TRL123', 'DELV0001', 'POL12345', 'POL1234', 'EMS00001', 'TRF00010', 'NEWS1234' }) do check(work(p), '업무차 ' .. p) end
for _, p in ipairs({ '12ABC345', 'WORKER', 'RENT0001', 'POLO123' }) do check(not work(p), '업무차 아님 ' .. p) end
print(('pursuit: %d passed, %d failed'):format(pass, fail)) if fail > 0 then os.exit(1) end
