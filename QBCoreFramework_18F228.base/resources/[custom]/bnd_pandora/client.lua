local QBCore = exports['qb-core']:GetCoreObject()

local busy = false
local shown = nil
local function notify(m, t) QBCore.Functions.Notify(m, t or 'primary') end
local function showPrompt(t) if shown ~= t then shown = t exports['qb-core']:DrawText(t, 'left') end end
local function hidePrompt() if shown then shown = nil exports['qb-core']:HideText() end end

--------------------------------------------------------------------------------
-- 작업대: 가까우면 깔고 멀면 치워요 · 자리가 바뀌면 다시 깔아요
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
-- 제작
--------------------------------------------------------------------------------
local function craft(item)
    QBCore.Functions.TriggerCallback('bnd_pandora:server:start', function(ok, res)
        if not ok then return notify(res, 'error') end
        busy = true
        hidePrompt()
        QBCore.Functions.Progressbar('bnd_pandora_craft', '약품 만드는 중...', res * 1000, false, true,
            { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true },
            { animDict = 'mini@repair', anim = 'fixing_a_ped', flags = 1 }, {}, {},
            function()
                ClearPedTasks(PlayerPedId())
                busy = false
                TriggerServerEvent('bnd_pandora:server:finish')
            end,
            function()
                ClearPedTasks(PlayerPedId())
                busy = false
                TriggerServerEvent('bnd_pandora:server:cancel')
                notify('그만뒀어요. 재료는 그대로예요.', 'error')
            end)
    end, item)
end

local function openBench()
    busy = true
    QBCore.Functions.TriggerCallback('bnd_pandora:server:open', function(ok, list)
        busy = false
        if not ok then return notify(list, 'error') end
        hidePrompt()
        exports.bnd_npc:Panel({
            title = '판도라 약품 작업대', icon = 'heal',
            desc = '만들 약품을 고르세요. 재료가 모두 있어야 만들 수 있어요.',
            items = list,
            info = '빈 주사기 · 화학 시약은 장씨에게, 붕대는 편의점, 사과 · 벌집은 벌목, 광석은 채광에서 구해요.',
            buttons = { { id = 'craft', label = '만들기', primary = true }, { id = 'cancel', label = '닫기' } },
        }, function(id, d)
            if id == 'craft' and d.item then craft(d.item) end
        end)
    end)
end

CreateThread(function()
    while true do
        local sleep = 700
        local near = false
        if Bench and DoesEntityExist(Bench) and not busy and not IsPedInAnyVehicle(PlayerPedId(), false) then
            local d = #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(Bench))
            if d < 10.0 then sleep = 200 end
            if d < Config.Bench.InteractDistance + 0.6 and not exports.bnd_npc:IsTalking() and not exports.bnd_npc:IsPanelOpen() then
                near = true
                sleep = 0
                showPrompt('[E] 판도라 약품 작업대')
                if IsControlJustReleased(0, 38) then openBench() end
            end
        end
        if not near then hidePrompt() end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- 약품 쓰기
--------------------------------------------------------------------------------
local UseLabel = { recovery_syringe = '회복 주사 맞는 중...', h_patch = 'H-패치 붙이는 중...', limit_over_patch = '리미트 오버 패치 붙이는 중...' }
local patching = false   -- H-패치 회복 중

RegisterNetEvent('bnd_pandora:client:use', function(item, seconds)
    local ped = PlayerPedId()
    local why
    if busy then why = '지금은 쓸 수 없어요.'
    elseif item ~= 'limit_over_patch' and GetEntityHealth(ped) >= GetEntityMaxHealth(ped) then why = '체력이 이미 가득 차 있어요.'
    elseif item == 'h_patch' and patching then why = 'H-패치가 이미 회복하고 있어요.' end
    if why then
        TriggerServerEvent('bnd_pandora:server:useCancel')
        return notify(why, 'error')
    end
    busy = true
    QBCore.Functions.Progressbar('bnd_pandora_use', UseLabel[item], math.floor(seconds * 1000), false, true,
        { disableMovement = false, disableCarMovement = false, disableMouse = false, disableCombat = true },
        { animDict = 'missheistdockssetup1clipboard@idle_a', anim = 'idle_a', flags = 49 }, {}, {},
        function()
            ClearPedSecondaryTask(PlayerPedId())
            busy = false
            TriggerServerEvent('bnd_pandora:server:used')
        end,
        function()
            ClearPedSecondaryTask(PlayerPedId())
            busy = false
            TriggerServerEvent('bnd_pandora:server:useCancel')
            notify('그만뒀어요.', 'error')
        end)
end)

local function addHealth(n)
    local ped = PlayerPedId()
    if IsEntityDead(ped) then return end
    SetEntityHealth(ped, math.min(GetEntityMaxHealth(ped), GetEntityHealth(ped) + n))
end

RegisterNetEvent('bnd_pandora:client:heal', function(item)
    if item == 'recovery_syringe' then
        addHealth(Config.Recovery.Heal)
        return notify(('회복 주사를 맞았어요. 체력 +%d'):format(Config.Recovery.Heal), 'success')
    end
    if patching then return end
    patching = true
    local H = Config.HPatch
    local start, done = GetGameTimer(), 0
    local ped = PlayerPedId()
    local lastHp, lastArmor = GetEntityHealth(ped), GetPedArmour(ped)
    notify(('H-패치를 붙였어요. %d초 동안 회복해요. (맞으면 멈춰요)'):format(H.Duration), 'success')
    while done < H.Heal do
        Wait(100)
        ped = PlayerPedId()
        if IsEntityDead(ped) or GetEntityHealth(ped) < lastHp or GetPedArmour(ped) < lastArmor then
            notify('공격을 받아서 H-패치 회복이 멈췄어요.', 'error')
            break
        end
        local want = math.min(H.Heal, math.floor(H.Heal * (GetGameTimer() - start) / (H.Duration * 1000)))
        if want > done then addHealth(want - done) done = want end
        lastHp, lastArmor = GetEntityHealth(ped), GetPedArmour(ped)
    end
    patching = false
end)

--------------------------------------------------------------------------------
-- 리미트 오버: 최대 체력 늘리기 (옷 · 모델이 바뀌면 게임이 되돌려서 계속 다시 걸어요)
--------------------------------------------------------------------------------
local baseMax = nil   -- 원래 최대 체력 (효과가 없으면 nil)

local function limitOff()
    if not baseMax then return end
    local ped, base = PlayerPedId(), baseMax
    baseMax = nil
    SetPedMaxHealth(ped, base)
    if GetEntityHealth(ped) > base then SetEntityHealth(ped, base) end
end

RegisterNetEvent('bnd_pandora:client:limit', function(on, add)
    if not on then return limitOff() end
    if baseMax then return end
    baseMax = GetEntityMaxHealth(PlayerPedId())
    local target = baseMax + add
    CreateThread(function()
        while baseMax do
            local ped = PlayerPedId()
            if GetEntityMaxHealth(ped) ~= target then SetPedMaxHealth(ped, target) end
            Wait(500)
        end
    end)
end)
RegisterNetEvent('QBCore:Client:OnPlayerUnload', limitOff)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    removeBench()
    hidePrompt()
    limitOff()
end)
