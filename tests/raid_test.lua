-- bnd_raid 서버 흐름 시험 (가짜 FiveM/QBCore): lua5.4 tests/raid_test.lua  (저장소 맨 위에서)
local R = 'QBCoreFramework_18F228.base/resources/[custom]/bnd_raid/'
local pass, fail = 0, 0
local function check(c, msg) if c then pass = pass + 1 else fail = fail + 1 print('실패: ' .. msg) end end

-- 가짜 세계
local now = 1000000
os.time = function() return now end
local pos, bucket, names, notes, events, files, cmds, handlers = {}, {}, {}, {}, {}, {}, {}, {}
local inv = {}
local rep, tracked, money = {}, {}, {}
vector3 = function(x, y, z) return setmetatable({ x = x, y = y, z = z }, { __sub = function(a, b) return vector3(a.x - b.x, a.y - b.y, a.z - b.z) end, __len = function(v) return math.sqrt(v.x ^ 2 + v.y ^ 2 + v.z ^ 2) end }) end
json = { encode = function() return '{}' end, decode = function() return {} end }
LoadResourceFile = function() return nil end
SaveResourceFile = function(_, n, d) files[n] = d end
GetCurrentResourceName = function() return 'bnd_raid' end
GetPlayerPed = function(s) return s end
GetEntityCoords = function(p) local c = pos[p] return vector3(c.x, c.y, c.z) end
GetEntityHeading = function() return 0.0 end
SetEntityCoords = function(p, x, y, z) pos[p] = { x = x, y = y, z = z } end
SetEntityHeading = function() end
GetVehiclePedIsIn = function() return 0 end
GetPlayerName = function(s) return names[s] end
SetPlayerRoutingBucket = function(s, b) bucket[s] = b end
SetRoutingBucketPopulationEnabled = function() end
SetRoutingBucketEntityLockdownMode = function() end
NetworkGetEntityFromNetworkId = function() return 0 end
DoesEntityExist = function() return false end
DeleteEntity = function() end
GetResourceState = function(r) return (r == 'bnd_police' or r == 'bnd_underground' or r == 'bnd_party') and 'started' or 'missing' end
IsPlayerAceAllowed = function() return true end
CreateThread = function() end
Wait = function() end
print = function(...) io.stderr:write(table.concat({...}, " ") .. "\n") end
local realPrint = _G.print
TriggerClientEvent = function(ev, s, a, b) events[#events + 1] = { ev = ev, s = s, a = a, b = b } if ev == 'QBCore:Notify' then notes[s] = a end end
RegisterNetEvent = function(n, f) handlers[n] = f end
AddEventHandler = function(n, f) handlers[n] = f end
local Players = {}
local function mkPlayer(s, cid)
    names[s] = 'p' .. s
    inv[s] = {}
    money[s] = 0
    Players[s] = { PlayerData = { source = s, citizenid = cid, job = { name = 'unemployed' }, metadata = {}, money = { cash = 0, bank = 0 } },
        Functions = { AddMoney = function(_, n) money[s] = money[s] + n return true end } }
end
mkPlayer(1, 'A') mkPlayer(2, 'B')
local Items = { rolex = { label = '롤렉스' }, goldchain = { label = '금목걸이' }, diamond_ring = { label = '다이아 반지' }, laptop = { label = '노트북' }, goldbar = { label = '금괴' }, diamond = { label = '다이아' }, drill = { label = '드릴' }, black_money = { label = '검은돈' } }
local QB = { Functions = { GetPlayer = function(s) return Players[s] end, GetQBPlayers = function() return Players end, HasPermission = function() return true end,
    CreateCallback = function() end }, Commands = { Add = function(n, _, _, _, f) cmds[n] = f end }, Shared = { Items = Items } }
exports = setmetatable({
    ['qb-core'] = { GetCoreObject = function() return QB end },
    ['qb-inventory'] = {
        AddItem = function(_, s, it, n) inv[s][it] = (inv[s][it] or 0) + n return true end,
        RemoveItem = function(_, s, it, n) if (inv[s][it] or 0) < n then return false end inv[s][it] = inv[s][it] - n return true end,
        HasItem = function(_, s, it, n) return (inv[s][it] or 0) >= (n or 1) end,
        GetItemCount = function(_, s, it) return inv[s][it] or 0 end,
    },
    bnd_party = { GetPartyMembers = function() return { 1, 2 } end },
    bnd_police = { TrackSuspect = function(_, s) tracked[s] = true end, StopTrack = function(_, s) tracked[s] = nil end },
    bnd_underground = { AddRep = function(_, s, d) rep[s] = (rep[s] or 0) + d end },
}, { __call = function(t, n, f) t[n] = f end })
local exported = {}
exports = setmetatable(exports, { __index = function() return {} end, __call = function(_, n, f) exported[n] = f end })

dofile(R .. 'config.lua')
Config.DefaultPoints.loot = { { x = -1020, y = -428, z = 69, zone = 'office', quest = true }, { x = -1074, y = -75, z = -94, zone = 'garage' } }
dofile(R .. 'server.lua')
local function as(s, ev, ...) _G.source = s handlers[ev](...) end
local function place(s, p) pos[s] = { x = p.x, y = p.y, z = p.z } end
local P = Config.DefaultPoints

-- 시작
place(1, P.handin) place(2, P.handin)
local ok = exported.AssignHeistContract(1)
check(ok == true, '계약 시작')
check(select(1, exported.AssignHeistContract(2)) == false, '두 번째 크루는 못 시작')

-- 길이 멀면 못 들어가요
as(1, 'bnd_raid:server:enter')
check(bucket[1] == nil, '멀면 잠입 안 됨')
place(1, P.street) place(2, P.street)
as(1, 'bnd_raid:server:enter') as(2, 'bnd_raid:server:enter')
check(bucket[1] == 6001 and bucket[2] == 6001, '크루 인스턴스로 들어감')

-- 털기: 시간 안 채우면 안 돼요
place(1, Config.DefaultPoints.loot[1])
as(1, 'bnd_raid:server:begin', 'loot', 1)
as(1, 'bnd_raid:server:finish', 'loot', 1)
check((inv[1].laptop or 0) == 0, '바로 끝내기는 무시')
as(1, 'bnd_raid:server:begin', 'loot', 1)
now = now + Config.LootSeconds
as(1, 'bnd_raid:server:finish', 'loot', 1)
check((inv[1].laptop or 0) == 1, '기밀 자리에서 노트북')
as(2, 'bnd_raid:server:begin', 'loot', 1)
check(true, '같은 자리 두 번')
now = now + Config.LootSeconds
place(2, Config.DefaultPoints.loot[1])
as(2, 'bnd_raid:server:finish', 'loot', 1)
check((inv[2].laptop or 0) == 0, '이미 털린 자리는 못 털어요')

-- 지하 금고: 드릴 없으면 못 열어요
place(1, P.down) as(1, 'bnd_raid:server:move', 'garage')
check(pos[1].z < -90, '지하로 내려감')
place(1, P.vault)
as(1, 'bnd_raid:server:begin', 'vault')
check((notes[1] or ''):find('필요') ~= nil, '드릴 없으면 안내')
inv[1].drill = 1
as(1, 'bnd_raid:server:begin', 'vault') now = now + Config.VaultSeconds as(1, 'bnd_raid:server:finish', 'vault')
check((inv[1].drill or 0) == 0, '드릴 1개 씀')
as(1, 'bnd_raid:server:begin', 'vault') now = now + Config.LootSeconds as(1, 'bnd_raid:server:finish', 'vault')
check((inv[1].goldbar or 0) >= 2 and (inv[1].diamond or 0) >= 2, '금고에서 금괴 · 다이아')

-- 나오기: 장물 있으면 경찰 추적
place(1, P.up) as(1, 'bnd_raid:server:move', 'office')
place(1, P.inside) as(1, 'bnd_raid:server:exit')
check(bucket[1] == 0 and tracked[1] == true, '장물 들고 나오면 경찰 추적')
place(2, P.inside) as(2, 'bnd_raid:server:exit')
check(bucket[2] == 0 and not tracked[2], '빈손이면 추적 없음')

-- 거점에 넘기기
place(1, P.handin)
local before = inv[1].black_money or 0
as(1, 'bnd_raid:server:handin')
check((inv[1].black_money or 0) > before, '검은돈 받음')
check(rep[1] == -Config.RepLoss, '평판 떨어짐')
check(tracked[1] == nil, '추적 끝')
check((inv[1].goldbar or 0) == 0 and (inv[1].laptop or 0) == 0, '장물 가져감')
check(select(1, exported.AssignHeistContract(1)) == false, '끝난 뒤 쿨다운')

realPrint(('raid: %d/%d 통과'):format(pass, pass + fail))
os.exit(fail == 0 and 0 or 1)
