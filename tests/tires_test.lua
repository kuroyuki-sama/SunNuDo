-- 아무 차나 타이어 빼기 · 끼우기 (bnd_salvage/tires_server.lua). resources/[custom] 에서 실행
local V = {} V.__index = V V.__sub = function(a, b) return vector3(a.x - b.x, a.y - b.y, a.z - b.z) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end function vector4(x, y, z, w) local v = vector3(x, y, z) v.w = w return v end
local pass, fail = 0, 0 local function check(c, l) if c then pass = pass + 1 else fail = fail + 1 io.write('FAIL ' .. l .. '\n') end end
dofile('bnd_salvage/config.lua')
local EV, USE, inv, st, clock, room, burst, seat, vel, games = {}, {}, { {}, {} }, {}, 0, true, {}, 0, 0, 0
function RegisterNetEvent(n, f) EV[n] = f end function AddEventHandler() end function print() end function GetGameTimer() return clock end function GetCurrentResourceName() return 'x' end
function TriggerClientEvent(n) if n == 'bnd_salvage:client:wheel' then games = games + 1 end end
local pos = { p1 = vector3(0, 0, 0), p2 = vector3(0, 0, 0), [50] = vector3(2, 0, 0) }
function GetPlayerPed(s) return 'p' .. s end function GetPlayerName() return 'a' end function GetEntityCoords(e) return pos[e] end function GetEntityHeading() return 0 end function GetEntityVelocity() return vector3(vel, 0, 0) end
function NetworkGetEntityFromNetworkId(n) return n == 50 and 50 or 0 end function NetworkGetNetworkIdFromEntity(v) return v end function DoesEntityExist() return true end function GetEntityType() return 2 end
function GetPedInVehicleSeat() return seat end function FreezeEntityPosition(_, f) st.frozen = f end function GetVehicleNumberPlateText() return 'A' end function IsVehicleTyreBurst(_, i) return burst[i] == true end
function Entity() return { state = setmetatable({ set = function(_, k, v) st[k] = v end }, { __index = st }) } end
local Ps = {} for s = 1, 2 do Ps[s] = { PlayerData = { metadata = {}, money = {} }, Functions = {} } end
local QB = { Shared = { Items = {} }, Functions = { GetPlayer = function(s) return Ps[s] end, CreateUseableItem = function(n, f) USE[n] = f end }, Commands = { Add = function() end } }
local INV = { GetItemCount = function(_, s, i) return inv[s][i] or 0 end, CanAddItem = function() return room end, AddItem = function(_, s, i) inv[s][i] = (inv[s][i] or 0) + 1 return true end,
    RemoveItem = function(_, s, i) if (inv[s][i] or 0) < 1 then return false end inv[s][i] = inv[s][i] - 1 return true end }
exports = setmetatable({}, { __index = function(_, r) if r == 'qb-core' then return { GetCoreObject = function() return QB end } end return INV end })
QB.Functions.CreateCallback = function() end function CreateThread() end dofile('bnd_salvage/catalog.lua') dofile('bnd_salvage/parts_server.lua') dofile('bnd_salvage/tires_server.lua')
local function ev(n, s, ...) _G.source = s EV['bnd_salvage:server:' .. n](...) end
local function wheel(s, i, full, ms) ev('wheel', s, 50, i) clock = clock + (ms or 30000) ev('wheelDone', s, full ~= false) end
local function off(i) return (st.tiresOff or {})[tostring(i)] end
check(USE.jack_stand, '안전말목 사용 아이템')
ev('lift', 1, 50) check(not st.tireLift, '말목 없으면 안 됨') inv[1].jack_stand = 1
seat = 9 ev('lift', 1, 50) check(not st.tireLift, '사람이 타 있으면 안 됨') seat = 0 vel = 3 ev('lift', 1, 50) check(not st.tireLift, '움직이면 안 됨') vel = 0
st.salvageOwner = 'x' ev('lift', 1, 50) check(not st.tireLift, '폐차 수리 차는 따로') st.salvageOwner = nil
wheel(1, 0) check(not off(0), '띄우기 전엔 못 뺌')
ev('lift', 1, 50) check(st.tireLift and st.frozen and inv[1].jack_stand == 0, '설치 → 말목은 차 밑에')
wheel(1, 0, false) check(not off(0), '그만두면 그대로') wheel(1, 0, true, 500) check(not off(0), '너무 빠르면 무효') wheel(1, 9) check(not off(9), '없는 바퀴')
wheel(1, 0) check(off(0) == 'off' and inv[1].used_tire == 1, '빼면 중고 타이어') ev('wheelDone', 1, true) check(inv[1].used_tire == 1, '두 번 안 줌')
wheel(1, 1) check(off(1) == 'off' and inv[1].used_tire == 2, '두 번째') wheel(1, 4) check(not off(4), '두 개까지만')
burst[5] = true wheel(1, 5) check(off(5) == 'off' and inv[1].used_tire == 2, '터진 타이어는 버림 (아이템 없음)')
wheel(1, 0, false) check(off(0) == 'loose' and inv[1].used_tire == 1, '끼워 놓기') ev('lower', 1, 50) check(st.tireLift, '덜 조인 바퀴가 있으면 못 내림')
wheel(1, 0) check(not off(0) and inv[1].used_tire == 1, '조이면 완료 · 타이어 또 안 씀')
inv[2].new_tire = 1 wheel(2, 1) check(not off(1) and inv[2].new_tire == 0, '새 타이어로도 끼움 · 다른 사람도')
wheel(2, 5) check(off(5) == 'off', '타이어 없으면 못 끼움')
ev('wheel', 1, 50, 4) local g = games ev('wheel', 2, 50, 4) check(games == g, '한 바퀴는 한 사람만') ev('wheelDone', 1, false)
pos.p1 = vector3(50, 0, 0) ev('lower', 1, 50) check(st.tireLift, '멀면 안 됨') pos.p1 = vector3(0, 0, 0)
room = false ev('lower', 1, 50) check(st.tireLift, '가방 꽉 차면 못 치움') room = true ev('lower', 2, 50) check(not st.tireLift and st.frozen == false and inv[2].jack_stand == 1, '치우면 말목 돌려받음')
check(off(5) == 'off', '바퀴가 빠진 채로 내릴 수 있음')
io.write(('tires: %d passed, %d failed\n'):format(pass, fail))
