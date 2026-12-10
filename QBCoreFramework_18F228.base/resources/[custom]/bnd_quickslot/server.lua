local QBCore = exports['qb-core']:GetCoreObject()

-- 직업 차량 소환: 근무 중인 직업 · 차고 근처인지 서버에서 한 번 더 확인
QBCore.Functions.CreateCallback('bnd_quick:server:jobVehicle', function(src, cb, gi, vi)
    local P = QBCore.Functions.GetPlayer(src)
    local g = Config.JobGarages[tonumber(gi) or 0]
    local v = g and g.vehicles[tonumber(vi) or 0]
    if not P or not g or not v then return cb(false) end
    local job = P.PlayerData.job or {}
    if job.name ~= g.job or not job.onduty then return cb(false, '근무 중인 ' .. g.label .. ' 직원만 쓸 수 있어요.') end
    local c = GetEntityCoords(GetPlayerPed(src))
    local dx, dy = c.x - g.c.x, c.y - g.c.y
    if math.sqrt(dx * dx + dy * dy) > g.radius + 5.0 then return cb(false, '차고 근처에서만 소환할 수 있어요.') end
    cb(true, v.model)
end)
