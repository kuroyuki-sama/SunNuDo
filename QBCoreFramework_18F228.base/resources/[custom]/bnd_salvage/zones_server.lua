-- 수리 구역 · 도색 구역 (관리자가 게임 안에서 정해요 · zones.json)
--   수리 구역이 하나도 없으면 튜닝샵 자리(bnd_tuning)를 쓰고, 도색 구역이 없으면 녹 제거 · 도색도 수리하던 자리에서 해요
local QBCore = exports['qb-core']:GetCoreObject()
local RES = GetCurrentResourceName()
local NAME = { repair = '수리 구역', paint = '도색 구역' }
local Zones = { repair = {}, paint = {} }   -- { id, x, y, z(바닥), h, w(가로), l(세로) }
do
    local raw = LoadResourceFile(RES, 'zones.json')
    local ok, t = pcall(function() return raw and json.decode(raw) end)
    if ok and type(t) == 'table' then Zones.repair, Zones.paint = t.repair or {}, t.paint or {} end
end

local function notify(src, msg, kind) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', 8000) end
local function save() SaveResourceFile(RES, 'zones.json', json.encode(Zones, { indent = true }), -1) end
local function preview(src, how) TriggerClientEvent('bnd_salvage:client:zones', src, Zones, how) end

-- 지금 쓰는 구역 목록 { key, name, x, y, z, h, w, l }
function BndZones(kind)
    local out = {}
    for i, z in ipairs(Zones[kind] or {}) do
        out[i] = { key = kind .. z.id, name = #Zones[kind] > 1 and ('%s %d'):format(NAME[kind], i) or NAME[kind], x = z.x, y = z.y, z = z.z, h = z.h, w = z.w, l = z.l }
    end
    if #out == 0 and kind == 'repair' then
        local ok, l = pcall(function() return exports.bnd_tuning:Shops() end)
        for i, s in ipairs(ok and type(l) == 'table' and l or {}) do
            out[i] = { key = 'tuning' .. i, name = s.name, x = s.pos.x, y = s.pos.y, z = s.pos.z - 1.0, h = s.pos.w or 0.0, w = Config.ZoneSize[1] + 2.0, l = Config.ZoneSize[2] + 2.0 }
        end
    end
    return out
end
function BndInZone(z, c)   -- 네모 안인지 (구역이 바라보는 방향으로 돌려서 확인)
    local r, dx, dy = math.rad(z.h), c.x - z.x, c.y - z.y
    return math.abs(dx * math.cos(r) + dy * math.sin(r)) <= z.w / 2 and math.abs(-dx * math.sin(r) + dy * math.cos(r)) <= z.l / 2 and math.abs(c.z - z.z) < 4.0
end

local function size(v, def) v = tonumber(v) or def return math.max(3.0, math.min(25.0, v)) end
local function add(kind)
    return function(src, args)
        local ped = GetPlayerPed(src)
        local c, m = GetEntityCoords(ped), 0
        for _, z in ipairs(Zones[kind]) do m = math.max(m, z.id) end
        local z = { id = m + 1, x = c.x, y = c.y, z = c.z - 1.0, h = GetEntityHeading(ped), w = size(args[1], Config.ZoneSize[1]), l = size(args[2], Config.ZoneSize[2]) }
        table.insert(Zones[kind], z)
        save()
        preview(src, 'on')
        notify(src, ('%s을 저장했어요. (가로 %.1fm · 세로 %.1fm · 모두 %d곳) 지금 네모로 보여요, /구역보기 로 끄세요.'):format(NAME[kind], z.w, z.l, #Zones[kind]), 'success')
    end
end
local ARGS = { { name = '가로', help = 'm · 비우면 기본' }, { name = '세로', help = 'm · 내가 바라보는 방향 길이' } }
QBCore.Commands.Add('수리구역추가', '서 있는 자리를 폐차 수리 구역으로 저장 (관리자)', ARGS, false, add('repair'), 'admin')
QBCore.Commands.Add('도색구역추가', '서 있는 자리를 녹 제거 · 도색 구역으로 저장 (관리자)', ARGS, false, add('paint'), 'admin')
QBCore.Commands.Add('구역삭제', '가장 가까운 수리 · 도색 구역 지우기 (관리자, 15m 안)', {}, false, function(src)
    local c, bk, bi, bd = GetEntityCoords(GetPlayerPed(src)), nil, nil, 15.0
    for kind, list in pairs(Zones) do
        for i, z in ipairs(list) do
            local d = #(c - vector3(z.x, z.y, z.z + 1.0))
            if d <= bd then bk, bi, bd = kind, i, d end
        end
    end
    if not bk then return notify(src, '15m 안에 구역이 없어요. /구역보기 로 찾아보세요.', 'error') end
    table.remove(Zones[bk], bi)
    save()
    preview(src, 'keep')
    notify(src, ('%s을 지웠어요. (남은 곳 %d곳)'):format(NAME[bk], #Zones[bk]), 'success')
end, 'admin')
QBCore.Commands.Add('구역보기', '저장한 수리 · 도색 구역을 네모로 보기 · 끄기 (관리자)', {}, false, function(src)
    preview(src, 'toggle')
    notify(src, ('수리 구역 %d곳 (노랑) · 도색 구역 %d곳 (파랑)'):format(#Zones.repair, #Zones.paint), 'primary')
end, 'admin')
