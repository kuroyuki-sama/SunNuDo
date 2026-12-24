local QBCore = exports['qb-core']:GetCoreObject()

local busy = false      -- 만드는 중
local isOpen = false    -- 제작 창이 열림
local shown = nil
local function notify(m, t) QBCore.Functions.Notify(m, t or 'primary') end
local function showPrompt(t) if shown ~= t then shown = t exports['qb-core']:DrawText(t, 'left') end end
local function hidePrompt() if shown then shown = nil exports['qb-core']:HideText() end end

--------------------------------------------------------------------------------
-- 제작대: 가까우면 깔고 멀면 치워요 · 자리가 바뀌면 다시 깔아요
--------------------------------------------------------------------------------
local Bench, BenchAt = nil, nil

local function removeBench()
    if Bench and DoesEntityExist(Bench) then DeleteEntity(Bench) end
    Bench, BenchAt = nil, nil
end

local function spawnBench()
    removeBench()
    local hash
    for _, m in ipairs(Config.Bench.Models) do
        if IsModelInCdimage(joaat(m)) then hash = joaat(m) break end
    end
    if not hash then return end
    RequestModel(hash)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(20) end
    if not HasModelLoaded(hash) then return end
    local c = Config.Bench.Coords
    RequestCollisionAtCoord(c.x, c.y, c.z)
    Bench = CreateObject(hash, c.x, c.y, c.z, false, false, false)
    BenchAt = c
    SetEntityHeading(Bench, c.w)
    PlaceObjectOnGroundProperly(Bench)
    FreezeEntityPosition(Bench, true)
    SetEntityInvincible(Bench, true)
    SetModelAsNoLongerNeeded(hash)
end

CreateThread(function()
    while true do
        local c = Config.Bench.Coords
        local d = #(GetEntityCoords(PlayerPedId()) - vector3(c.x, c.y, c.z))
        if Config.Bench.Enabled == false or d > 60.0 then
            if Bench then removeBench() end
        elseif d < 40.0 then
            local moved = BenchAt and (#(vector3(BenchAt.x, BenchAt.y, BenchAt.z) - vector3(c.x, c.y, c.z)) > 0.01 or BenchAt.w ~= c.w)
            if moved or not (Bench and DoesEntityExist(Bench)) then spawnBench() end
        end
        Wait(1000)
    end
end)

--------------------------------------------------------------------------------
-- 제작 창
--------------------------------------------------------------------------------
local function closeUi()
    if not isOpen then return end
    isOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function openBench()
    busy = true
    QBCore.Functions.TriggerCallback('bnd_gunmaker:server:open', function(ok, list)
        busy = false
        if not ok then return notify(list, 'error') end
        hidePrompt()
        isOpen = true
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', list = list })
    end)
end

RegisterNUICallback('close', function(_, cb)
    cb({})
    closeUi()
end)

RegisterNUICallback('craft', function(d, cb)
    if busy then return cb({ ok = false, error = '이미 만들고 있어요.' }) end
    busy = true
    QBCore.Functions.TriggerCallback('bnd_gunmaker:server:start', function(ok, res)
        if not ok then
            busy = false
            return cb({ ok = false, error = res })
        end
        cb({ ok = true })
        closeUi()
        QBCore.Functions.Progressbar('bnd_gunmaker_craft', '제작하는 중...', res * 1000, false, true,
            { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true },
            { animDict = 'mini@repair', anim = 'fixing_a_ped', flags = 1 }, {}, {},
            function()
                ClearPedTasks(PlayerPedId())
                busy = false
                TriggerServerEvent('bnd_gunmaker:server:finish')
            end,
            function()
                ClearPedTasks(PlayerPedId())
                busy = false
                TriggerServerEvent('bnd_gunmaker:server:cancel')
                notify('그만뒀어요. 재료는 그대로예요.', 'error')
            end)
    end, d.id)
end)

CreateThread(function()
    while true do
        local sleep = 700
        local near = false
        if Bench and DoesEntityExist(Bench) and not busy and not isOpen and not IsPedInAnyVehicle(PlayerPedId(), false) then
            local d = #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(Bench))
            if d < 10.0 then sleep = 200 end
            if d < Config.Bench.InteractDistance + 0.6 and not (GetResourceState('bnd_npc') == 'started' and (exports.bnd_npc:IsTalking() or exports.bnd_npc:IsPanelOpen())) then
                near = true
                sleep = 0
                showPrompt('[E] 불법 총기 제작대')
                if IsControlJustReleased(0, 38) then openBench() end
            end
        end
        if not near then hidePrompt() end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    closeUi()
    removeBench()
    hidePrompt()
end)
