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
