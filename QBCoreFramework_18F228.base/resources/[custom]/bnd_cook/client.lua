local QBCore = exports['qb-core']:GetCoreObject()
local prompt, busy = nil, false
local Blips = {}

local function showPrompt(t) if prompt ~= t then prompt = t exports['qb-core']:DrawText(t, 'left') end end
local function hidePrompt() if prompt then prompt = nil exports['qb-core']:HideText() end end

local function makeBlips()
    for _, b in ipairs(Blips) do RemoveBlip(b) end
    Blips = {}
    for _, r in ipairs(Config.Restaurants or {}) do
        if r.blip and r.blip.pos then
            local b = AddBlipForCoord(r.blip.pos.x, r.blip.pos.y, r.blip.pos.z)
            SetBlipSprite(b, r.blip.sprite or 106)
            SetBlipColour(b, r.blip.colour or 47)
            SetBlipScale(b, 0.8)
            SetBlipAsShortRange(b, true)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(r.label)
            EndTextCommandSetBlipName(b)
            Blips[#Blips + 1] = b
        end
    end
end
CreateThread(makeBlips)
RegisterNetEvent('bnd_cfg:set', function(res) if res == GetCurrentResourceName() then SetTimeout(100, makeBlips) end end)
RegisterNetEvent('bnd_cook:client:stations', function(ri, st) if Config.Restaurants[ri] then Config.Restaurants[ri].stations = st end end)

-- 집 요리 가구: bnd_property 가구 중 cook = true 인 모델
local function stoveModels()
    local set = {}
    if GetResourceState('bnd_property') ~= 'started' then return set end
    local ok, furn = pcall(function() return exports.bnd_property:GetFurnitureDefs() end)
    if ok and type(furn) == 'table' then
        for _, d in pairs(furn) do if d.cook and d.model then set[joaat(d.model)] = true end end
    else
        set[joaat('prop_cooker_03')] = true
    end
    return set
end
local StoveSet = nil

-- 가까운 요리 자리 찾기 → where, ref
local function findStation(pos)
    for ri, r in ipairs(Config.Restaurants or {}) do
        for _, st in ipairs(r.stations or {}) do
            if #(pos - vector3(st.x, st.y, st.z)) < Config.InteractDistance then return 'restaurant', ri end
        end
    end
    StoveSet = StoveSet or stoveModels()
    for _, obj in ipairs(GetGamePool('CObject')) do
        if StoveSet[GetEntityModel(obj)] and #(pos - GetEntityCoords(obj)) < Config.InteractDistance + 0.6 then return 'home', 0 end
    end
    return nil
end

local function cook(recipe, where, ref)
    QBCore.Functions.TriggerCallback('bnd_cook:server:start', function(ok, seconds)
        if not ok then return QBCore.Functions.Notify(seconds or '요리를 시작할 수 없어요.', 'error') end
        busy = true
        local ped = PlayerPedId()
        TaskStartScenarioInPlace(ped, Config.Scenario, 0, true)
        local endAt = GetGameTimer() + seconds * 1000
        local cancelled = false
        while GetGameTimer() < endAt do
            local left = math.ceil((endAt - GetGameTimer()) / 1000)
            showPrompt(('%s 요리하는 중... %d초 · [X] 그만두기'):format(recipe.label, left))
            if IsControlJustReleased(0, Config.CancelKey) or IsPedDeadOrDying(ped, true) then cancelled = true break end
            Wait(0)
        end
        ClearPedTasks(ped)
        hidePrompt()
        busy = false
        if cancelled then
            TriggerServerEvent('bnd_cook:server:cancel')
            QBCore.Functions.Notify('요리를 그만뒀어요.', 'error')
        else
            TriggerServerEvent('bnd_cook:server:finish')
        end
    end, recipe.id, where, ref)
end

RegisterNetEvent('bnd_cook:client:pick', function(d)
    if busy or type(d) ~= 'table' then return end
    cook(d.recipe, d.where, d.ref)
end)

local function openMenu(where, ref)
    QBCore.Functions.TriggerCallback('bnd_cook:server:recipes', function(ok, list)
        if not ok then return QBCore.Functions.Notify(list or '요리할 수 없어요.', 'error') end
        if #list == 0 then return QBCore.Functions.Notify('아직 만들 수 있는 레시피가 없어요.', 'primary') end
        local menu = { { header = where == 'home' and '🍳 집에서 요리' or '🍔 주방', txt = '재료가 있으면 만들 수 있어요.', isMenuHeader = true } }
        for _, r in ipairs(list) do
            menu[#menu + 1] = {
                header = ('%s%s'):format(r.can and '' or '🔒 ', r.label),
                txt = ('%d초 · %s'):format(r.seconds, r.need ~= '' and r.need or '재료 없음'),
                disabled = not r.can,
                params = { event = 'bnd_cook:client:pick', args = { recipe = { id = r.id, label = r.label }, where = where, ref = ref } },
            }
        end
        exports['qb-menu']:openMenu(menu)
    end, where, ref)
end

--------------------------------------------------------------------------------
-- 조합 요리 창 (식당 작업대) · 재료 NPC
--------------------------------------------------------------------------------
local craftWhere, craftRef, uiOpen, npcNear = nil, nil, false, false

local function closeCraft()
    if not uiOpen then return end
    uiOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function craft(picks, where, ref)
    QBCore.Functions.TriggerCallback('bnd_cook:server:craftStart', function(ok, seconds)
        if not ok then return QBCore.Functions.Notify(seconds or '요리를 시작할 수 없어요.', 'error') end
        busy = true
        local ped = PlayerPedId()
        TaskStartScenarioInPlace(ped, Config.Scenario, 0, true)
        local endAt = GetGameTimer() + seconds * 1000
        local cancelled = false
        while GetGameTimer() < endAt do
            local left = math.ceil((endAt - GetGameTimer()) / 1000)
            showPrompt(('요리하는 중... %d초 · [X] 그만두기'):format(left))
            if IsControlJustReleased(0, Config.CancelKey) or IsPedDeadOrDying(ped, true) then cancelled = true break end
            Wait(0)
        end
        ClearPedTasks(ped)
        hidePrompt()
        busy = false
        if cancelled then
            TriggerServerEvent('bnd_cook:server:cancel')
            QBCore.Functions.Notify('요리를 그만뒀어요. 재료는 그대로예요.', 'error')
        else
            TriggerServerEvent('bnd_cook:server:craftFinish')
        end
    end, picks, where, ref)
end

local function openCraft(ref)
    QBCore.Functions.TriggerCallback('bnd_cook:server:ingredients', function(ok, list)
        if not ok then return QBCore.Functions.Notify(list or '작업대를 열 수 없어요.', 'error') end
        craftWhere, craftRef, uiOpen = 'restaurant', ref, true
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', pick = Config.PickCount or 3, items = list })
    end, ref)
end

RegisterNUICallback('close', function(_, cb) closeCraft() cb('ok') end)
RegisterNUICallback('craft', function(data, cb)
    cb('ok')
    local picks = type(data) == 'table' and data.picks or nil
    closeCraft()
    if type(picks) == 'table' then craft(picks, craftWhere, craftRef) end
end)

-- 재료 NPC 메뉴
local function openIngredientShop()
    local menu = { { header = '🥚 재료 상점', txt = '계란 · 양념 · 국물 · 치즈', isMenuHeader = true } }
    for _, it in ipairs(Config.IngredientShop.items) do
        menu[#menu + 1] = { header = ('%s 1개'):format(it.label), txt = ('%d원'):format(it.price),
            params = { event = 'bnd_cook:client:ingBuy', args = { item = it.item, n = 1 } } }
        menu[#menu + 1] = { header = ('%s 10개'):format(it.label), txt = ('%d원'):format(it.price * 10),
            params = { event = 'bnd_cook:client:ingBuy', args = { item = it.item, n = 10 } } }
    end
    exports['qb-menu']:openMenu(menu)
end
RegisterNetEvent('bnd_cook:client:ingBuy', function(a) TriggerServerEvent('bnd_cook:server:ingBuy', a.item, a.n) end)

CreateThread(function()
    local S = Config.IngredientShop
    if not S or not S.npc or not S.npc.pos then return end
    Wait(3000)
    local h = joaat(S.npc.model)
    RequestModel(h)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(50) end
    if not HasModelLoaded(h) then return print('[bnd_cook] 재료 NPC 모델을 불러오지 못했어요.') end
    local p = S.npc.pos
    local okz, gz = GetGroundZFor_3dCoord(p.x, p.y, p.z + 5.0, false)
    local ped = CreatePed(4, h, p.x, p.y, okz and gz or p.z, p.w, false, true)
    SetModelAsNoLongerNeeded(h)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    FreezeEntityPosition(ped, true)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_IMPATIENT', 0, true)

    local center = vector3(p.x, p.y, p.z)
    while true do
        local sleep = 500
        if not busy and not uiOpen then
            if #(GetEntityCoords(PlayerPedId()) - center) < 2.5 then
                sleep = 0
                npcNear = true
                showPrompt('[E] 재료 구매')
                if IsControlJustReleased(0, 38) then hidePrompt() openIngredientShop() end
            elseif npcNear then
                npcNear = false
                hidePrompt()
            end
        end
        Wait(sleep)
    end
end)

-- 자리 찾기는 0.3초마다 (물체 목록 훑기가 무거워서), [E] 확인은 매 프레임
local nearWhere, nearRef = nil, nil
CreateThread(function()
    while true do
        if not busy and LocalPlayer.state.isLoggedIn and not IsPedInAnyVehicle(PlayerPedId(), false) then
            nearWhere, nearRef = findStation(GetEntityCoords(PlayerPedId()))
        else
            nearWhere, nearRef = nil, nil
        end
        Wait(300)
    end
end)

CreateThread(function()
    while true do
        if nearWhere and not busy and not uiOpen then
            showPrompt('[E] 요리하기')
            if IsControlJustReleased(0, 38) then
                hidePrompt()
                if nearWhere == 'restaurant' then openCraft(nearRef) else openMenu(nearWhere, nearRef) end
            end
            Wait(0)
        else
            if prompt and not busy and not npcNear and not uiOpen then hidePrompt() end
            Wait(300)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    hidePrompt()
    for _, b in ipairs(Blips) do RemoveBlip(b) end
end)

--------------------------------------------------------------------------------
-- 완성 요리 효과 (수치는 여기서만 바꾸세요)
--   health : 체력 % (100 = 완전 회복, bnd_shop 붕대와 같은 규칙)
--   hunger / thirst : 배고픔 · 목마름 채우는 양
--   stress : 스트레스 감소량
--   speed : 이동속도 +% (SPEED_SECONDS 동안)
--------------------------------------------------------------------------------
local SPEED_SECONDS = 300

local Dishes = {
    isak_toast       = { health = 20, hunger = 60 },
    eternal_soup     = { health = 40, hunger = 100, thirst = 20 },
    hanjeong_seonjae = { stress = 10, hunger = 30 },
    yoajeong         = { stress = 10, hunger = 30 },
    jiro_ramen       = { speed = 10, hunger = 70, thirst = 20 },
    gorgonzola_pizza = { health = 20, hunger = 60 },
    golden_apple     = { health = 30, hunger = 60 },
    gwamegi          = { speed = 10, hunger = 60 },
    goldfish         = { health = 10, hunger = 40 },
    cheese_omelet    = { speed = 10, hunger = 50 },
    unagi_don        = { speed = 15, hunger = 75 },
    vongole_pasta    = { stress = 15, hunger = 60 },
    janchi_guksu     = { health = 20, hunger = 70, thirst = 40 },
    bomdong_bibimbap = { speed = 10, hunger = 60 },
    gao_tangsuyuk    = { hunger = 60, speed = 10 },
}

local function addNeed(kind, amount)
    local cur = tonumber(QBCore.Functions.GetPlayerData().metadata[kind]) or 0
    local event = kind == 'hunger' and 'consumables:server:addHunger' or 'consumables:server:addThirst'
    TriggerServerEvent(event, math.min(100, cur + amount))
end

local speedToken = 0
local function boostSpeed(pct)
    speedToken = speedToken + 1
    local my = speedToken
    local mult = 1.0 + pct / 100.0
    SetRunSprintMultiplierForPlayer(PlayerId(), mult)
    CreateThread(function()
        local untilAt = GetGameTimer() + SPEED_SECONDS * 1000
        while GetGameTimer() < untilAt and my == speedToken do
            SetPedMoveRateOverride(PlayerPedId(), mult)
            Wait(0)
        end
        if my == speedToken then
            SetRunSprintMultiplierForPlayer(PlayerId(), 1.0)
            SetPedMoveRateOverride(PlayerPedId(), 1.0)
        end
    end)
end

for id, fx in pairs(Dishes) do
    RegisterNetEvent('bnd_cook:client:eff:' .. id, function()
        if fx.hunger then addNeed('hunger', fx.hunger) end
        if fx.thirst then addNeed('thirst', fx.thirst) end
        if fx.health then
            local ped = PlayerPedId()
            local max = GetEntityMaxHealth(ped)
            local add = math.floor((max - 100) * (fx.health / 100))
            SetEntityHealth(ped, math.min(max, GetEntityHealth(ped) + add))
        end
        if fx.stress then TriggerServerEvent('hud:server:RelieveStress', fx.stress) end
        if fx.speed then
            boostSpeed(fx.speed)
            QBCore.Functions.Notify(('이동속도가 +%d%% 올랐어요. (%d분)'):format(fx.speed, SPEED_SECONDS // 60), 'success')
        end
    end)
end

-- 재료 상점 지도 표시 (NPC 모델이 안 불러와져도 지도에는 표시돼요)
CreateThread(function()
    local S = Config.IngredientShop
    if not S or not S.npc or not S.npc.pos or not S.blip then return end
    local p, b = S.npc.pos, S.blip
    local blip = AddBlipForCoord(p.x, p.y, p.z)
    SetBlipSprite(blip, b.sprite)
    SetBlipColour(blip, b.colour)
    SetBlipScale(blip, b.scale)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString(b.name)
    EndTextCommandSetBlipName(blip)
end)