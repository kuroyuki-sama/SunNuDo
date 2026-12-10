local QBCore = exports['qb-core']:GetCoreObject()

local function notify(src, msg, nType)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', 7000)
end

-- 관리자: /portalset 번호 a|b → 그쪽 [E] 자리와 도착 자리를 지금 자리 · 방향으로
QBCore.Commands.Add('portalset', '포탈 자리를 지금 자리로 저장 (관리자)', {
    { name = '번호', help = '포탈 번호 (번호 없이 쓰면 목록)' },
    { name = '쪽', help = 'a 또는 b' },
}, false, function(src, args)
    local i, side = tonumber(args[1]), tostring(args[2] or ''):lower()
    local p = i and Config.Portals[i]
    if not p or (side ~= 'a' and side ~= 'b') then
        for n, q in ipairs(Config.Portals) do
            notify(src, ('%d · %s (a %s ↔ b %s)'):format(n, q.label or '', q.a.name, q.b.name))
        end
        return notify(src, '예: /portalset 1 a (도착했을 때 바라볼 방향을 보고 서서)')
    end
    local ped = GetPlayerPed(src)
    local c, w = GetEntityCoords(ped), GetEntityHeading(ped)
    local at = { x = c.x, y = c.y, z = c.z }
    local arrive = { x = c.x, y = c.y, z = c.z, w = w }
    local base = ('Portals.%d.%s.'):format(i, side)
    local ok = GetResourceState('bnd_dev') == 'started' and pcall(function()
        exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), base .. 'at', at)
        exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), base .. 'arrive', arrive)
    end)
    if not ok then
        -- bnd_dev 가 없으면 이번 서버 켜짐 동안만 바꿔요
        p[side].at = vector3(at.x, at.y, at.z)
        p[side].arrive = vector4(arrive.x, arrive.y, arrive.z, arrive.w)
        TriggerClientEvent('bnd_cfg:set', -1, GetCurrentResourceName(), base .. 'at', at)
        TriggerClientEvent('bnd_cfg:set', -1, GetCurrentResourceName(), base .. 'arrive', arrive)
        notify(src, '저장은 안 되고 서버를 끌 때까지만 바뀌어요. (bnd_dev 를 켜 주세요)', 'error')
    end
    notify(src, ('%s · %s 자리를 지금 자리로 바꿨어요.'):format(p.label or ('포탈 ' .. i), p[side].name), 'success')
    print(('[bnd_portal] %s 님이 %s = %.2f, %.2f, %.2f, %.2f'):format(GetPlayerName(src), base, c.x, c.y, c.z, w))
end, 'admin')
