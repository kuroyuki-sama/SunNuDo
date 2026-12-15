local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands' })

RegisterNetEvent('qb-newsjob:server:addVehicleItems', function(plate)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player or Player.PlayerData.job.name ~= 'reporter' then return end
    if not exports['qb-vehiclekeys']:HasKeys(src, plate) then return end

    exports['qb-inventory']:CreateInventory('trunk-' .. plate)

    for slot, item in pairs(Config.VehicleItems) do
        exports['qb-inventory']:AddItem('trunk-' .. plate, item.name, item.amount, slot, item.info, 'qb-newsjob:vehicleItems')
    end
end)

if Config.UseableItems then
    QBCore.Functions.CreateUseableItem('newscam', function(source)
        local Player = exports['qb-core']:GetPlayer(source)
        if not Player or Player.PlayerData.job.name ~= 'reporter' then return end

        TriggerClientEvent('Cam:ToggleCam', source)
    end)

    QBCore.Functions.CreateUseableItem('newsmic', function(source)
        local Player = exports['qb-core']:GetPlayer(source)
        if not Player or Player.PlayerData.job.name ~= 'reporter' then return end

        TriggerClientEvent('Mic:ToggleMic', source)
    end)

    QBCore.Functions.CreateUseableItem('newsbmic', function(source)
        local Player = exports['qb-core']:GetPlayer(source)
        if not Player or Player.PlayerData.job.name ~= 'reporter' then return end

        TriggerClientEvent('Mic:ToggleBMic', source)
    end)
else
    QBCore.Commands.Add('newscam', 'Grab a news camera', {}, false, function(source, _)
        local Player = exports['qb-core']:GetPlayer(source)
        if not Player or Player.PlayerData.job.name ~= 'reporter' then return end

        TriggerClientEvent('Cam:ToggleCam', source)
    end)

    QBCore.Commands.Add('newsmic', 'Grab a news microphone', {}, false, function(source, _)
        local Player = exports['qb-core']:GetPlayer(source)
        if not Player or Player.PlayerData.job.name ~= 'reporter' then return end

        TriggerClientEvent('Mic:ToggleMic', source)
    end)

    QBCore.Commands.Add('newsbmic', 'Grab a Boom microphone', {}, false, function(source, _)
        local Player = exports['qb-core']:GetPlayer(source)
        if not Player or Player.PlayerData.job.name ~= 'reporter' then return end

        TriggerClientEvent('Mic:ToggleBMic', source)
    end)
end

-- 선누도: 방송 장비가 손에 붙어 안 떨어질 때  /newsreset (본인) · /newsreset 번호 (관리자: 다른 사람)
local NewsModels = { [joaat('prop_v_cam_01')] = true, [joaat('p_ing_microphonel_01')] = true, [joaat('prop_v_bmike_01')] = true }
QBCore.Commands.Add('newsreset', '손에 붙은 방송 카메라 · 마이크 내려놓기 (관리자는 번호로 다른 사람도)', { { name = '번호', help = '(관리자) 다른 사람 서버 번호, 비우면 나' } }, false, function(source, args)
    local target = tonumber(args[1]) or source
    if target ~= source and not (QBCore.Functions.HasPermission(source, 'admin') or QBCore.Functions.HasPermission(source, 'god') or IsPlayerAceAllowed(source, 'command')) then
        return TriggerClientEvent('QBCore:Notify', source, '다른 사람은 관리자만 풀어 줄 수 있어요.', 'error')
    end
    if not GetPlayerName(target) then return TriggerClientEvent('QBCore:Notify', source, '그 사람이 없어요.', 'error') end
    TriggerClientEvent('qb-newsjob:client:dropAll', target)
    -- 서버 쪽: 그 사람 몸에 붙은 방송 장비 지우기 (게임이 안 지워 준 경우)
    local ped = GetPlayerPed(target)
    for _, o in ipairs(GetAllObjects()) do
        if NewsModels[GetEntityModel(o)] and GetEntityAttachedTo(o) == ped then DeleteEntity(o) end   -- 붙어 있는 것만 (막 꺼내는 중인 남의 장비는 건드리지 않게)
    end
    TriggerClientEvent('QBCore:Notify', source, '방송 장비를 내려놨어요.', 'success')
end)
