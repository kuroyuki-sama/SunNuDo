-- 언더그라운드 일 자리 거리 확인 (BND.NearBroker): 브로커 꺼짐 · 강실장(pve) · 장씨(market) · 한실장(gang)
-- (resources/[custom] 에서 실행: lua5.4 ../../../tests/underground_near_test.lua)
local src = io.open('bnd_underground/server/main.lua'):read('a')
local i = src:find('function BND.NearBroker', 1, true) local j = select(2, src:find('\nend', i, true))
local V = {} V.__index = V V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y }, V) end V.__len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2) end
function vector2(x, y) return setmetatable({ x = x, y = y }, V) end
Config = { Broker = { enabled = false, interactDistance = 2.5 } }
Broker = { x = 0, y = 0, z = 0 }
local pos = { x = 0, y = 0, z = 0 }
BND = { PlayerCoords = function() return pos end, Dist2D = function(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end }
function GetResourceState() return 'started' end
local P = { gang = { x = 1110, y = -3160, z = -36.5 }, pve = { x = 1110, y = -3155, z = -36.5 }, market = { x = 1104, y = -3155, z = -36.5 } }
exports = { bnd_hideout = { GetPoint = function(_, k) return P[k] end } }
assert(load(src:sub(i, j)))()
local function check(c, l) print((c and 'ok  ' or 'FAIL ') .. l) assert(c) end
check(not BND.NearBroker(1), '브로커 꺼짐: 예전 브로커 자리(0,0)에서는 안 됨')
pos = { x = 1110, y = -3155.5, z = -36.5 }
check(BND.NearBroker(1, { 'pve' }), '강실장 옆: 습격 됨')
pos = { x = 1110, y = -3140, z = -36.5 }
check(not BND.NearBroker(1, { 'pve' }), '강실장에서 15m: 안 됨')
pos = { x = 1104, y = -3155, z = -36.5 }
check(BND.NearBroker(1, { 'market' }), '장씨 옆: 장물 됨')
pos = { x = 1104, y = -3155, z = 5.0 }
check(not BND.NearBroker(1, { 'market' }), '바로 위 바깥(항구 땅): 안 됨')
Config.Broker.enabled = true pos = { x = 1, y = 0, z = 0 }
check(BND.NearBroker(1), '브로커 다시 켜면 브로커 옆 됨')
print('near broker: ok')
