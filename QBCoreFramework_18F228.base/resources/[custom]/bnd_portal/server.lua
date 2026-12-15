local QBCore = exports['qb-core']:GetCoreObject()

local function notify(src, msg, nType)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', 7000)
end

--------------------------------------------------------------------------------
-- 포탈 쓰기: 손님은 "쓸게요" 만 보내고, 서버가 확인한 뒤 도착 자리를 보내 줘요
--------------------------------------------------------------------------------
local Last = {}   -- [src] = 마지막으로 쓴 시각

RegisterNetEvent('bnd_portal:server:use', function(i, side)
    local src = source
    local function deny(msg)
        if msg then notify(src, msg, 'error') end
        TriggerClientEvent('bnd_portal:client:denied', src)
    end
    local p = Config.Portals[tonumber(i) or 0]
    if not p or (side ~= 'a' and side ~= 'b') then return deny() end
    local here, there = p[side], p[side == 'a' and 'b' or 'a']

    local P = QBCore.Functions.GetPlayer(src)
    if not P then return deny() end
    local md = P.PlayerData.metadata or {}
    if md.ishandcuffed then return deny('수갑을 찬 상태로는 이동할 수 없어요.') end
    if md.isdead or md.inlaststand then return deny() end

    local ped = GetPlayerPed(src)
    if GetVehiclePedIsIn(ped, false) ~= 0 then return deny('차에서 내려야 이동할 수 있어요.') end
    if #(GetEntityCoords(ped) - here.at) > Config.Radius + 1.5 then return deny() end

    -- 다른 모드가 정하는 출입 (예: 카지노 펜트하우스는 카지노 주인 갱단 보스만). 나가는 쪽은 막지 않아요
    local a = p.access
    if a and side == a.from then
        local okA, allowed, why = false, false, nil
        if GetResourceState(a.resource) == 'started' then
            local res = exports[a.resource]
            if a.passPlayer then
                okA, allowed, why = pcall(function() return res[a.export](res, src) end)   -- res:Fn(src): export 는 첫 칸(res)을 버려서 이래야 플레이어 번호가 가요
            else
                okA, allowed, why = pcall(function() return res[a.export](src) end)        -- 예전 방식 그대로 (카지노 펜트하우스 문: 지금 설정 유지)
            end
        end
        if not (okA and allowed) then return deny((okA and type(why) == 'string' and why) or a.deny or '들어갈 수 없어요.') end
    end

    local now = os.time()
    if now - (Last[src] or 0) < Config.Cooldown then return deny() end
    Last[src] = now

    local d = there.arrive
    TriggerClientEvent('bnd_portal:client:go', src, { x = d.x, y = d.y, z = d.z, w = d.w })
end)

AddEventHandler('playerDropped', function() Last[source] = nil end)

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
