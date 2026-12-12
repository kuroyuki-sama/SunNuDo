local QBCore = exports['qb-core']:GetCoreObject()
local point = nil
local pendingSet = {}

local function defaultPoint()
    return {
        x = Config.DefaultPoint.x,
        y = Config.DefaultPoint.y,
        z = Config.DefaultPoint.z,
        w = Config.DefaultPoint.w or 0.0,
    }
end

local function loadPoint()
    point = defaultPoint()
    local raw = GetResourceKvpString('banknpc')
    if raw then
        local ok, data = pcall(json.decode, raw)
        if ok and type(data) == 'table' and tonumber(data.x) and tonumber(data.y) and tonumber(data.z) then
            point = {
                x = tonumber(data.x),
                y = tonumber(data.y),
                z = tonumber(data.z),
                w = tonumber(data.w or 0.0),
            }
        end
    end
end

local function sync(target)
    TriggerClientEvent('bnd_bank:client:point', target or -1, point)
end

CreateThread(function()
    loadPoint()
    Wait(500)
    sync(-1)
end)

RegisterNetEvent('bnd_bank:server:pointRequest', function()
    sync(source)
end)

local function savePoint(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end
    local c = GetEntityCoords(ped)
    point = { x = c.x, y = c.y, z = c.z, w = GetEntityHeading(ped) }
    SetResourceKvp('banknpc', json.encode(point))
    sync(-1)
    TriggerClientEvent('QBCore:Notify', src, '은행 NPC 위치를 저장했어요.', 'success')
end

local function npcCommand(src, args)
    if tostring(args[1] or ''):lower() == 'reset' then
        DeleteResourceKvp('banknpc')
        loadPoint()
        sync(-1)
        TriggerClientEvent('QBCore:Notify', src, '시청 업무 NPC 위치를 기본값으로 되돌렸어요.', 'success')
        return
    end
    pendingSet[src] = GetGameTimer() + 10000
    TriggerClientEvent('bnd_bank:client:capturePoint', src)
end

QBCore.Commands.Add('banknpc', '시청 업무 NPC 위치를 지금 자리로 저장해요. /banknpc reset', {}, false, npcCommand, 'admin')
QBCore.Commands.Add('cityhallnpc', '시청 업무 NPC 위치를 지금 자리로 저장해요. /cityhallnpc reset', {}, false, npcCommand, 'admin')

RegisterNetEvent('bnd_bank:server:capturePoint', function()
    local src = source
    local untilAt = pendingSet[src]
    if not untilAt or GetGameTimer() > untilAt then return end
    pendingSet[src] = nil
    savePoint(src)
end)

AddEventHandler('playerDropped', function()
    pendingSet[source] = nil
end)

local function amountOf(P, kind)
    if P.Functions and P.Functions.GetMoney then
        return tonumber(P.Functions.GetMoney(kind) or 0) or 0
    end
    local m = P.PlayerData.money or {}
    return tonumber(m[kind] or 0) or 0
end

local function inRange(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or not point then return false end
    local c = GetEntityCoords(ped)
    local dx, dy, dz = c.x - point.x, c.y - point.y, c.z - point.z
    return (dx * dx + dy * dy + dz * dz) <= (Config.ServerDistance * Config.ServerDistance)
end

QBCore.Functions.CreateCallback('bnd_bank:server:balance', function(src, cb)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return cb(false) end
    if not inRange(src) then return cb(false) end
    cb(true, amountOf(P, 'cash'), amountOf(P, 'bank'))
end)

RegisterNetEvent('bnd_bank:server:money', function(action, amount)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    if not inRange(src) then
        return TriggerClientEvent('QBCore:Notify', src, '은행 창구에서 너무 멀어요.', 'error')
    end

    action = tostring(action or ''):lower()
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 or amount > Config.MaxAmount then
        return TriggerClientEvent('QBCore:Notify', src, '금액을 올바르게 입력해 주세요.', 'error')
    end

    if action == 'deposit' then
        if amountOf(P, 'cash') < amount then
            return TriggerClientEvent('QBCore:Notify', src, '현금이 부족해요.', 'error')
        end
        if not P.Functions.RemoveMoney('cash', amount, 'bank-deposit') then
            return TriggerClientEvent('QBCore:Notify', src, '현금 입금에 실패했어요.', 'error')
        end
        local okAdd = true
        local okCall = pcall(function()
            local result = P.Functions.AddMoney('bank', amount, 'bank-deposit')
            if result == false then okAdd = false end
        end)
        if not okCall or not okAdd then
            P.Functions.AddMoney('cash', amount, 'bank-deposit-refund')
            return TriggerClientEvent('QBCore:Notify', src, '계좌 입금에 실패해서 현금을 돌려드렸어요.', 'error')
        end
        return TriggerClientEvent('bnd_bank:client:result', src, '현금 '..amount..'원을 계좌에 입금했어요.')
    end

    if action == 'withdraw' then
        if amountOf(P, 'bank') < amount then
            return TriggerClientEvent('QBCore:Notify', src, '계좌 잔액이 부족해요.', 'error')
        end
        if not P.Functions.RemoveMoney('bank', amount, 'bank-withdraw') then
            return TriggerClientEvent('QBCore:Notify', src, '계좌 출금에 실패했어요.', 'error')
        end
        local okAdd = true
        local okCall = pcall(function()
            local result = P.Functions.AddMoney('cash', amount, 'bank-withdraw')
            if result == false then okAdd = false end
        end)
        if not okCall or not okAdd then
            P.Functions.AddMoney('bank', amount, 'bank-withdraw-refund')
            return TriggerClientEvent('QBCore:Notify', src, '현금 출금에 실패해서 계좌 금액을 돌려드렸어요.', 'error')
        end
        return TriggerClientEvent('bnd_bank:client:result', src, '현금 '..amount..'원을 출금했어요.')
    end

    TriggerClientEvent('QBCore:Notify', src, '처리할 업무를 찾지 못했어요.', 'error')
end)
