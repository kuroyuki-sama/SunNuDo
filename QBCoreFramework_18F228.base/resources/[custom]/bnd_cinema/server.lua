local QBCore = exports['qb-core']:GetCoreObject()

local function allowed(src)
    return QBCore.Functions.HasPermission(src, Config.Permission) or QBCore.Functions.HasPermission(src, 'god') or IsPlayerAceAllowed(src, 'command')
end

for _, name in ipairs(Config.Commands) do
    QBCore.Commands.Add(name, '촬영 모드 켜기/끄기 (관리자 · 자유 카메라)', {}, false, function(src)
        if not allowed(src) then
            return TriggerClientEvent('QBCore:Notify', src, '관리자만 쓸 수 있어요.', 'error')
        end
        TriggerClientEvent('bnd_cinema:client:toggle', src)
    end, Config.Permission)
end
