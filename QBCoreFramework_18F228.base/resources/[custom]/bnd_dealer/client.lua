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
-- 관리자 /dealerrate: 차 모델 성능 재기 (최고 속도 · 가속 · 제동 · 접지) → 서버가 등급 · 값을 정해요
RegisterNetEvent('bnd_dealer:client:rate', function(models)
    CreateThread(function()
        local out, n = {}, 0
        for _, m in ipairs(models or {}) do
            local h = joaat(m)
            if IsModelInCdimage(h) and IsModelAVehicle(h) then
                local speed = GetVehicleModelEstimatedMaxSpeed(h)
                if not speed or speed <= 0 then   -- 정보가 아직 없으면 잠깐 불러와서 다시
                    RequestModel(h)
                    local t = GetGameTimer() + 1500
                    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(0) end
                    speed = GetVehicleModelEstimatedMaxSpeed(h)
                    SetModelAsNoLongerNeeded(h)
                end
                if speed and speed > 0 then
                    out[m] = { speed = speed, accel = GetVehicleModelAcceleration(h), brake = GetVehicleModelMaxBraking(h), grip = GetVehicleModelMaxTraction(h) }
                    n = n + 1
                end
            end
            Wait(0)
        end
        TriggerLatentServerEvent('bnd_dealer:server:rated', 100000, out)
    end)
end)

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
-- 차 팔기: 딜러 근처에 세워 둔 내 차 (서버가 내 차인지 · 아무도 안 탔는지 확인)
--------------------------------------------------------------------------------
local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end
local talk

local function nearNets(id)
    local d = Config.Dealers[id]
    local at, nets = vector3(d.pos.x, d.pos.y, d.pos.z), {}
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        if NetworkGetEntityIsNetworked(veh) and #(GetEntityCoords(veh) - at) <= Config.SellRange then nets[#nets + 1] = VehToNet(veh) end
    end
    return nets
end

-- 차 고르기 → then(차)
local function pickCar(id, title, priceText, thenDo)
    QBCore.Functions.TriggerCallback('bnd_dealer:server:myCars', function(cars)
        local d = Config.Dealers[id]
        if not cars or #cars == 0 then
            talking = true
            return exports.bnd_npc:Talk({ ped = Peds[id], name = d.name .. ' · 딜러', text = ('제 근처 %dm 안에 손님 명의 차가 안 보여요. 차를 가져와서 내리신 다음 다시 말씀해 주세요.'):format(math.floor(Config.SellRange)),
                options = { { id = 'back', label = '돌아가기', icon = 'back' } } }, function(p) talking = false if p == 'back' then talk(id) end end)
        end
        local opts = {}
        for i, c in ipairs(cars) do opts[#opts + 1] = { id = 'c' .. i, label = priceText(c), icon = 'car' } end
        opts[#opts + 1] = { id = 'back', label = '돌아가기', icon = 'back' }
        talking = true
        exports.bnd_npc:Talk({ ped = Peds[id], name = d.name .. ' · 딜러', text = title, options = opts }, function(p)
            talking = false
            if p == 'back' then return talk(id) end
            local c = p and cars[tonumber(p:sub(2))]
            if c then thenDo(c) end
        end)
    end, id, nearNets(id))
end

local function sellToDealer(id)
    pickCar(id, ('어떤 차를 파시겠어요? 차 값의 %d%%를 드려요. (튜닝 값은 안 쳐 드려요)'):format(math.floor(Config.SellRate * 100 + 0.5)),
        function(c) return ('%s · %s → %s'):format(c.name, c.plate, c.sell > 0 and won(c.sell) or '값 못 매김') end,
        function(c)
            talking = true
            exports.bnd_npc:Talk({ ped = Peds[id], name = Config.Dealers[id].name .. ' · 딜러', text = ('%s(%s)을(를) %s에 파시겠어요? 팔면 되돌릴 수 없어요.'):format(c.name, c.plate, won(c.sell)), options = {
                { id = 'yes', label = ('%s에 팔기'):format(won(c.sell)), icon = 'money' },
                { id = 'back', label = '안 팔래요', icon = 'back' },
            } }, function(p)
                talking = false
                if p == 'yes' then TriggerServerEvent('bnd_dealer:server:sell', id, c.net) elseif p == 'back' then talk(id) end
            end)
        end)
end

local function sellToPlayer(id)
    pickCar(id, '어떤 차를 넘기시겠어요? 사실 분이 옆에 계셔야 해요.',
        function(c) return ('%s · %s'):format(c.name, c.plate) end,
        function(c)
            QBCore.Functions.TriggerCallback('bnd_dealer:server:nearPlayers', function(list)
                if not list or #list == 0 then return QBCore.Functions.Notify(('%dm 안에 사실 분이 없어요.'):format(math.floor(Config.TradeRange)), 'error') end
                local who = {}
                for _, p in ipairs(list) do who[#who + 1] = { value = tostring(p.id), text = ('%s (%d번)'):format(p.name, p.id) } end
                local r = exports['qb-input']:ShowInput({
                    header = ('%s · %s 팔기'):format(c.name, c.plate),
                    submitText = '제안하기',
                    inputs = {
                        { text = '사는 사람', name = 'buyer', type = 'select', options = who, default = who[1].value },
                        { text = '값 (원)', name = 'price', type = 'number', isRequired = true },
                    },
                })
                if r and tonumber(r.buyer) and tonumber(r.price) then TriggerServerEvent('bnd_dealer:server:offer', id, c.net, tonumber(r.buyer), tonumber(r.price)) end
            end)
        end)
end

-- 사는 사람: 제안 받기
RegisterNetEvent('bnd_dealer:client:offer', function(o)
    exports.bnd_npc:Talk({ name = '차량 거래 제안', text = ('%s 님이 %s(%s)을(를) %s에 팔겠대요. 사시겠어요? (%d초 안에)'):format(o.seller, o.name, o.plate, won(o.price), o.seconds or 60), options = {
        { id = 'yes', label = ('%s에 사기'):format(won(o.price)), icon = 'money' },
        { id = 'no', label = '거절하기', icon = 'exit' },
    } }, function(p) TriggerServerEvent('bnd_dealer:server:answer', p == 'yes') end)
end)

--------------------------------------------------------------------------------
-- 딜러와 대화 (경찰서 · 시청과 같은 대화창) → 판매 목록 · 차 팔기
--------------------------------------------------------------------------------
talk = function(id)
    local d = Config.Dealers[id]
    if shown then exports['qb-core']:HideText() shown = false end
    talking = true
    exports.bnd_npc:Talk({ ped = Peds[id], name = d.name .. ' · 딜러', text = '어서 오세요! 지금 들어와 있는 차들 보여 드릴까요? 사시면 바로 옆에 꺼내 드려요. 타시던 차를 파셔도 돼요.', options = {
        { id = 'browse', label = '판매 차 보기', icon = 'car' },
        { id = 'sell', label = ('내 차 팔기 (차 값의 %d%%)'):format(math.floor(Config.SellRate * 100 + 0.5)), icon = 'money' },
        { id = 'trade', label = '다른 사람에게 팔기', icon = 'donate' },
        { id = 'exit', label = '나가기', icon = 'exit' },
    } }, function(pick)
        talking = false
        if pick == 'browse' then openCatalog(id)
        elseif pick == 'sell' then sellToDealer(id)
        elseif pick == 'trade' then sellToPlayer(id) end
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
