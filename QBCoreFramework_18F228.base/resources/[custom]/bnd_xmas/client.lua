local QBCore = exports['qb-core']:GetCoreObject()

local Boxes, Props = {}, {}   -- Props[상자] = 물체 (내 화면에만 있어요)
local Near, Prompt, Busy = nil, false, false

local function setPrompt(on)
    if Prompt == on then return end
    Prompt = on
    if on then exports['qb-core']:DrawText('[E] 선물상자 열기', 'left') else exports['qb-core']:HideText() end
end
local function dropProp(id)
    if Props[id] and DoesEntityExist(Props[id]) then DeleteEntity(Props[id]) end
    Props[id] = nil
end

RegisterNetEvent('bnd_xmas:client:boxes', function(list)
    Boxes = type(list) == 'table' and list or {}
    for id in pairs(Props) do if not Boxes[id] then dropProp(id) end end
    if Near and not Boxes[Near] then Near = nil end
end)
RegisterNetEvent('bnd_xmas:client:remove', function(id)
    Boxes[id] = nil
    dropProp(id)
    if Near == id then Near = nil end
end)

CreateThread(function() Wait(3000) TriggerServerEvent('bnd_xmas:server:sync') end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() SetTimeout(3000, function() TriggerServerEvent('bnd_xmas:server:sync') end) end)

local function makeProp(b)
    local hash = joaat(b.model)
    if not IsModelInCdimage(hash) then hash = joaat(Config.ModelFallback) end
    RequestModel(hash)
    local t = GetGameTimer() + 3000
    while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(10) end
    if not HasModelLoaded(hash) or not Boxes[b.id] or Props[b.id] then return end
    local o = CreateObject(hash, b.x, b.y, b.z - 0.9, false, false, false)
    SetEntityHeading(o, (b.h or 0.0) + 0.0)
    PlaceObjectOnGroundProperly(o)
    FreezeEntityPosition(o, true)
    SetModelAsNoLongerNeeded(hash)
    Props[b.id] = o
end

local function canOpen(ped)
    return not Busy and not IsPedInAnyVehicle(ped, false) and not IsEntityDead(ped) and not IsNuiFocused() and not IsPauseMenuActive()
end

-- 가까운 상자 찾기 · 물체 만들고 지우기
CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local best, bd = nil, Config.OpenDistance or 1.8
        for id, b in pairs(Boxes) do
            local d = #(pos - vector3(b.x, b.y, b.z))
            if d < 70.0 and not Props[id] then makeProp(b)
            elseif d > 90.0 and Props[id] then dropProp(id) end
            if d <= bd then best, bd = id, d end
        end
        Near = best
        Wait(best and 150 or 500)
    end
end)

CreateThread(function()
    while true do
        local sleep = 400
        if next(Props) then
            local ped = PlayerPedId()
            if Config.Glow then
                sleep = 0
                for _, o in pairs(Props) do
                    local c = GetEntityCoords(o)
                    DrawLightWithRange(c.x, c.y, c.z + 0.6, 255, 190, 90, 2.5, 1.2)
                end
            end
            if Near and canOpen(ped) then
                sleep = 0
                setPrompt(true)
                if IsControlJustReleased(0, 38) then
                    setPrompt(false)
                    TriggerServerEvent('bnd_xmas:server:begin', Near)
                    Wait(700)
                end
            else
                setPrompt(false)
            end
        else
            setPrompt(false)
        end
        Wait(sleep)
    end
end)

RegisterNetEvent('bnd_xmas:client:open', function(id)
    if Busy then return end
    Busy = true
    SetTimeout((Config.OpenSeconds or 3) * 1000 + 3000, function() Busy = false end)   -- 혹시 진행바가 안 끝나도 풀려요
    QBCore.Functions.Progressbar('bnd_xmas_open', '선물상자 여는 중...', (Config.OpenSeconds or 3) * 1000, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
    }, { animDict = 'amb@prop_human_bum_bin@idle_b', anim = 'idle_d', flags = 1 }, {}, {}, function()
        Busy = false
        ClearPedTasks(PlayerPedId())
        TriggerServerEvent('bnd_xmas:server:finish', id)
    end, function()
        Busy = false
        ClearPedTasks(PlayerPedId())
    end)
end)

-- 관리자: 저장한 자리를 내 지도에 (/선물보기 로 켜고 끄기)
local PointBlips, Showing = {}, false
RegisterNetEvent('bnd_xmas:client:points', function(points, toggle)
    if toggle then Showing = not Showing end
    for _, b in ipairs(PointBlips) do RemoveBlip(b) end
    PointBlips = {}
    if not Showing then return end
    for _, p in ipairs(points or {}) do
        local b = AddBlipForCoord(p.x, p.y, p.z)
        SetBlipSprite(b, 1)
        SetBlipColour(b, 1)
        SetBlipScale(b, 0.6)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('선물 자리 (관리자)')
        EndTextCommandSetBlipName(b)
        PointBlips[#PointBlips + 1] = b
    end
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    for id in pairs(Props) do dropProp(id) end
    for _, b in ipairs(PointBlips) do RemoveBlip(b) end
    setPrompt(false)
end)
