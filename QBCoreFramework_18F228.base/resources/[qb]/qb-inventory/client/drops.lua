HoldingDrop = false
local bagObject = nil
local heldDrop = nil
CurrentDrop = nil

-- Functions

function GetDrops()
    QBCore.Functions.TriggerCallback('qb-inventory:server:GetCurrentDrops', function(drops)
        if not drops then return end
        for k, v in pairs(drops) do
            local bag = NetworkGetEntityFromNetworkId(v.entityId)
            if DoesEntityExist(bag) then
                exports['qb-target']:AddTargetEntity(bag, {
                    options = {
                        {
                            icon = 'fas fa-backpack',
                            label = Lang:t('menu.o_bag'),
                            action = function()
                                TriggerServerEvent('qb-inventory:server:openDrop', k)
                                CurrentDrop = k
                            end,
                        },
                    },
                    distance = 2.5,
                })
            end
        end
    end)
end

-- Events

RegisterNetEvent('qb-inventory:client:removeDropTarget', function(dropId)
    while not NetworkDoesNetworkIdExist(dropId) do Wait(10) end
    local bag = NetworkGetEntityFromNetworkId(dropId)
    while not DoesEntityExist(bag) do Wait(10) end
    exports['qb-target']:RemoveTargetEntity(bag)
end)

RegisterNetEvent('qb-inventory:client:setupDropTarget', function(dropId)
    while not NetworkDoesNetworkIdExist(dropId) do Wait(10) end
    local bag = NetworkGetEntityFromNetworkId(dropId)
    while not DoesEntityExist(bag) do Wait(10) end
    local newDropId = 'drop-' .. dropId
    exports['qb-target']:AddTargetEntity(bag, {
        options = {
            {
                icon = 'fa-solid fa-suitcase',
                label = Lang:t('menu.o_bag'),
                action = function()
                    TriggerServerEvent('qb-inventory:server:openDrop', newDropId)
                    CurrentDrop = newDropId
                end,
            },
            {
                icon = 'fas fa-hand-pointer',
                label = Lang:t('menu.p_bag'),
                action = function()
                    if IsPedArmed(PlayerPedId(), 4) then
                        return QBCore.Functions.Notify(Lang:t('notify.nogunbag'), "error", 5500)
                    end
                    if HoldingDrop then
                        return QBCore.Functions.Notify(Lang:t('notify.hasbag'), "error", 5500)
                    end
                    AttachEntityToEntity(
                        bag,
                        PlayerPedId(),
                        GetPedBoneIndex(PlayerPedId(), Config.ItemDropObjectBone),
                        Config.ItemDropObjectOffset[1].x,
                        Config.ItemDropObjectOffset[1].y,
                        Config.ItemDropObjectOffset[1].z,
                        Config.ItemDropObjectOffset[2].x,
                        Config.ItemDropObjectOffset[2].y,
                        Config.ItemDropObjectOffset[2].z,
                        true, true, false, true, 1, true
                    )
                    bagObject = bag
                    HoldingDrop = true
                    heldDrop = newDropId
                    exports['qb-core']:DrawText(Lang:t('interaction.drop_bag'))
                end,
            }
        },
        distance = 2.5,
    })
end)

-- NUI Callbacks

RegisterNUICallback('DropItem', function(item, cb)
    QBCore.Functions.TriggerCallback('qb-inventory:server:createDrop', function(dropId)
        if dropId then
            while not NetworkDoesNetworkIdExist(dropId) do Wait(10) end
            local bag = NetworkGetEntityFromNetworkId(dropId)
            SetModelAsNoLongerNeeded(bag)
            PlaceObjectOnGroundProperly(bag)
            FreezeEntityPosition(bag, true)
            local newDropId = 'drop-' .. dropId
            cb(newDropId)
        else
            cb(false)
        end
    end, item)
end)

-- Thread

CreateThread(function()
    while true do
        if HoldingDrop then
            if IsControlJustPressed(0, 47) then
                DetachEntity(bagObject, true, true)
                local coords = GetEntityCoords(PlayerPedId())
                local forward = GetEntityForwardVector(PlayerPedId())
                local x, y, z = table.unpack(coords + forward * 0.57)
                SetEntityCoords(bagObject, x, y, z - 0.9, false, false, false, false)
                FreezeEntityPosition(bagObject, true)
                exports['qb-core']:HideText()
                TriggerServerEvent('qb-inventory:server:updateDrop', heldDrop, coords)
                HoldingDrop = false
                bagObject = nil
                heldDrop = nil
            end
        end
        Wait(0)
    end
end)

-- 선누도: 떨어진 가방을 [E] 로 줍기 (ALT 대상 메뉴를 몰라도 되게)
local NearDrops = {}   -- [dropId] = netId

local function trackDrop(netId)
    if netId then NearDrops['drop-' .. netId] = netId end
end
RegisterNetEvent('qb-inventory:client:setupDropTarget', function(dropId) trackDrop(dropId) end)
RegisterNetEvent('qb-inventory:client:removeDropTarget', function(dropId) NearDrops['drop-' .. tostring(dropId)] = nil end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    QBCore.Functions.TriggerCallback('qb-inventory:server:GetCurrentDrops', function(drops)
        NearDrops = {}
        for k, v in pairs(drops or {}) do NearDrops[k] = v.entityId end
    end)
end)
CreateThread(function()
    Wait(2000)
    if LocalPlayer.state.isLoggedIn then
        QBCore.Functions.TriggerCallback('qb-inventory:server:GetCurrentDrops', function(drops)
            for k, v in pairs(drops or {}) do NearDrops[k] = v.entityId end
        end)
    end
end)

CreateThread(function()
    local shown = false
    while true do
        local sleep = 500
        local ped = PlayerPedId()
        local near = nil
        if not HoldingDrop and not IsPedInAnyVehicle(ped, false) and next(NearDrops) then
            local pos = GetEntityCoords(ped)
            local best = 1.8
            for id, net in pairs(NearDrops) do
                if NetworkDoesNetworkIdExist(net) then
                    local bag = NetworkGetEntityFromNetworkId(net)
                    if bag ~= 0 and DoesEntityExist(bag) and not IsEntityAttached(bag) then
                        local d = #(pos - GetEntityCoords(bag))
                        if d < 8.0 then sleep = 150 end
                        if d < best then best, near = d, id end
                    end
                end
            end
        end
        if near then
            sleep = 0
            if not shown then exports['qb-core']:DrawText('[E] 떨어진 물건 줍기', 'left') shown = true end
            if IsControlJustReleased(0, 38) then
                TriggerServerEvent('qb-inventory:server:openDrop', near)
                CurrentDrop = near
            end
        elseif shown then
            exports['qb-core']:HideText()
            shown = false
        end
        Wait(sleep)
    end
end)
