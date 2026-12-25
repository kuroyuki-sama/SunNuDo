local QBCore = exports['qb-core']:GetCoreObject()

local Boxes, Props = {}, {}   -- Props[상자] = 물체 (내 화면에만 있어요)
local BoxTrees = {}           -- 상자 옆 작은 트리
local Trees, TreeProps = {}, {}   -- 관리자가 놓은 큰 트리
local Near, Prompt, Busy = nil, false, false

local function setPrompt(on)
    if Prompt == on then return end
    Prompt = on
    if on then exports['qb-core']:DrawText('[E] 선물상자 열기', 'left') else exports['qb-core']:HideText() end
end
local function dropProp(id)
    if Props[id] and DoesEntityExist(Props[id]) then DeleteEntity(Props[id]) end
    Props[id] = nil
    if BoxTrees[id] and DoesEntityExist(BoxTrees[id]) then DeleteEntity(BoxTrees[id]) end
    BoxTrees[id] = nil
end

-- 지도의 대략적인 범위 (상자를 열면 그 원도 사라져요)
local Areas = {}
local function dropArea(id)
    if Areas[id] then RemoveBlip(Areas[id]) Areas[id] = nil end
end
local function drawAreas()
    for id in pairs(Areas) do if not Boxes[id] or not Config.ShowArea then dropArea(id) end end
    if not Config.ShowArea then return end
    local pos = GetEntityCoords(PlayerPedId())
    local radius, show = Config.AreaRadius or 100.0, Config.AreaShowDistance or 150.0
    for id, b in pairs(Boxes) do
        if b.ax then
            local d = math.sqrt((pos.x - b.ax) ^ 2 + (pos.y - b.ay) ^ 2) - radius   -- 원 가장자리까지 (원 안이면 음수)
            if not Areas[id] and (show < 0 or d <= show) then
                local a = AddBlipForRadius(b.ax + 0.0, b.ay + 0.0, b.z + 0.0, radius + 0.0)
                SetBlipColour(a, Config.AreaColor or 1)
                SetBlipAlpha(a, Config.AreaAlpha or 90)
                Areas[id] = a
            elseif Areas[id] and show >= 0 and d > show + 20.0 then   -- 경계에서 깜빡이지 않게 20m 더 멀어지면 꺼요
                dropArea(id)
            end
        end
    end
end
CreateThread(function() while true do Wait(1000) drawAreas() end end)

RegisterNetEvent('bnd_xmas:client:boxes', function(list)
    Boxes = type(list) == 'table' and list or {}
    for id in pairs(Props) do if not Boxes[id] then dropProp(id) end end
    if Near and not Boxes[Near] then Near = nil end
    drawAreas()
end)
RegisterNetEvent('bnd_xmas:client:remove', function(id)
    Boxes[id] = nil
    dropProp(id)
    dropArea(id)
    if Near == id then Near = nil end
end)

CreateThread(function() Wait(3000) TriggerServerEvent('bnd_xmas:server:sync') end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() SetTimeout(3000, function() TriggerServerEvent('bnd_xmas:server:sync') end) end)

local function loadModel(name)
    local hash = joaat(name)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local t = GetGameTimer() + 3000
    while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(10) end
    return HasModelLoaded(hash) and hash or nil
end

-- 상자 옆 작은 트리: 앞 → 뒤 → 옆 순서로 벽이 없는 쪽에
local function makeBoxTree(b)
    if not Config.BoxTree then return end
    local hash = loadModel(Config.BoxTreeModel)
    if not hash or not Props[b.id] or BoxTrees[b.id] then return end
    local lo, hi = GetModelDimensions(hash)
    local radius = math.max(hi.x - lo.x, hi.y - lo.y) / 2
    local dist = math.min(2.5, radius + 0.45)
    for _, turn in ipairs({ 0.0, 180.0, 90.0, 270.0 }) do
        local r = math.rad((b.h or 0.0) + turn)
        local dx, dy = -math.sin(r), math.cos(r)
        local far = dist + radius * 0.7
        local ray = StartExpensiveSynchronousShapeTestLosProbe(b.x, b.y, b.z, b.x + dx * far, b.y + dy * far, b.z, 1 | 16, Props[b.id], 4)
        local _, hit = GetShapeTestResult(ray)
        local x, y = b.x + dx * dist, b.y + dy * dist
        local found, gz = GetGroundZFor_3dCoord(x, y, b.z + 0.5, false)
        if hit ~= 1 and hit ~= true and found and math.abs(gz - (b.z - 1.0)) < 0.6 then
            local o = CreateObject(hash, x, y, gz, false, false, false)
            SetEntityHeading(o, (b.h or 0.0) + 0.0)
            PlaceObjectOnGroundProperly(o)
            FreezeEntityPosition(o, true)
            SetEntityCollision(o, false, false)   -- 상자를 여는 데 걸리지 않게
            BoxTrees[b.id] = o
            break
        end
    end
    SetModelAsNoLongerNeeded(hash)
end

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
    makeBoxTree(b)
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

-- 큰 트리 (관리자가 /트리추가 로 놓은 자리 · 이벤트 중에만)
local function dropTrees()
    for _, o in pairs(TreeProps) do if DoesEntityExist(o) then DeleteEntity(o) end end
    TreeProps = {}
end
RegisterNetEvent('bnd_xmas:client:trees', function(list)
    dropTrees()
    Trees = type(list) == 'table' and list or {}
end)
CreateThread(function()
    while true do
        local pos, list = GetEntityCoords(PlayerPedId()), Trees
        for i, t in ipairs(list) do
            local d = #(pos - vector3(t.x, t.y, t.z))
            if d < 200.0 and not TreeProps[i] then
                local hash = loadModel(Config.BigTreeModel)
                if hash and Trees == list and not TreeProps[i] then   -- 불러오는 사이 목록이 바뀌었으면 다음에
                    local o = CreateObject(hash, t.x, t.y, t.z - 1.0, false, false, false)
                    SetEntityHeading(o, (t.h or 0.0) + 0.0)
                    PlaceObjectOnGroundProperly(o)
                    FreezeEntityPosition(o, true)
                    SetEntityLodDist(o, 300)
                    SetModelAsNoLongerNeeded(hash)
                    TreeProps[i] = o
                end
            elseif d > 240.0 and TreeProps[i] then
                if DoesEntityExist(TreeProps[i]) then DeleteEntity(TreeProps[i]) end
                TreeProps[i] = nil
            end
        end
        Wait(1000)
    end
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
    dropTrees()
    for id in pairs(Areas) do dropArea(id) end
    for _, b in ipairs(PointBlips) do RemoveBlip(b) end
    setPrompt(false)
end)
