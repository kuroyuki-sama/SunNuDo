local QBCore = exports['qb-core']:GetCoreObject({ 'Functions', 'Commands' })
local sharedItems = exports['qb-core']:GetShared('Items')
local sharedWeapons = exports['qb-core']:GetShared('Weapons')

local function SplitStr(str, delimiter)
    local result = {}
    local from = 1
    local delim_from, delim_to = string.find(str, delimiter, from)
    while delim_from do
        result[#result + 1] = string.sub(str, from, delim_from - 1)
        from = delim_to + 1
        delim_from, delim_to = string.find(str, delimiter, from)
    end
    result[#result + 1] = string.sub(str, from)
    return result
end

local function Round(value, numDecimalPlaces)
    local mult = 10 ^ (numDecimalPlaces or 0)
    return math.floor(value * mult + 0.5) / mult
end

-- Functions

local function IsWeaponBlocked(WeaponName)
    local retval = false
    for _, name in pairs(Config.DurabilityBlockedWeapons) do
        if name == WeaponName then
            retval = true
            break
        end
    end
    return retval
end

-- Callback

QBCore.Functions.CreateCallback('qb-weapons:server:GetConfig', function(_, cb)
    cb(Config.WeaponRepairPoints)
end)

QBCore.Functions.CreateCallback('weapon:server:GetWeaponAmmo', function(source, cb, WeaponData)
    local Player = exports['qb-core']:GetPlayer(source)
    local retval = 0
    if WeaponData then
        if Player then
            local ItemData = Player.GetItemBySlot(WeaponData.slot)
            if ItemData then
                retval = ItemData.info.ammo and ItemData.info.ammo or 0
            end
        end
    end
    cb(retval, WeaponData.name)
end)

QBCore.Functions.CreateCallback('qb-weapons:server:RepairWeapon', function(source, cb, RepairPoint, data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    local minute = 60 * 1000
    local Timeout = math.random(5 * minute, 10 * minute)
    local WeaponData = sharedWeapons[GetHashKey(data.name)]
    local WeaponClass = (SplitStr(WeaponData.ammotype, '_')[2]):lower()

    if not Player then
        cb(false)
        return
    end

    if not Player.PlayerData.items[data.slot] then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.no_weapon_in_hand'), 'error')
        TriggerClientEvent('qb-weapons:client:SetCurrentWeapon', src, {}, false)
        cb(false)
        return
    end

    if not Player.PlayerData.items[data.slot].info.quality or Player.PlayerData.items[data.slot].info.quality == 100 then
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.no_damage_on_weapon'), 'error')
        cb(false)
        return
    end

    if not Player.RemoveMoney('cash', Config.WeaponRepairCosts[WeaponClass]) then
        cb(false)
        return
    end

    Config.WeaponRepairPoints[RepairPoint].IsRepairing = true
    Config.WeaponRepairPoints[RepairPoint].RepairingData = {
        CitizenId = Player.PlayerData.citizenid,
        WeaponData = Player.PlayerData.items[data.slot],
        Ready = false,
    }

    if not exports['qb-inventory']:RemoveItem(src, data.name, 1, data.slot, 'qb-weapons:server:RepairWeapon') then
        Player.AddMoney('cash', Config.WeaponRepairCosts[WeaponClass], 'qb-weapons:server:RepairWeapon')
        return
    end

    TriggerClientEvent('qb-inventory:client:ItemBox', src, sharedItems[data.name], 'remove')
    TriggerClientEvent('qb-inventory:client:CheckWeapon', src, data.name)
    TriggerClientEvent('qb-weapons:client:SyncRepairShops', -1, Config.WeaponRepairPoints[RepairPoint], RepairPoint)

    SetTimeout(Timeout, function()
        Config.WeaponRepairPoints[RepairPoint].IsRepairing = false
        Config.WeaponRepairPoints[RepairPoint].RepairingData.Ready = true
        TriggerClientEvent('qb-weapons:client:SyncRepairShops', -1, Config.WeaponRepairPoints[RepairPoint], RepairPoint)
        exports['qb-phone']:sendNewMailToOffline(Player.PlayerData.citizenid, {
            sender = Lang:t('mail.sender'),
            subject = Lang:t('mail.subject'),
            message = Lang:t('mail.message', { value = WeaponData.label })
        })

        SetTimeout(7 * 60000, function()
            if Config.WeaponRepairPoints[RepairPoint].RepairingData.Ready then
                Config.WeaponRepairPoints[RepairPoint].IsRepairing = false
                Config.WeaponRepairPoints[RepairPoint].RepairingData = {}
                TriggerClientEvent('qb-weapons:client:SyncRepairShops', -1, Config.WeaponRepairPoints[RepairPoint], RepairPoint)
            end
        end)
    end)

    cb(true)
end)

QBCore.Functions.CreateCallback('prison:server:checkThrowable', function(source, cb, weapon)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return cb(false) end
    local throwable = false
    for _, v in pairs(Config.Throwables) do
        if sharedWeapons[weapon].name == 'weapon_' .. v then
            if not exports['qb-inventory']:RemoveItem(source, 'weapon_' .. v, 1, false, 'prison:server:checkThrowable') then return cb(false) end
            throwable = true
            break
        end
    end
    cb(throwable)
end)

-- Events

RegisterNetEvent('qb-weapons:server:UpdateWeaponAmmo', function(CurrentWeaponData, amount)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    amount = tonumber(amount)
    if CurrentWeaponData then
        if Player.PlayerData.items[CurrentWeaponData.slot] then
            Player.PlayerData.items[CurrentWeaponData.slot].info.ammo = amount
        end
        Player.SetInventory(Player.PlayerData.items, true)
    end
end)

RegisterNetEvent('qb-weapons:server:TakeBackWeapon', function(k)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    local itemdata = Config.WeaponRepairPoints[k].RepairingData.WeaponData
    itemdata.info.quality = 100
    exports['qb-inventory']:AddItem(src, itemdata.name, 1, false, itemdata.info, 'qb-weapons:server:TakeBackWeapon')
    TriggerClientEvent('qb-inventory:client:ItemBox', src, sharedItems[itemdata.name], 'add')
    Config.WeaponRepairPoints[k].IsRepairing = false
    Config.WeaponRepairPoints[k].RepairingData = {}
    TriggerClientEvent('qb-weapons:client:SyncRepairShops', -1, Config.WeaponRepairPoints[k], k)
end)

RegisterNetEvent('qb-weapons:server:SetWeaponQuality', function(data, hp)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    local WeaponSlot = Player.PlayerData.items[data.slot]
    WeaponSlot.info.quality = hp
    Player.SetInventory(Player.PlayerData.items, true)
end)

RegisterNetEvent('qb-weapons:server:UpdateWeaponQuality', function(data, RepeatAmount)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    local WeaponData = sharedWeapons[GetHashKey(data.name)]
    local WeaponSlot = Player.PlayerData.items[data.slot]
    local DecreaseAmount = Config.DurabilityMultiplier[data.name]
    if WeaponSlot then
        if not IsWeaponBlocked(WeaponData.name) then
            if WeaponSlot.info.quality then
                for _ = 1, RepeatAmount, 1 do
                    if WeaponSlot.info.quality - DecreaseAmount > 0 then
                        WeaponSlot.info.quality = Round(WeaponSlot.info.quality - DecreaseAmount, 2)
                    else
                        WeaponSlot.info.quality = 0
                        TriggerClientEvent('qb-weapons:client:UseWeapon', src, data, false)
                        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.weapon_broken_need_repair'), 'error')
                        break
                    end
                end
            else
                WeaponSlot.info.quality = 100
                for _ = 1, RepeatAmount, 1 do
                    if WeaponSlot.info.quality - DecreaseAmount > 0 then
                        WeaponSlot.info.quality = Round(WeaponSlot.info.quality - DecreaseAmount, 2)
                    else
                        WeaponSlot.info.quality = 0
                        TriggerClientEvent('qb-weapons:client:UseWeapon', src, data, false)
                        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.weapon_broken_need_repair'), 'error')
                        break
                    end
                end
            end
        end
    end
    Player.SetInventory(Player.PlayerData.items, true)
end)

RegisterNetEvent('qb-weapons:server:removeWeaponAmmoItem', function(item)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player or type(item) ~= 'table' or not item.name or not item.slot then return end
    exports['qb-inventory']:RemoveItem(source, item.name, 1, item.slot, 'qb-weapons:server:removeWeaponAmmoItem')
end)

-- Commands

QBCore.Commands.Add('repairweapon', 'Repair Weapon (God Only)', { { name = 'hp', help = Lang:t('info.hp_of_weapon') } }, true, function(source, args)
    TriggerClientEvent('qb-weapons:client:SetWeaponQuality', source, tonumber(args[1]))
end, 'god')

-- Items

-- AMMO
for ammoItem, properties in pairs(Config.AmmoTypes) do
    QBCore.Functions.CreateUseableItem(ammoItem, function(source, item)
        TriggerClientEvent('qb-weapons:client:AddAmmo', source, properties.ammoType, properties.amount, item)
    end)
end

-- TINTS

local function GetWeaponSlotByName(items, weaponName)
    for index, item in pairs(items) do
        if item.name == weaponName then
            return item, index
        end
    end
    return nil, nil
end

local function IsMK2Weapon(weaponHash)
    local weaponName = sharedWeapons[weaponHash]['name']
    return string.find(weaponName, 'mk2') ~= nil
end

local function EquipWeaponTint(source, tintIndex, item, isMK2)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return end

    local ped = GetPlayerPed(source)
    local selectedWeaponHash = GetSelectedPedWeapon(ped)

    if selectedWeaponHash == `WEAPON_UNARMED` then
        TriggerClientEvent('QBCore:Notify', source, 'You have no weapon selected.', 'error')
        return
    end

    local weaponName = sharedWeapons[selectedWeaponHash].name
    if not weaponName then return end

    if isMK2 and not IsMK2Weapon(selectedWeaponHash) then
        TriggerClientEvent('QBCore:Notify', source, 'This tint is only for MK2 weapons', 'error')
        return
    end

    local weaponSlot, weaponSlotIndex = GetWeaponSlotByName(Player.PlayerData.items, weaponName)
    if not weaponSlot then return end

    if weaponSlot.info.tint == tintIndex then
        TriggerClientEvent('QBCore:Notify', source, 'This tint is already applied to your weapon.', 'error')
        return
    end

    weaponSlot.info.tint = tintIndex
    Player.PlayerData.items[weaponSlotIndex] = weaponSlot
    Player.SetInventory(Player.PlayerData.items, true)
    exports['qb-inventory']:RemoveItem(source, item, 1, false, 'qb-weapon:EquipWeaponTint')
    TriggerClientEvent('qb-inventory:client:ItemBox', source, sharedItems[item], 'remove')
    TriggerClientEvent('qb-weapons:client:EquipTint', source, selectedWeaponHash, tintIndex)
end

for i = 0, 7 do
    QBCore.Functions.CreateUseableItem('weapontint_' .. i, function(source, item)
        EquipWeaponTint(source, i, item.name, false)
    end)
end

for i = 0, 32 do
    QBCore.Functions.CreateUseableItem('weapontint_mk2_' .. i, function(source, item)
        EquipWeaponTint(source, i, item.name, true)
    end)
end

-- Attachments

-- 선누도: 부품 끼우기 · 빼기 (인벤토리 [총기 부품] 창과 부품 [사용] 이 같이 써요)

local function componentOf(part, weaponName)
    return WeaponAttachments[part] and WeaponAttachments[part][weaponName] or nil
end

-- 이 부품과 같은 칸에 들어가는 부품들
local function sameSlotParts(part)
    for _, s in ipairs(WeaponPartSlots) do
        for _, item in ipairs(s.items) do if item == part then return s.items end end
    end
    return { part }
end

-- 총에 달린 것 중 이 칸의 부품 이름들
local function fittedIn(parts, weaponName, attachments)
    local out = {}
    for _, a in pairs(attachments or {}) do
        for _, item in ipairs(parts) do
            if componentOf(item, weaponName) == a.component then out[#out + 1] = item break end
        end
    end
    return out
end

local function gunAt(src, slot)
    local Player = exports['qb-core']:GetPlayer(src)
    local gun = Player and Player.PlayerData.items[tonumber(slot) or 0]
    if not gun or gun.type ~= 'weapon' then return nil end
    gun.info = type(gun.info) == 'table' and gun.info or {}
    return gun
end

local function setAttachments(src, gun, without, add)
    local drop, list = {}, {}
    for _, item in ipairs(without) do drop[componentOf(item, gun.name)] = true end
    for _, a in pairs(gun.info.attachments or {}) do if not drop[a.component] then list[#list + 1] = { component = a.component } end end
    if add then list[#list + 1] = { component = componentOf(add, gun.name) } end
    gun.info.attachments = list
    return exports['qb-inventory']:SetItemData(src, gun.name, 'info', gun.info, gun.slot)
end

local function box(src, item, kind) TriggerClientEvent('qb-inventory:client:ItemBox', src, sharedItems[item], kind, 1) end
local function removedComponents(parts, weaponName)
    local out = {}
    for _, item in ipairs(parts) do out[#out + 1] = componentOf(item, weaponName) end
    return out
end

-- 끼우기: 같은 칸에 다른 부품이 있으면 바꿔 끼고, 빼낸 부품은 가방으로
local function fitPart(src, slot, part)
    local gun = gunAt(src, slot)
    if not gun then return false, '총을 찾을 수 없어요.' end
    local component = componentOf(part, gun.name)
    if not component then return false, '이 총에는 달 수 없는 부품이에요.' end
    local old = fittedIn(sameSlotParts(part), gun.name, gun.info.attachments)
    for _, item in ipairs(old) do if item == part then return false, '이미 달려 있어요.' end end
    if not exports['qb-inventory']:RemoveItem(src, part, 1, false, 'qb-weapons:fitPart') then return false, '가방에 그 부품이 없어요.' end
    local given = {}
    local function undo()
        for _, item in ipairs(given) do exports['qb-inventory']:RemoveItem(src, item, 1, false, 'qb-weapons:fitPart-undo') end
        exports['qb-inventory']:AddItem(src, part, 1, false, false, 'qb-weapons:fitPart-undo')
    end
    for _, item in ipairs(old) do
        if not exports['qb-inventory']:AddItem(src, item, 1, false, false, 'qb-weapons:fitPart-swap') then
            undo()
            return false, '가방이 꽉 차서 바꿔 낄 수 없어요.'
        end
        given[#given + 1] = item
    end
    if not setAttachments(src, gun, old, part) then undo() return false, '부품을 달지 못했어요.' end
    box(src, part, 'remove')
    for _, item in ipairs(old) do box(src, item, 'add') end
    TriggerClientEvent('qb-weapons:client:PartsChanged', src, gun.name, gun.slot, removedComponents(old, gun.name), component)
    return true
end

-- 빼기 → 가방으로
local function takePart(src, slot, part)
    local gun = gunAt(src, slot)
    if not gun then return false, '총을 찾을 수 없어요.' end
    if not componentOf(part, gun.name) or #fittedIn({ part }, gun.name, gun.info.attachments) == 0 then return false, '달려 있지 않은 부품이에요.' end
    if not exports['qb-inventory']:AddItem(src, part, 1, false, false, 'qb-weapons:takePart') then return false, '가방이 꽉 차서 뺄 수 없어요.' end
    if not setAttachments(src, gun, { part }) then
        exports['qb-inventory']:RemoveItem(src, part, 1, false, 'qb-weapons:takePart-undo')
        return false, '부품을 빼지 못했어요.'
    end
    box(src, part, 'add')
    TriggerClientEvent('qb-weapons:client:PartsChanged', src, gun.name, gun.slot, removedComponents({ part }, gun.name))
    return true
end

QBCore.Functions.CreateCallback('qb-weapons:server:part', function(source, cb, action, slot, part)
    part = tostring(part or '')
    local ok, err
    if action == 'fit' then ok, err = fitPart(source, slot, part) elseif action == 'take' then ok, err = takePart(source, slot, part) end
    local Player = exports['qb-core']:GetPlayer(source)
    cb({ ok = ok == true, err = err, items = Player and Player.PlayerData.items or {} })
end)

-- 가방에서 부품을 [사용] 하면: 손에 든 총에 끼워요
for attachmentItem in pairs(WeaponAttachments) do
    QBCore.Functions.CreateUseableItem(attachmentItem, function(source, item)
        local weapon = sharedWeapons[GetSelectedPedWeapon(GetPlayerPed(source))]
        local Player = exports['qb-core']:GetPlayer(source)
        local gun = weapon and Player and GetWeaponSlotByName(Player.PlayerData.items, weapon.name)
        if not gun then return TriggerClientEvent('QBCore:Notify', source, '총을 손에 들거나, 가방에서 총을 눌러 부품 칸에 끌어다 놓으세요.', 'error') end
        local ok, err = fitPart(source, gun.slot, item.name)
        TriggerClientEvent('QBCore:Notify', source, ok and ('%s을(를) 달았어요.'):format(sharedItems[item.name].label) or err, ok and 'success' or 'error')
    end)
end
