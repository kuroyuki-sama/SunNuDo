local QBCore = exports['qb-core']:GetCoreObject()
local F = Config.Fishing
local busy = false
local shownPrompt = nil

local function notify(m, t) QBCore.Functions.Notify(m, t or 'primary') end

-- 안내 문구는 qb-core DrawText 로만 띄워요 (GTA 기본 폰트는 한글이 깨져요)
local function setPrompt(text)
    if text == shownPrompt then return end
    shownPrompt = text
    if text then exports['qb-core']:DrawText(text, 'left') else exports['qb-core']:HideText() end
end

local function loadModel(name)
    local h = joaat(name)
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

-- 지도 표시: 낚시 구역마다 '시민 직업 : 낚시'
CreateThread(function()
    for _, z in ipairs(F.Zones) do
        local b = AddBlipForCoord(z.x, z.y, z.z)
        SetBlipSprite(b, F.BlipSprite)
        SetBlipColour(b, F.BlipColour)
        SetBlipScale(b, 0.8)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString(F.BlipName)
        EndTextCommandSetBlipName(b)
    end
end)

-- 수산 시장 NPC (땅 높이에 맞춰 생성)
CreateThread(function()
    Wait(3000)
    local h = loadModel(F.NpcModel)
    if not h then return print('[bnd_work] 수산 시장 NPC 모델을 불러오지 못했어요.') end
    for _, s in ipairs(F.Shops) do
        RequestCollisionAtCoord(s.x, s.y, s.z)
        local t = GetGameTimer() + 3000
        local found, gz = false, s.z
        while GetGameTimer() < t and not found do
            found, gz = GetGroundZFor_3dCoord(s.x, s.y, s.z + 10.0, false)
            Wait(100)
        end
        local ped = CreatePed(4, h, s.x, s.y, gz, s.w, false, true)
        SetEntityCoordsNoOffset(ped, s.x, s.y, gz, false, false, false)
        SetEntityInvincible(ped, true)
        SetBlockingOfNonTemporaryEvents(ped, true)
        FreezeEntityPosition(ped, true)
        TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_IMPATIENT', 0, true)
    end
    SetModelAsNoLongerNeeded(h)
end)

-- 미니게임: 입질 전에 누르면 실패, 입질 후 스페이스바(22) 연타
local function minigame()
    local m = F.Minigame
    local waitMs = math.random(m.waitMin, m.waitMax) * 1000
    local t0 = GetGameTimer()
    setPrompt('입질을 기다리는 중...')
    while GetGameTimer() - t0 < waitMs do
        if IsControlJustReleased(0, 38) then
            notify('너무 일찍 챘어요!', 'error')
            return false
        end
        Wait(0)
    end

    local count, limit = 0, m.time * 1000
    setPrompt('입질! [E]를 연타하세요')
    t0 = GetGameTimer()
    while GetGameTimer() - t0 < limit do
        if IsControlJustReleased(0, 38) then count = count + 1 end
        if count >= m.need then return true end
        Wait(0)
    end
    return false
end
-- 낚시: 서버에서 낚싯대 · 구역 · 쿨타임 확인 → 미니게임 → 결과
-- 낚시 끝나고 떨어진 낚싯대 프롭을 찾아서 삭제
local function removeDroppedRod(ped)
    local pos = GetEntityCoords(ped)
    local hash = joaat('prop_fishing_rod_01')
    local obj = GetClosestObjectOfType(pos.x, pos.y, pos.z, 3.0, hash, false, false, false)
    local count = 0
    while obj ~= 0 and count < 5 do
        if DoesEntityExist(obj) then DeleteEntity(obj) end
        count = count + 1
        obj = GetClosestObjectOfType(pos.x, pos.y, pos.z, 3.0, hash, false, false, false)
    end
end

local function startFish(zi)
    if busy then return end
    busy = true
    QBCore.Functions.TriggerCallback('bnd_work:server:fishStart', function(ok, msg)
        if not ok then
            busy = false
            return notify(msg or '낚시할 수 없어요.', 'error')
        end
        local ped = PlayerPedId()
        TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_FISHING', 0, true)
        local success = minigame()
        setPrompt(nil)                              -- 낚시 완료 후 0.5초 뒤에 낚싯대 동작 정리
        ClearPedTasks(ped)
        Wait(500)
        removeDroppedRod(ped)
        TriggerServerEvent('bnd_work:server:fishCatch', success)
        Wait(F.Cooldown * 1000)
        busy = false
    end, zi)
end

-- 수산 시장 메뉴: 구매 / 판매 탭
local function openMain()
    exports['qb-menu']:openMenu({
        { header = '수산 시장', isMenuHeader = true },
        { header = '구매', txt = '낚싯대 · 물고기', params = { event = 'bnd_work:client:fishTab', args = { tab = 'buy' } } },
        { header = '판매', txt = '물고기 · 깨진 안경', params = { event = 'bnd_work:client:fishTab', args = { tab = 'sell' } } },
    })
end

local function openBuy()
    exports['qb-menu']:openMenu({
        { header = '← 뒤로', params = { event = 'bnd_work:client:fishTab', args = { tab = 'main' } } },
        { header = '낚싯대 구매', txt = ('%s원 · 한 개만 가질 수 있어요'):format(F.Prices.fishingrod),
          params = { event = 'bnd_work:client:fishBuy', args = { item = 'fishingrod' } } },
        { header = '물고기 1마리 구매', txt = ('%s원'):format(F.Prices.fish),
          params = { event = 'bnd_work:client:fishBuy', args = { item = 'fish' } } },
    })
end

local function openSell()
    exports['qb-menu']:openMenu({
        { header = '← 뒤로', params = { event = 'bnd_work:client:fishTab', args = { tab = 'main' } } },
        { header = '물고기 1마리 판매', txt = ('%s원'):format(F.Prices.fish),
          params = { event = 'bnd_work:client:fishSell', args = { item = 'fish', all = false } } },
        { header = '물고기 전부 판매', txt = '가지고 있는 물고기를 모두 팔아요',
          params = { event = 'bnd_work:client:fishSell', args = { item = 'fish', all = true } } },
        { header = '깨진 안경 1개 판매', txt = ('%s원'):format(F.Prices.namgung_glasses),
          params = { event = 'bnd_work:client:fishSell', args = { item = 'namgung_glasses', all = false } } },
        { header = '깨진 안경 전부 판매', txt = '가지고 있는 안경을 모두 팔아요',
          params = { event = 'bnd_work:client:fishSell', args = { item = 'namgung_glasses', all = true } } },
    })
end

RegisterNetEvent('bnd_work:client:fishTab', function(a)
    if a.tab == 'buy' then openBuy() elseif a.tab == 'sell' then openSell() else openMain() end
end)
RegisterNetEvent('bnd_work:client:fishBuy', function(a) TriggerServerEvent('bnd_work:server:fishBuy', a.item) end)
RegisterNetEvent('bnd_work:client:fishSell', function(a) TriggerServerEvent('bnd_work:server:fishSell', a.item, a.all) end)

-- 블롭 · 화살표 · E 키 처리
CreateThread(function()
    while true do
        local sleep = 500
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)

        for _, z in ipairs(F.Zones) do
            if #(pos - vector3(z.x, z.y, z.z)) < 60.0 then
                sleep = 0
                DrawMarker(25, z.x, z.y, z.z - 0.9, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                    3.0, 3.0, 1.0, 80, 170, 255, 140, false, true, 2, false, nil, nil, false)
                DrawMarker(0, z.x, z.y, z.z + 1.2, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0,
                    0.8, 0.8, 0.8, 80, 170, 255, 200, true, false, 2, false, nil, nil, false)   -- 떠 있는 화살표
            end
        end

        local want = nil
        if not busy then
            local zi = zoneAt(pos)
            if zi and not IsPedInAnyVehicle(ped, false) then
                sleep = 0
                want = '[E] 낚시하기'
                if IsControlJustReleased(0, 38) then startFish(zi) end
            end
            for _, s in ipairs(F.Shops) do
                if #(pos - vector3(s.x, s.y, s.z)) < 2.5 then
                    sleep = 0
                    want = '[E] 수산 시장'
                    if IsControlJustReleased(0, 38) then openMain() end
                end
            end
            setPrompt(want)
        end
        Wait(sleep)
    end
end)