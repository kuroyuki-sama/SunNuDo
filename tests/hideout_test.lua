-- bnd_hideout 서버 테스트: PVE 작전 브리핑 → bnd_pve 연결
-- (resources/[custom] 에서 실행: lua5.4 ../../../tests/hideout_test.lua)
-- 예전 테스트는 소굴 서버가 새로 바뀌면서(ENDUEX7, 12-12) 맞지 않아 브리핑 부분만 새로 썼어요.
local V = {} V.__index = V
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
dofile('bnd_hideout/config.lua')
local EV, notes = {}, {}
local function mk(id, gang) return { PlayerData = { source = id, citizenid = 'C' .. id, job = { name = 'unemployed' }, gang = gang or { name = 'none' }, metadata = {}, money = {} }, Functions = {} } end
local Ps = { [1] = mk(1), [2] = mk(2) }
local rep = { [1] = -500, [2] = 0 }
local party = { [1] = { 1 } }
local assigned, assignReply = nil, { true }
local pveState, partyState = 'started', 'started'
local QB = { Functions = { GetPlayer = function(s) return Ps[s] end, CreateCallback = function() end, HasPermission = function() return false end, GetPlayers = function() return {} end },
  Commands = { Add = function() end }, Shared = { Items = {} } }
_G.__exports = {}
exports = setmetatable({}, { __call = function(_, n, f) _G.__exports[n] = f end, __index = function(_, r)
  if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  if r == 'bnd_underground' then return { GetRep = function(_, s) return rep[s] end, ClassOf = function(_, v) if v <= -200 then return 3 elseif v >= 200 then return 1 end return 2 end } end
  if r == 'bnd_party' then return { GetPartyMembers = function(_, s) return party[s] or { s } end } end
  if r == 'bnd_pve' then return { AssignHeistContract = function(_, s, id) assigned = { s = s, id = id } return table.unpack(assignReply) end } end
  return setmetatable({}, { __index = function() return function() end end })
end })
function RegisterNetEvent(n, f) if f then EV[n] = f end end
function AddEventHandler() end
function TriggerEvent() end
function TriggerClientEvent(n, s, a) if n == 'QBCore:Notify' then notes[#notes + 1] = { s = s, msg = a } end end
function GetPlayerPed(s) return s end
function GetEntityCoords() return vector3(0, 0, 0) end
function GetResourceState(r) if r == 'bnd_pve' then return pveState elseif r == 'bnd_party' then return partyState end return 'started' end
function GetCurrentResourceName() return 'bnd_hideout' end
function LoadResourceFile() return nil end
function SaveResourceFile() end
function SetTimeout(_, f) f() end
function IsPlayerAceAllowed() return false end
json = json or { decode = function() return {} end, encode = function() return '{}' end }
dofile('bnd_hideout/server.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function last() return notes[#notes] and notes[#notes].msg or '' end
local brief = EV['bnd_hideout:server:StartPveBriefing']
check(brief ~= nil, '브리핑 이벤트가 있음')

-- 설정: 모든 작전에 bnd_pve 거점 번호가 있음
for _, op in ipairs(Config.PveOperations) do check(type(op.siteId) == 'number' and op.event == nil, op.id .. ' → siteId') end
local byId = {} for _, op in ipairs(Config.PveOperations) do byId[op.id] = op end

-- 혼자서 1명 작전 → 배정
local function run(src, opId) assigned = nil local f = brief _G.source = src f({ opId = opId }) end
run(1, 'op_port_smuggle')
check(assigned and assigned.s == 1 and assigned.id == byId.op_port_smuggle.siteId, '1명 작전: bnd_pve 에 거점 배정')
check(last():find('GPS'), '성공 안내')

-- 4명 작전인데 혼자 → 거절, 배정 안 함
run(1, 'op_secret_lab')
check(assigned == nil and last():find('4명'), '인원 부족이면 배정 안 함')
-- 파티 4명이면 배정
party[1] = { 1, 5, 6, 7 }
run(1, 'op_secret_lab')
check(assigned and assigned.id == 1, '파티 4명이면 휴메인 연구소 배정')

-- bnd_pve 가 거절하면 이유를 그대로 보여주고 성공 안내 안 함
assignReply = { false, '해당 거점은 현재 보안 복구 중이에요. (약 3분 남음)' }
run(1, 'op_secret_lab')
check(last():find('보안 복구'), 'bnd_pve 거절 이유 안내')
assignReply = { true }

-- bnd_pve 꺼짐
pveState = 'stopped'
run(1, 'op_port_smuggle')
check(assigned == nil and last():find('꺼짐'), 'bnd_pve 꺼지면 안내')
pveState = 'started'

-- 출입 자격 없는 사람 · 없는 작전
run(2, 'op_port_smuggle')
check(assigned == nil, '2등급(일반)은 브리핑 불가')
run(1, 'nope')
check(assigned == nil and last():find('유효하지'), '없는 작전')

-- 언더그라운드 문 (bnd_portal 5 → CanEnter): 갱단 보스 · 조직원은 평판이 2등급이어도 들어가요
Ps[3] = mk(3, { name = 'ug_test', label = '테스트파', isboss = true, grade = { name = '보스', level = 3 } })
Ps[4] = mk(4, { name = 'ug_test', label = '테스트파', isboss = false, grade = { name = '조직원', level = 0 } })
Ps[5] = mk(5)
rep[3], rep[4], rep[5] = 0, 0, 0
local canEnter = (_G.__exports or {}).CanEnter
check(canEnter and canEnter(3) == true, '갱단 보스 (2등급) 들어감')
check(canEnter and canEnter(4) == true, '갱단 조직원 (2등급) 들어감')
check(canEnter and canEnter(5) == false, '갱단 없는 2등급 시민은 못 들어감')
rep[5] = -500
check(canEnter and canEnter(5) == true, '3등급 시민은 들어감')

print(('hideout: %d/%d 통과'):format(pass, pass + fail))
os.exit(fail == 0 and 0 or 1)
