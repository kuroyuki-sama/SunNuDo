-- 선누도 확성기 아이템
local QBCore = exports['qb-core']:GetCoreObject()

CreateThread(function()
    local name = Config.Megaphone and Config.Megaphone.Item or 'megaphone'
    if not QBCore.Shared.Items[name] then
        print(('^3[bnd_voice] 아이템 %s 가 qb-core/shared/items.lua 에 없어요. 확성기를 쓰려면 추가해 주세요.^7'):format(name))
        return
    end
    QBCore.Functions.CreateUseableItem(name, function(src)
        TriggerClientEvent('bnd_voice:client:megaphone', src)
    end)
end)

-- 관리자: 확성기 자리 맞추기 (/megafix → 화살표로 맞추고 Enter 로 저장)
QBCore.Commands.Add('megafix', '확성기 드는 자리 맞추기 (관리자)', {}, false, function(src)
    TriggerClientEvent('bnd_voice:client:megafix', src)
end, 'admin')

RegisterNetEvent('bnd_voice:server:megafix', function(pos, rot)
    local src = source
    if not QBCore.Functions.HasPermission(src, 'admin') then return end
    if type(pos) ~= 'table' or type(rot) ~= 'table' then return end
    local P = { x = tonumber(pos.x) or 0, y = tonumber(pos.y) or 0, z = tonumber(pos.z) or 0 }
    local R = { x = tonumber(rot.x) or 0, y = tonumber(rot.y) or 0, z = tonumber(rot.z) or 0 }
    local ok = GetResourceState('bnd_dev') == 'started' and pcall(function()
        exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), 'Megaphone.HandPos', P)
        exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), 'Megaphone.HandRot', R)
    end)
    print(('[bnd_voice] 확성기 자리: HandPos = { x = %.2f, y = %.2f, z = %.2f }, HandRot = { x = %.1f, y = %.1f, z = %.1f }'):format(P.x, P.y, P.z, R.x, R.y, R.z))
    TriggerClientEvent('QBCore:Notify', src, ok and '확성기 자리를 저장했어요. 모두에게 바로 적용돼요.' or '저장은 못 했어요(bnd_dev 꺼짐). 서버 콘솔에 찍힌 값을 config.lua 에 넣어 주세요.', ok and 'success' or 'error', 8000)
end)
