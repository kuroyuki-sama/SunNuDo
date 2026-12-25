-- 네모 구역 그리기 · 관리자 미리보기
function BndInZone(z, c)
    local r, dx, dy = math.rad(z.h), c.x - z.x, c.y - z.y
    return math.abs(dx * math.cos(r) + dy * math.sin(r)) <= z.w / 2 and math.abs(-dx * math.sin(r) + dy * math.cos(r)) <= z.l / 2 and math.abs(c.z - z.z) < 4.0
end
local function quad(a, b, c, d, r, g, bl, al)   -- 네 점짜리 면 (앞뒤 모두 보이게)
    DrawPoly(a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, r, g, bl, al)
    DrawPoly(a.x, a.y, a.z, c.x, c.y, c.z, d.x, d.y, d.z, r, g, bl, al)
    DrawPoly(c.x, c.y, c.z, b.x, b.y, b.z, a.x, a.y, a.z, r, g, bl, al)
    DrawPoly(d.x, d.y, d.z, c.x, c.y, c.z, a.x, a.y, a.z, r, g, bl, al)
end
-- 바닥은 옅게 칠하고, 테두리는 낮은 빛 벽으로
function BndDrawZone(z, r, g, b)
    local h, up = math.rad(z.h), Config.ZoneEdge or 0.35
    local cs, sn, P = math.cos(h), math.sin(h), {}
    for i, s in ipairs({ { -1, 1 }, { 1, 1 }, { 1, -1 }, { -1, -1 } }) do
        local x, y = s[1] * z.w / 2, s[2] * z.l / 2
        P[i] = vector3(z.x + x * cs - y * sn, z.y + x * sn + y * cs, z.z + 0.06)
    end
    quad(P[1], P[2], P[3], P[4], r, g, b, 45)
    for i = 1, 4 do
        local a, c = P[i], P[i % 4 + 1]
        quad(a, c, vector3(c.x, c.y, c.z + up), vector3(a.x, a.y, a.z + up), r, g, b, 130)
    end
end
BndZoneColor = { repair = { 255, 211, 77 }, paint = { 77, 170, 255 } }

local Show, List = false, { repair = {}, paint = {} }
RegisterNetEvent('bnd_salvage:client:zones', function(zones, how)
    List = zones or List
    if how == 'on' then Show = true elseif how == 'toggle' then Show = not Show end
end)
CreateThread(function()
    while true do
        local sleep = 700
        if Show then
            sleep = 0
            local pos = GetEntityCoords(PlayerPedId())
            for kind, list in pairs(List) do
                local c = BndZoneColor[kind]
                for i, z in ipairs(list) do
                    if #(pos - vector3(z.x, z.y, z.z)) < 80.0 then
                        BndDrawZone(z, c[1], c[2], c[3])
                        BndText3D(vector3(z.x, z.y, z.z + 1.0), ('%s 구역 %d  (%.1f x %.1f m)'):format(kind == 'repair' and '수리' or '도색', i, z.w, z.l), true)
                    end
                end
            end
        end
        Wait(sleep)
    end
end)
