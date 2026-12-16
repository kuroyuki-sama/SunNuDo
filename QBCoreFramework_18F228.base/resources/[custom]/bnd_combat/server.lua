local QBCore = exports['qb-core']:GetCoreObject()

-- 방탄복 입기: 가방에서 하나 빼고 → 게이지 채우기
QBCore.Functions.CreateUseableItem(Config.Vest.Item, function(src)
    TriggerClientEvent('bnd_combat:client:wearVest', src)
end)

local Wearing = {}
RegisterNetEvent('bnd_combat:server:wearVest', function()
    local src = source
    local t = GetGameTimer()
    if Wearing[src] and t - Wearing[src] < (Config.Vest.Seconds * 1000 - 500) then return end
    if not Wearing[src] then return end
    Wearing[src] = nil
    if not exports['qb-inventory']:RemoveItem(src, Config.Vest.Item, 1, false, 'bnd_combat:vest') then return end
    TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[Config.Vest.Item], 'remove')
    TriggerClientEvent('bnd_combat:client:setArmor', src, Config.Vest.Armor)
end)
RegisterNetEvent('bnd_combat:server:wearStart', function() Wearing[source] = GetGameTimer() end)
AddEventHandler('playerDropped', function() Wearing[source] = nil end)
