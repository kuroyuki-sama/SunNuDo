local QBCore = exports['qb-core']:GetCoreObject()
local open, invite = false, nil

local function notify(m, t) QBCore.Functions.Notify(m, t or 'primary') end

-- F2 › 시민 행동 › 거래하기 (bnd_quickslot) · /trade
local function request()
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) then return notify('지금은 거래할 수 없어요.', 'error') end
    local me, best, bd = GetEntityCoords(ped), nil, Config.RequestRange
    for _, pl in ipairs(GetActivePlayers()) do
        if pl ~= PlayerId() then
            local d = #(GetEntityCoords(GetPlayerPed(pl)) - me)
            if d <= bd then best, bd = pl, d end
        end
    end
    if not best then return notify(('가까이(%dm)에 사람이 없어요.'):format(math.floor(Config.RequestRange)), 'error') end
    TriggerServerEvent('bnd_trade:server:request', GetPlayerServerId(best))
end
exports('Request', request)
RegisterCommand('trade', request, false)

-- 요청 받음: 화면 위 카드 · Y 수락 / N 거절 (마우스를 뺏지 않아요)
RegisterNetEvent('bnd_trade:client:invite', function(name, seconds)
    local my = {}
    invite = my
    SendNUIMessage({ action = 'invite', name = name, seconds = seconds })
    CreateThread(function()
        local untilAt = GetGameTimer() + seconds * 1000
        while invite == my and GetGameTimer() < untilAt do
            if IsControlJustPressed(0, 246) then invite = nil TriggerServerEvent('bnd_trade:server:answer', true) end   -- Y
            if IsControlJustPressed(0, 306) then invite = nil TriggerServerEvent('bnd_trade:server:answer', false) end  -- N
            Wait(0)
        end
        if invite == my then invite = nil TriggerServerEvent('bnd_trade:server:answer', false) end
        SendNUIMessage({ action = 'inviteHide' })
    end)
end)

local function refreshMine()
    QBCore.Functions.TriggerCallback('bnd_trade:server:mine', function(d) SendNUIMessage({ action = 'mine', data = d }) end)
end

RegisterNetEvent('bnd_trade:client:open', function()
    open = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open' })
    refreshMine()
end)

RegisterNetEvent('bnd_trade:client:state', function(v)
    SendNUIMessage({ action = 'state', data = v })
end)

RegisterNetEvent('bnd_trade:client:close', function()
    open = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end)

RegisterNUICallback('set', function(d, cb) TriggerServerEvent('bnd_trade:server:set', d.kind, d.a, d.b) SetTimeout(300, refreshMine) cb(1) end)
RegisterNUICallback('lock', function(d, cb) TriggerServerEvent('bnd_trade:server:lock', d.on == true) cb(1) end)
RegisterNUICallback('confirm', function(_, cb) TriggerServerEvent('bnd_trade:server:confirm') cb(1) end)
RegisterNUICallback('cancel', function(_, cb) TriggerServerEvent('bnd_trade:server:cancel') cb(1) end)

AddEventHandler('onResourceStop', function(r)
    if r == GetCurrentResourceName() and open then SetNuiFocus(false, false) end
end)
