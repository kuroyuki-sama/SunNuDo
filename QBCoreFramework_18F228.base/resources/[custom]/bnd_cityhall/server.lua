local QBCore = exports['qb-core']:GetCoreObject()
local Points = {}

local function loadPoints()
    for k, v in pairs(Config.Points) do Points[k] = { x = v.x, y = v.y, z = v.z, w = v.w or 0.0 } end
    local s = GetResourceKvpString('points')
    if s then
        local ok, t = pcall(json.decode, s)
        if ok and type(t) == 'table' then
            local fresh = (tonumber(t._v) or 1) ~= (Config.PointsVersion or 1)   -- 시청 건물을 옮겼으면 예전 정문 자리는 안 써요
            for k, v in pairs(t) do
                if Points[k] and type(v) == 'table' and not (fresh and k == 'entrance') then Points[k] = v end
            end
        end
    end
end

local function sync(t) TriggerClientEvent('bnd_ch:client:points', t or -1, Points) end

CreateThread(function() loadPoints() sync() end)
RegisterNetEvent('bnd_ch:server:points', function() sync(source) end)

local function setPoint(src, key)
    local ped = GetPlayerPed(src)
    local c = GetEntityCoords(ped)
    Points[key] = { x = c.x, y = c.y, z = c.z, w = GetEntityHeading(ped) }
    local save = { _v = Config.PointsVersion or 1 }
    for k, v in pairs(Points) do save[k] = v end
    SetResourceKvp('points', json.encode(save))
    sync()
end

QBCore.Commands.Add('chset', '시청 문 위치를 지금 자리로 (관리자)', { { name = '이름', help = 'entrance(정문) / inside(안 나가는 곳)' } }, true, function(src, args)
    local k = tostring(args[1] or '')
    if k ~= 'entrance' and k ~= 'inside' then return TriggerClientEvent('QBCore:Notify', src, 'entrance 또는 inside', 'error') end
    setPoint(src, k)
    TriggerClientEvent('QBCore:Notify', src, '시청 ' .. k .. ' 위치를 옮겼어요.', 'success')
end, 'admin')

QBCore.Commands.Add('chanchor', '시청 책상 · 의자 배치 기준을 지금 자리로 (관리자)', {}, false, function(src)
    setPoint(src, 'anchor')
    TriggerClientEvent('QBCore:Notify', src, '책상 · 의자를 지금 자리 기준으로 옮겼어요.', 'success')
end, 'admin')

QBCore.Commands.Add('chreset', '시청 위치를 처음으로 (관리자)', {}, false, function(src)
    DeleteResourceKvp('points')
    loadPoints()
    sync()
end, 'admin')

exports('Points', function() return Points end)
