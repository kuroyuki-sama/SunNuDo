-- bnd_gym 서버 테스트 (resources/[custom] 에서 실행: lua5.4 ../../../tests/gym_test.lua)
local V = {} V.__index = V
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end
function vector4(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end
dofile('bnd_gym/config.lua')
local EV, CB, CMD, notes, now = {}, {}, {}, {}, 1000
os.time = function() return now end
local pos = { [1] = vector3(-1261.6, -360.9, 38.3), [2] = vector3(0, 0, 0) }  -- 2번 헬스장(Pump & Run) 1번 자리 근처
local function mk(id) local P = { PlayerData = { source = id, citizenid = 'C' .. id, metadata = {} } }
  P.Functions = { SetMetaData = function(k, v) P.PlayerData.metadata[k] = v end } return P end
local Ps = { [1] = mk(1), [2] = mk(2) }
local QB = { Functions = { GetPlayer = function(s) return Ps[s] end, CreateCallback = function(n, f) CB[n] = f end }, Commands = { Add = function(n, _, _, _, f) CMD[n] = f end } }
local GDAY = 100
exports = setmetatable({}, { __index = function(_, r) if r == 'qb-core' then return { GetCoreObject = function() return QB end } end
  if r == 'qb-weathersync' then return { getDay = function() return GDAY end } end end })
function RegisterNetEvent(n, f) EV[n] = f end
function TriggerClientEvent(n, s, a) if n == 'QBCore:Notify' then notes[#notes + 1] = a end end
function GetPlayerPed(s) return s end
function GetEntityCoords(s) return pos[s] end
function GetEntityHeading() return 90.0 end
function GetPlayerName(s) return 'p' .. s end
function GetResourceState() return 'missing' end
function GetCurrentResourceName() return 'bnd_gym' end
dofile('bnd_gym/server/main.lua')

local pass, fail = 0, 0
local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 print('FAIL ' .. l) end end
local function str(P) return (P.PlayerData.metadata.bnd_gym or {}).strength or 0 end
local function sta(P) return (P.PlayerData.metadata.bnd_gym or {}).stamina or 0 end

check(#Config.Gyms == 4, '머슬 비치 + Pump & Run 3구역')
for i = 2, 4 do
  local ok = #Config.Gyms[i].stations == 5
  for _, s in ipairs(Config.Gyms[i].stations) do ok = ok and Config.StationTypes[s.type] ~= nil end
  check(ok, i .. '번 헬스장 운동 자리 5개, 종류 모두 있음')
end

_G.source = 1; EV['bnd_gym:server:train']('strength', 'station', 2, 1, true)
check(str(Ps[1]) == 2, 'Pump & Run 덤벨 자리에서 근력 +2 (미니게임 성공)')
now = now + 5; EV['bnd_gym:server:train']('strength', 'station', 2, 1, true)
check(str(Ps[1]) == 2, '너무 빨리 반복하면 무시')
now = now + 30; EV['bnd_gym:server:train']('stamina', 'station', 2, 1)
check(sta(Ps[1]) == 0, '덤벨 자리에서 체력은 안 오름 (종류가 다름)')
now = now + 30; EV['bnd_gym:server:train']('strength', 'station', 9, 1, true)
check(str(Ps[1]) == 2, '없는 헬스장 번호는 무시')
_G.source = 2; EV['bnd_gym:server:train']('strength', 'station', 2, 1, true)
check(str(Ps[2]) == 0, '멀리 있는 사람은 안 오름')

-- 하루 한도
_G.source = 1
for _ = 1, 10 do now = now + 30; EV['bnd_gym:server:train']('strength', 'station', 2, 1, true) end
check(str(Ps[1]) == Config.DailyCap, '하루 한도까지만')
GDAY = 101; now = now + 30; EV['bnd_gym:server:train']('strength', 'station', 2, 1, true)
check(str(Ps[1]) == Config.DailyCap + 2, 'GTA 자정(게임 날짜가 바뀜) 지나면 한도 초기화')

-- /gympoint (bnd_dev 없을 때: 이번 서버 동안만 바뀜)
pos[1] = vector3(500, 500, 40)
CMD.gympoint(1, { '2', '2' })
local p = Config.Gyms[2].stations[2].pos
check(p.x == 500 and p.y == 500 and p.w == 90.0, '/gympoint 2 2 로 운동 자리 옮김')
CMD.gympoint(1, { '2', 'blip' })
check(Config.Gyms[2].blip.x == 500, '/gympoint 2 blip 로 지도 표시 옮김')
local before = #notes; CMD.gympoint(1, { '1', '1' })
check(#notes > before and Config.Gyms[1].stations[1] == nil, '머슬 비치는 운동 자리 없음 → 목록만 보여 줌')

print(('gym: %d passed, %d failed'):format(pass, fail))
