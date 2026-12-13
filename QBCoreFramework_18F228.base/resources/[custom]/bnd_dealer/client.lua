local QBCore = exports['qb-core']:GetCoreObject()

local Peds, Blips = {}, {}
local talking, shown = false, false


local function loadModel(m)
    local h = GetHashKey(m)
    RequestModel(h)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
    return HasModelLoaded(h) and h or nil
end

-- 딜러 NPC (내 화면에만 있는 고정 NPC)
local function spawnPed(id)
    local d = Config.Dealers[id]
    local h = loadModel(Config.PedModel)
    if not h then return end
    local c = d.pos
    local ok, gz = GetGroundZFor_3dCoord(c.x, c.y, c.z + 1.0, false)
    local ped = CreatePed(4, h, c.x, c.y, (ok and gz or c.z - 1.0), c.w, false, true)
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityHeading(ped, c.w)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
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
    for id, d in pairs(Config.Dealers) do
        local b = AddBlipForCoord(d.pos.x, d.pos.y, d.pos.z)
        SetBlipSprite(b, Config.Blip.sprite)
        SetBlipColour(b, Config.Blip.color)
        SetBlipScale(b, Config.Blip.scale)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(d.name)
        EndTextCommandSetBlipName(b)
        Blips[id] = b
    end
end
CreateThread(makeBlips)

-- 관리자가 자리를 옮기면 바로 반영 (bnd_dev 저장은 설정 동기화로 와요)
local function moved(id)
    removePed(id)
    makeBlips()
end
RegisterNetEvent('bnd_dealer:client:moved', function(id, pos)
    if Config.Dealers[id] then Config.Dealers[id].pos = pos moved(id) end
end)
-- 설정 동기화(cfgsync)가 값을 바꾼 뒤에 다시 그려요
local function resync(res)
    if res ~= GetCurrentResourceName() then return end
    SetTimeout(200, function() for id in pairs(Config.Dealers) do moved(id) end end)
end
AddEventHandler('bnd_cfg:set', resync)
AddEventHandler('bnd_cfg:all', resync)

--------------------------------------------------------------------------------
-- 산 차를 꺼낼 빈자리: 가까운 도로 칸 → 안 되면 플레이어 주변 둥글게. 차 · 사람 · 물건이 없는 곳만
--------------------------------------------------------------------------------
local function clearAt(x, y, z)
    if IsAnyVehicleNearPoint(x, y, z, 3.5) then return false end
    -- 차 · 사람 · 물건이 반경 안에 있으면 안 돼요
    if IsPositionOccupied(x, y, z, 2.6, false, true, true, true, false, 0, false) then return false end
    return true
end

local function findSpot()
    local ped = PlayerPedId()
    local me = GetEntityCoords(ped)
    local maxD = Config.SpawnMaxDistance
    -- 1) 가까운 도로 칸 (차가 서 있기 좋은 곳)
    for n = 1, 25 do
        local ok, pos, heading = GetNthClosestVehicleNodeWithHeading(me.x, me.y, me.z, n, 1, 3.0, 0)
        if ok and pos then
            local d = #(pos - me)
            if d > maxD then break end
            if d > 3.0 and clearAt(pos.x, pos.y, pos.z) then return { x = pos.x, y = pos.y, z = pos.z + 0.3, w = heading or 0.0 } end
        end
    end
    -- 2) 플레이어 주변 원 (주차장 · 넓은 땅)
    local h = GetEntityHeading(ped)
    for r = 5.0, math.min(maxD, 20.0), 2.5 do
        for a = 0, 330, 30 do
            local rad = math.rad(a)
            local x, y = me.x + math.cos(rad) * r, me.y + math.sin(rad) * r
            local found, gz = GetGroundZFor_3dCoord(x, y, me.z + 3.0, false)
            if found and math.abs(gz - me.z) < 3.0 and clearAt(x, y, gz + 0.5) then
                return { x = x, y = y, z = gz + 0.3, w = h }
            end
        end
    end
    return nil
end

--------------------------------------------------------------------------------
-- 판매 목록 화면 (사진 · 이름 · 값)
--------------------------------------------------------------------------------
local OpenDealer = nil

local function openCatalog(id)
    QBCore.Functions.TriggerCallback('bnd_dealer:server:catalog', function(data)
        if not data then return end
        local pd = QBCore.Functions.GetPlayerData() or {}
        local money = pd.money or {}
        OpenDealer = id
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', name = Config.Dealers[id].name, day = data.day, cars = data.cars, img = Config.ImageUrl,
            bank = money[Config.MoneyType] or money.bank or 0, cash = money.cash or 0 })
    end, id)
end

local function closeCatalog()
    OpenDealer = nil
    SetNuiFocus(false, false)
end

RegisterNUICallback('close', function(_, cb) closeCatalog() cb({}) end)

RegisterNUICallback('buy', function(data, cb)
    local id = OpenDealer
    if not id then return cb({ ok = false, error = '딜러 옆에서 다시 열어 주세요.' }) end
    if IsPedInAnyVehicle(PlayerPedId(), false) then return cb({ ok = false, error = '차에서 내려서 사 주세요.' }) end
    local spot = findSpot()
    if not spot then return cb({ ok = false, error = '근처에 차를 꺼낼 빈자리가 없어요. 넓은 곳으로 옮겨서 다시 해 주세요.' }) end
    TriggerServerEvent('bnd_dealer:server:buy', id, data and data.model, spot)
    closeCatalog()
    cb({ ok = true })
end)

-- 산 차: 시동 · 기름 · 길 안내
RegisterNetEvent('bnd_dealer:client:bought', function(net, plate)
    local t = GetGameTimer() + 5000
    while not NetworkDoesNetworkIdExist(net) and GetGameTimer() < t do Wait(10) end
    if not NetworkDoesNetworkIdExist(net) then return end
    local veh = NetToVeh(net)
    if veh == 0 then return end
    SetVehicleOnGroundProperly(veh)
    SetVehicleDirtLevel(veh, 0.0)
    SetVehicleFuelLevel(veh, 100.0)
    if GetResourceState('LegacyFuel') == 'started' then pcall(function() exports['LegacyFuel']:SetFuel(veh, 100.0) end) end
    local c = GetEntityCoords(veh)
    SetNewWaypoint(c.x, c.y)
end)

--------------------------------------------------------------------------------
-- 딜러와 대화 (경찰서 · 시청과 같은 대화창) → 판매 목록
--------------------------------------------------------------------------------
local function talk(id)
    local d = Config.Dealers[id]
    if shown then exports['qb-core']:HideText() shown = false end
    talking = true
    exports.bnd_npc:Talk({ ped = Peds[id], name = d.name .. ' · 딜러', text = '어서 오세요! 오늘 들어온 차들 보여 드릴까요? 사시면 바로 옆에 꺼내 드려요.', options = {
        { id = 'browse', label = '오늘의 차 보기', icon = 'car' },
        { id = 'exit', label = '나가기', icon = 'exit' },
    } }, function(pick)
        talking = false
        if pick == 'browse' then openCatalog(id) end
    end)
end

-- 가까이 가면 딜러를 만들고, 앞에 서면 [E]
CreateThread(function()
    while true do
        local sleep = 800
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local near = nil
        for id, d in pairs(Config.Dealers) do
            local dist = #(pos - vector3(d.pos.x, d.pos.y, d.pos.z))
            if dist < 60.0 then
                if not Peds[id] or not DoesEntityExist(Peds[id]) then spawnPed(id) end
            elseif Peds[id] and dist > 90.0 then
                removePed(id)
            end
            if dist < Config.TalkDistance then near = id end
        end
        if talking and not exports.bnd_npc:IsTalking() then talking = false end
        if OpenDealer and (not near or near ~= OpenDealer) then SendNUIMessage({ action = 'close' }) closeCatalog() end
        if near and not talking and not OpenDealer and not IsPedInAnyVehicle(ped, false) then
            sleep = 0
            if not shown then exports['qb-core']:DrawText('[E] 딜러와 대화하기', 'left') shown = true end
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
    if OpenDealer then SetNuiFocus(false, false) end
end)
