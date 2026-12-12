local QBCore = exports['qb-core']:GetCoreObject()
local F = Config.Fishing
local busy = false
local rodProps = {}
local shopPeds = {}
local shownPrompt = nil

local function notify(m, t) QBCore.Functions.Notify(m, t or 'primary') end

local function setPrompt(text)
    if text == shownPrompt then return end
    shownPrompt = text
    if text then exports['qb-core']:DrawText(text, 'left') else exports['qb-core']:HideText() end
end

local function loadModelHash(name, fallback)
    local h = joaat(name)
    if not IsModelValid(h) and fallback then h = joaat(fallback) end
    RequestModel(h)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(50) end
    return HasModelLoaded(h) and h or nil
end

local function zoneAt(pos)
    for i, z in ipairs(F.Zones) do
        if #(pos - vector3(z.x, z.y, z.z)) <= F.ZoneRadius then return i end
    end
    return nil
end

local function hud(text)
    SetTextFont(4)
    SetTextScale(0.0, 0.6)
    SetTextColour(255, 255, 255, 255)
    SetTextOutline()
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(0.5, 0.85)
end

-- 낚싯대 프롭 (구역마다 1개, 이 클라이언트에만 보여요)
CreateThread(function()
    Wait(3000)
    local h = loadModelHash(F.RodModel, F.RodFallback)
    if not h then return print('[bnd_work] 낚싯대 프롭을 불러오지 못했어요.') end
    for i, z in ipairs(F.Zones) do
        local o = CreateObject(h, z.x, z.y, z.z, false, false, false)
        SetEntityHeading(o, z.w)
        FreezeEntityPosition(o, true)
        rodProps[i] = o
    end
    SetModelAsNoLongerNeeded(h)
end)

-- 수산 시장 NPC
CreateThread(function()
    Wait(3000)
    local h = loadModelHash(F.NpcModel)
    if not h then return end
    for i, s in ipairs(F.Shops) do
        local ped = CreatePed(4, h, s.x, s.y, s.z, s.w, false, true)
        SetEntityInvincible(ped, true)
        SetBlockingOfNonTemporaryEvents(ped, true)
        FreezeEntityPosition(ped, true)
        TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_IMPATIENT', 0, true)
        shopPeds[i] = ped
    end
    SetModelAsNoLongerNeeded(h)
end)

-- 미니게임: 입질 전에 누르면 실패, 입질 후 스페이스바(22번) 연타
local function minigame()
    local m = F.Minigame
    local waitMs = math.random(m.waitMin, m.waitMax) * 1000
    local t0 = GetGameTimer()
    while GetGameTimer() - t0 < waitMs do
        if IsControlJustReleased(0, 22) then
            notify('너무 일찍 챘어요!', 'error')
            return false
        end
        hud('입질을 기다리는 중...')
        Wait(0)
    end
    local count = 0
    local limit = m.time * 1000
    t0 = GetGameTimer()
    while GetGameTimer() - t0 < limit do
        if IsControlJustReleased(0, 22) then count = count + 1 end
        if count >= m.need then return true end
        hud(('입질! 스페이스 연타 %d/%d · %.1f초'):format(count, m.need, (limit - (GetGameTimer() - t0)) / 1000))
        Wait(0)
    end
    return false
end

local function startFish(zi)
    if busy then return end
    if not QBCore.Functions.HasItem('fishingrod') then
        return notify('낚싯대가 있어야 낚시를 할 수 있어요.', 'error')
    end
    busy = true
    local ped = PlayerPedId()
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_FISHING', 0, true)
    CreateThread(function()
        local ok = minigame()
        ClearPedTasks(ped)
        TriggerServerEvent('bnd_work:server:fishCatch', zi, ok)
        Wait(F.Cooldown * 1000)
        busy = false
    end)
end

-- 수산 시장 메뉴
local function openShop()
    exports['qb-menu']:openMenu({
        { header = '수산 시장', isMenuHeader = true },
        { header = '낚싯대 구매', txt = ('%s원 · 한 개만 가질 수 있어요'):format(F.Prices.fishingrod),
          params = { event = 'bnd_work:client:fishBuy', args = { item = 'fishingrod' } } },
        { header = '물고기 구매', txt = ('%s원 · 1마리'):format(F.Prices.fish),
          params = { event = 'bnd_work:client:fishBuy', args = { item = 'fish' } } },
        { header = '물고기 전부 팔기', txt = ('1마리 %s원'):format(F.Prices.fish),
          params = { event = 'bnd_work:client:fishSell', args = { item = 'fish' } } },
        { header = '깨진 안경 팔기', txt = ('1개 %s원 · 있는 만큼 전부'):format(F.Prices.namgung_glasses),
          params = { event = 'bnd_work:client:fishSell', args = { item = 'namgung_glasses' } } },
    })
end

RegisterNetEvent('bnd_work:client:fishBuy', function(a) TriggerServerEvent('bnd_work:server:fishBuy', a.item) end)
RegisterNetEvent('bnd_work:client:fishSell', function(a) TriggerServerEvent('bnd_work:server:fishSell', a.item) end)

-- 블롭 · 낚시 · NPC 상호작용
CreateThread(function()
    while true do
        local sleep = 500
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local want = nil

        for _, z in ipairs(F.Zones) do
            if #(pos - vector3(z.x, z.y, z.z)) < 60.0 then
                sleep = 0
                DrawMarker(25, z.x, z.y, z.z - 0.9, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                    3.0, 3.0, 1.0, 80, 170, 255, 140, false, true, 2, false, nil, nil, false)
            end
        end

        local zi = zoneAt(pos)
        if zi and not busy and not IsPedInAnyVehicle(ped, false) then
            sleep = 0
            want = '[E] 낚시하기'
            if IsControlJustReleased(0, 38) then startFish(zi) end
        end

        for _, s in ipairs(F.Shops) do
            local d = #(pos - vector3(s.x, s.y, s.z))
            if d < 2.5 then
                sleep = 0
                want = '[E] 수산 시장'
                if IsControlJustReleased(0, 38) then openShop() end
            end
        end

        setPrompt(want)
        Wait(sleep)
    end
end)