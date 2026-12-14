local QBCore = exports['qb-core']:GetCoreObject()

local Peds, Blips = {}, {}
local talking, shown = false, false
local OpenShop = nil

local function loadModel(m)
    local h = GetHashKey(m)
    RequestModel(h)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
    return HasModelLoaded(h) and h or nil
end

-- 점원 NPC (내 화면에만 있는 고정 NPC)
local function spawnPed(id)
    local s = Config.Shops[id]
    local h = loadModel(Config.PedModel)
    if not h then return end
    local c = s.pos
    local ok, gz = GetGroundZFor_3dCoord(c.x, c.y, c.z + 1.0, false)
    local ped = CreatePed(4, h, c.x, c.y, (ok and gz or c.z - 1.0), c.w, false, true)
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityHeading(ped, c.w)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedFleeAttributes(ped, 0, false)
    SetModelAsNoLongerNeeded(h)
    Peds[id] = ped
end

local function removePed(id)
    if Peds[id] and DoesEntityExist(Peds[id]) then DeleteEntity(Peds[id]) end
    Peds[id] = nil
end

local function makeBlips()
    for _, b in pairs(Blips) do RemoveBlip(b) end
    Blips = {}
    for id, s in pairs(Config.Shops) do
        local b = AddBlipForCoord(s.pos.x, s.pos.y, s.pos.z)
        SetBlipSprite(b, Config.Blip.sprite)
        SetBlipColour(b, Config.Blip.color)
        SetBlipScale(b, Config.Blip.scale)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(s.name)
        EndTextCommandSetBlipName(b)
        Blips[id] = b
    end
end
CreateThread(makeBlips)

local function moved(id) removePed(id) makeBlips() end
RegisterNetEvent('bnd_gunshop:client:moved', function(id, pos)
    if Config.Shops[id] then Config.Shops[id].pos = pos moved(id) end
end)
local function resync(res)
    if res ~= GetCurrentResourceName() then return end
    SetTimeout(200, function() for id in pairs(Config.Shops) do moved(id) end end)
end
AddEventHandler('bnd_cfg:set', resync)
AddEventHandler('bnd_cfg:all', resync)

--------------------------------------------------------------------------------
-- 판매 목록 화면 (사진 · 이름 · 값)
--------------------------------------------------------------------------------
local function openCatalog(id)
    QBCore.Functions.TriggerCallback('bnd_gunshop:server:catalog', function(data)
        if not data then return end
        local money = (QBCore.Functions.GetPlayerData() or {}).money or {}
        OpenShop = id
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', name = Config.Shops[id].name, items = data.items, img = Config.ImageUrl, maxAmmo = data.maxAmmo,
            needLicense = data.needLicense, hasLicense = data.hasLicense, bank = money[Config.MoneyType] or money.bank or 0, cash = money.cash or 0 })
    end)
end

local function closeCatalog()
    OpenShop = nil
    SetNuiFocus(false, false)
end

RegisterNUICallback('close', function(_, cb) closeCatalog() cb({}) end)

RegisterNUICallback('buy', function(data, cb)
    if not OpenShop then return cb({ ok = false, error = '점원 앞에서 다시 열어 주세요.' }) end
    TriggerServerEvent('bnd_gunshop:server:buy', OpenShop, data and data.item, data and data.qty)
    cb({ ok = true })
    -- 산 뒤 돈 표시를 고쳐요
    SetTimeout(600, function()
        if not OpenShop then return end
        local money = (QBCore.Functions.GetPlayerData() or {}).money or {}
        SendNUIMessage({ action = 'money', bank = money[Config.MoneyType] or money.bank or 0, cash = money.cash or 0 })
    end)
end)

--------------------------------------------------------------------------------
-- 점원과 대화 → 판매 목록
--------------------------------------------------------------------------------
local function talk(id)
    local s = Config.Shops[id]
    if shown then exports['qb-core']:HideText() shown = false end
    talking = true
    exports.bnd_npc:Talk({ ped = Peds[id], name = s.name .. ' · 점원', text = '어서 오세요. 권총부터 소총까지 있어요. 탄약도 같이 챙기세요.', options = {
        { id = 'browse', label = '총기 보기', icon = 'cart' },
        { id = 'exit', label = '나가기', icon = 'exit' },
    } }, function(pick)
        talking = false
        if pick == 'browse' then openCatalog(id) end
    end)
end

-- 가까이 가면 점원을 만들고, 앞에 서면 [E]
CreateThread(function()
    while true do
        local sleep = 800
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local near = nil
        for id, s in pairs(Config.Shops) do
            local dist = #(pos - vector3(s.pos.x, s.pos.y, s.pos.z))
            if dist < 60.0 then
                if not Peds[id] or not DoesEntityExist(Peds[id]) then spawnPed(id) end
            elseif Peds[id] and dist > 90.0 then
                removePed(id)
            end
            if dist < Config.TalkDistance then near = id end
        end
        if talking and not exports.bnd_npc:IsTalking() then talking = false end
        if OpenShop and (not near or near ~= OpenShop) then SendNUIMessage({ action = 'close' }) closeCatalog() end
        if near and not talking and not OpenShop and not IsPedInAnyVehicle(ped, false) then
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

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(Peds) do removePed(id) end
    if shown then exports['qb-core']:HideText() end
    if OpenShop then SetNuiFocus(false, false) end
end)
