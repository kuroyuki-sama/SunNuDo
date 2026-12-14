local Defs = {}
local Spawned = {}       -- [id] = { obj = , ped = }
local CashierPed = nil
local Open = nil         -- { kind = 'table', id = n } | { kind = 'cashier' }
local prompt = nil
local blip = nil

local function showPrompt(t) if prompt ~= t then prompt = t exports['qb-core']:DrawText(t, 'left') end end
local function hidePrompt() if prompt then prompt = nil exports['qb-core']:HideText() end end

local function loadModel(m)
    local h = type(m) == 'number' and m or joaat(m)
    if not IsModelInCdimage(h) then return nil end
    RequestModel(h)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
    return HasModelLoaded(h) and h or nil
end

local function makePed(model, x, y, z, h)
    local m = model and loadModel(model)
    if not m then return nil end
    local ped = CreatePed(4, m, x, y, z, h, false, false)
    SetEntityHeading(ped, h)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetModelAsNoLongerNeeded(m)
    return ped
end

local function despawn(id)
    local s = Spawned[id]
    if not s then return end
    if s.obj and DoesEntityExist(s.obj) then DeleteObject(s.obj) end
    if s.ped and DoesEntityExist(s.ped) then DeletePed(s.ped) end
    Spawned[id] = nil
end

local function spawn(id, d)
    local s = {}
    if d.prop and Config.TableProps[d.game] then
        local m = loadModel(Config.TableProps[d.game])
        if m then
            s.obj = CreateObject(m, d.x, d.y, d.z, false, false, false)
            SetEntityHeading(s.obj, d.h)
            FreezeEntityPosition(s.obj, true)
            SetModelAsNoLongerNeeded(m)
        end
    end
    if Config.DealerPed and d.game ~= 'holdem' then
        local r = math.rad(d.h)
        s.ped = makePed(Config.DealerPed, d.x + math.sin(r) * 0.9, d.y - math.cos(r) * 0.9, d.z, d.h)
    end
    Spawned[id] = s
end

RegisterNetEvent('bnd_casino:client:tables', function(list)
    for id in pairs(Spawned) do despawn(id) end
    Defs = list or {}
end)
RegisterNetEvent('bnd_casino:client:cashierPos', function(v) Config.Cashier = vector4(v.x, v.y, v.z, v.w) end)

CreateThread(function()
    Wait(1000)
    TriggerServerEvent('bnd_casino:server:sync')
    local b = Config.Blip
    if b and b.pos then
        blip = AddBlipForCoord(b.pos.x, b.pos.y, b.pos.z)
        SetBlipSprite(blip, b.sprite or 679)
        SetBlipColour(blip, b.colour or 4)
        SetBlipScale(blip, 0.85)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(b.name or '카지노')
        EndTextCommandSetBlipName(blip)
    end
end)

-- 가까우면 테이블 · 직원 깔기, 멀면 치우기
local cashierAt = nil
CreateThread(function()
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        for id, d in ipairs(Defs) do
            local dist = #(pos - vector3(d.x, d.y, d.z))
            if dist < 120.0 and not Spawned[id] then spawn(id, d)
            elseif dist > 150.0 and Spawned[id] then despawn(id) end
        end
        for id in pairs(Spawned) do if not Defs[id] then despawn(id) end end
        local c = Config.Cashier
        local cd = #(pos - vector3(c.x, c.y, c.z))
        if Config.CashierPed and cd < 120.0 and (not CashierPed or cashierAt ~= c) then
            if CashierPed and DoesEntityExist(CashierPed) then DeletePed(CashierPed) end
            -- 직원은 창구 너머 (바라보는 방향으로 1.2m) 에서 손님을 봐요
            local r = math.rad(c.w)
            CashierPed = makePed(Config.CashierPed, c.x - math.sin(r) * 1.2, c.y + math.cos(r) * 1.2, c.z - 1.0, (c.w + 180.0) % 360.0)
            cashierAt = c
        elseif CashierPed and cd > 150.0 then
            DeletePed(CashierPed) CashierPed, cashierAt = nil, nil
        end
        Wait(1500)
    end
end)

--------------------------------------------------------------------------------
-- 창 열기 / 닫기
--------------------------------------------------------------------------------
local function closeUI(tellServer)
    if not Open then return end
    local was = Open
    Open = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    if tellServer ~= false and was.kind == 'table' then TriggerServerEvent('bnd_casino:server:close') end
end

local function openTable(id)
    Open = { kind = 'table', id = id }
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', mode = 'table', quick = Config.QuickBets, games = Config.Games })
    TriggerServerEvent('bnd_casino:server:open', id)
end

local function openCashier()
    Open = { kind = 'cashier' }
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', mode = 'cashier', quick = Config.QuickBets })
    TriggerServerEvent('bnd_casino:server:cashier')
end

RegisterNetEvent('bnd_casino:client:view', function(v)
    if Open and Open.kind == 'table' and Open.id == v.id then SendNUIMessage({ action = 'view', view = v }) end
end)
RegisterNetEvent('bnd_casino:client:cashier', function(s)
    if Open and Open.kind == 'cashier' then SendNUIMessage({ action = 'cashier', state = s }) end
end)
RegisterNetEvent('bnd_casino:client:msg', function(text)
    if Open then SendNUIMessage({ action = 'msg', text = text }) else exports['qb-core']:Notify(text, 'error') end
end)
RegisterNetEvent('bnd_casino:client:forceClose', function() closeUI(false) end)

RegisterNUICallback('close', function(_, cb) closeUI() cb({}) end)
RegisterNUICallback('sit', function(d, cb) if Open and Open.id then TriggerServerEvent('bnd_casino:server:sit', Open.id, d.buyin) end cb({}) end)
RegisterNUICallback('leave', function(_, cb) if Open and Open.id then TriggerServerEvent('bnd_casino:server:leave', Open.id) end cb({}) end)
RegisterNUICallback('bet', function(d, cb) if Open and Open.id then TriggerServerEvent('bnd_casino:server:bet', Open.id, d.side, d.amount) end cb({}) end)
RegisterNUICallback('act', function(d, cb) if Open and Open.id then TriggerServerEvent('bnd_casino:server:act', Open.id, d.action, d.amount) end cb({}) end)
RegisterNUICallback('exchange', function(d, cb) if Open and Open.kind == 'cashier' then TriggerServerEvent('bnd_casino:server:exchange', d.kind, d.amount) end cb({}) end)

--------------------------------------------------------------------------------
-- [E] 안내
--------------------------------------------------------------------------------
local nearKind, nearId = nil, nil
CreateThread(function()
    while true do
        nearKind, nearId = nil, nil
        local ped = PlayerPedId()
        if LocalPlayer.state.isLoggedIn and not IsPedInAnyVehicle(ped, false) then
            local pos = GetEntityCoords(ped)
            local c = Config.Cashier
            if #(pos - vector3(c.x, c.y, c.z)) < Config.UseDistance then nearKind = 'cashier'
            else
                local best = Config.UseDistance + 0.6
                for id, d in ipairs(Defs) do
                    local dist = #(pos - vector3(d.x, d.y, d.z + 1.0))
                    if dist < best then best, nearKind, nearId = dist, 'table', id end
                end
            end
        end
        -- 창을 연 채로 멀어지면 닫아요
        if Open then
            local pos = GetEntityCoords(ped)
            local far
            if Open.kind == 'table' then local d = Defs[Open.id] far = not d or #(pos - vector3(d.x, d.y, d.z + 1.0)) > 4.0
            else local c = Config.Cashier far = #(pos - vector3(c.x, c.y, c.z)) > 4.0 end
            if far or IsPedDeadOrDying(ped, true) then closeUI() end
        end
        Wait(300)
    end
end)

CreateThread(function()
    while true do
        if nearKind and not Open then
            if nearKind == 'cashier' then showPrompt('[E] 칩 교환소')
            else
                local d = Defs[nearId]
                local g = d and Config.Games[d.game]
                showPrompt(('[E] %s (테이블 %d)'):format(g and g.label or '테이블', nearId))
            end
            if IsControlJustReleased(0, 38) then
                hidePrompt()
                if nearKind == 'cashier' then openCashier() else openTable(nearId) end
            end
            Wait(0)
        else
            if prompt then hidePrompt() end
            Wait(250)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    hidePrompt()
    if Open then SetNuiFocus(false, false) end
    for id in pairs(Spawned) do despawn(id) end
    if CashierPed and DoesEntityExist(CashierPed) then DeletePed(CashierPed) end
    if blip then RemoveBlip(blip) end
end)
