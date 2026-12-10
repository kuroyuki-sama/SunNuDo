local QBCore = exports['qb-core']:GetCoreObject()

local Clerks, Blips = {}, {}
local open, shown, current = false, false, nil

local function notify(m, t) QBCore.Functions.Notify(m, t or 'primary') end

local function loadModel(m)
    local h = type(m) == 'number' and m or GetHashKey(m)
    RequestModel(h)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
    return HasModelLoaded(h) and h or nil
end

-- 점원 NPC: 내 화면에만 있는 고정 NPC (다른 사람 화면에도 각자 똑같이 서 있어요)
local function spawnClerk(i)
    local s = Config.Stores[i]
    local h = loadModel(Config.ClerkModel)
    if not h then return end
    local c = s.clerk
    local ok, gz = GetGroundZFor_3dCoord(c.x, c.y, c.z + 1.0, false)
    local ped = CreatePed(4, h, c.x, c.y, (ok and gz or c.z - 1.0), c.w, false, true)
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityHeading(ped, c.w)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedDiesWhenInjured(ped, false)
    SetPedFleeAttributes(ped, 0, false)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_IMPATIENT', 0, true)
    SetModelAsNoLongerNeeded(h)
    Clerks[i] = ped
end

CreateThread(function()
    for i, s in ipairs(Config.Stores) do
        local b = AddBlipForCoord(s.clerk.x, s.clerk.y, s.clerk.z)
        SetBlipSprite(b, Config.Blip.sprite)
        SetBlipColour(b, Config.Blip.color)
        SetBlipScale(b, Config.Blip.scale)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(Config.Blip.name)
        EndTextCommandSetBlipName(b)
        Blips[i] = b
    end
end)

local LINES = {
    '요즘 지하철 타는 사람이 부쩍 늘었어요. 교통정비공사가 열심히 하나 봐요.',
    '밤에는 골목 조심하세요. 요즘 우편함 털리는 일이 많대요.',
    '샌드위치는 오늘 아침에 들어온 거라 신선해요!',
    '트럭 운송 일 하시는 분들이 커피를 제일 많이 사 가요.',
    '시청 앞 벤치에 앉아 쉬는 사람이 많더라고요.',
}

local openShop
local function talk(i)
    local ped = Clerks[i]
    if GetResourceState('bnd_npc') ~= 'started' or not ped then return openShop(i) end
    if shown then exports['qb-core']:HideText() shown = false end
    open = true
    exports.bnd_npc:Talk({
        ped = ped, name = '편의점 점원', text = '어서 오세요! 필요한 거 있으세요?',
        options = {
            { id = 'buy', label = '물건 사기', icon = 'cart' },
            { id = 'chat', label = '동네 소식 묻기', icon = 'chat' },
            { id = 'exit', label = '나가기', icon = 'exit' },
        },
    }, function(id, picked)
        if id == 'chat' then
            exports.bnd_npc:Say(LINES[math.random(#LINES)])
            return true          -- 대화창 그대로
        end
        open = false
        if id == 'buy' then SetTimeout(350, function() openShop(i) end) end
    end)
end

openShop = function(i)
    QBCore.Functions.TriggerCallback('bnd_shop:server:wallet', function(w)
        open, current = true, i
        if shown then exports['qb-core']:HideText() shown = false end
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', store = Config.Stores[i].name, items = Config.Items, max = Config.MaxEach, cash = w.cash, bank = w.bank })
        -- 점원이 나를 봐요
        if Clerks[i] then TaskLookAtEntity(Clerks[i], PlayerPedId(), 5000, 2048, 3) end
    end)
end

-- 가까이 가면 점원을 만들고, 계산대 앞이면 [E] 안내
CreateThread(function()
    while true do
        local sleep = 800
        local pos = GetEntityCoords(PlayerPedId())
        local near = nil
        for i, s in ipairs(Config.Stores) do
            local c = vector3(s.clerk.x, s.clerk.y, s.clerk.z)
            local d = #(pos - c)
            if d < 60.0 then
                if not Clerks[i] or not DoesEntityExist(Clerks[i]) then spawnClerk(i) end
            elseif Clerks[i] and d > 90.0 then
                DeleteEntity(Clerks[i])
                Clerks[i] = nil
            end
            if d < 2.6 then near = i end
        end
        if near and not open and not IsPedInAnyVehicle(PlayerPedId(), false) then
            sleep = 0
            if not shown then exports['qb-core']:DrawText('[E] 점원과 대화하기', 'left') shown = true end
            if IsControlJustReleased(0, 38) then talk(near) end
        elseif shown then
            exports['qb-core']:HideText()
            shown = false
        end
        Wait(sleep)
    end
end)

RegisterNUICallback('buy', function(d, cb)
    QBCore.Functions.TriggerCallback('bnd_shop:server:buy', function(r)
        cb(r or { ok = false, error = '잠시 뒤에 다시 해 주세요.' })
    end, d.cart or {}, d.method)
end)

RegisterNUICallback('close', function(_, cb)
    cb('ok')
    open, current = false, nil
    SetNuiFocus(false, false)
end)

--------------------------------------------------------------------------------
-- 붕대 감기
--------------------------------------------------------------------------------
local busy = false
RegisterNetEvent('bnd_shop:client:use', function(kind)
    if busy then return end
    busy = true
    local ped = PlayerPedId()
    local dict, anim, prop, bone, off, rot, label, time
    dict, anim, label, time = 'missheistdockssetup1clipboard@idle_a', 'idle_a', '붕대 감는 중…', 4000
    RequestAnimDict(dict)
    local t = GetGameTimer() + 3000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < t do Wait(10) end
    local obj
    if prop then
        local h = loadModel(prop)
        if h then
            local p = GetEntityCoords(ped)
            obj = CreateObject(h, p.x, p.y, p.z + 0.2, true, true, false)
            AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, bone), off.x, off.y, off.z, rot.x, rot.y, rot.z, true, true, false, true, 1, true)
            SetModelAsNoLongerNeeded(h)
        end
    end
    TaskPlayAnim(ped, dict, anim, 8.0, -8.0, -1, 49, 0, false, false, false)
    QBCore.Functions.Progressbar('bnd_shop_use', label, time, false, true,
        { disableMovement = false, disableCarMovement = false, disableMouse = false, disableCombat = true }, {}, {}, {},
        function()
            if obj then DeleteEntity(obj) end
            StopAnimTask(ped, dict, anim, 1.0)
            busy = false
            TriggerServerEvent('bnd_shop:server:used', kind)
        end,
        function()
            if obj then DeleteEntity(obj) end
            StopAnimTask(ped, dict, anim, 1.0)
            busy = false
            notify('그만뒀어요.', 'error')
        end)
end)

RegisterNetEvent('bnd_shop:client:heal', function(amount)
    local ped = PlayerPedId()
    local max = GetEntityMaxHealth(ped)
    local add = math.floor((max - 100) * (amount / 100))
    SetEntityHealth(ped, math.min(max, GetEntityHealth(ped) + add))
    notify(('붕대를 감았어요. 체력 +%d'):format(amount), 'success')
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, p in pairs(Clerks) do if DoesEntityExist(p) then DeleteEntity(p) end end
    for _, b in pairs(Blips) do RemoveBlip(b) end
    if shown then exports['qb-core']:HideText() end
    if open then SetNuiFocus(false, false) end
end)
