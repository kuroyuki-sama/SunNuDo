local QBCore = exports['qb-core']:GetCoreObject()
local isOpen = false

-- 언더그라운드 브로커(한실장) 메뉴 [불법 사업체 인수] 가 불러요
RegisterNetEvent('bnd_illegal:client:open', function()
    if isOpen then return end
    QBCore.Functions.TriggerCallback('bnd_illegal:server:open', function(data)
        if not data then return QBCore.Functions.Notify('브로커 가까이에서 해 주세요.', 'error') end
        isOpen = true
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', data = data })
    end)
end)

local function relay(name)
    RegisterNUICallback(name, function(d, cb)
        QBCore.Functions.TriggerCallback('bnd_illegal:server:' .. name, function(r) cb(r or { ok = false, error = '잠시 뒤에 다시 해 주세요.' }) end, d.id)
    end)
end
relay('buy')
relay('drop')

RegisterNUICallback('close', function(_, cb)
    isOpen = false
    SetNuiFocus(false, false)
    cb({})
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and isOpen then SetNuiFocus(false, false) end
end)
