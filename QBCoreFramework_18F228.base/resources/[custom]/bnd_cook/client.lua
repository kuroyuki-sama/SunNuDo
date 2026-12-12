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
        if nearWhere and not busy then
            showPrompt('[E] 요리하기')
            if IsControlJustReleased(0, 38) then hidePrompt() openMenu(nearWhere, nearRef) end
            Wait(0)
        else
            if prompt and not busy then hidePrompt() end
            Wait(300)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    hidePrompt()
    for _, b in ipairs(Blips) do RemoveBlip(b) end
end)
