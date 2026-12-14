local QBCore = exports['qb-core']:GetCoreObject()

local active = false     -- 시작 화면이 떠 있는지
local data = nil         -- 서버에서 받은 캐릭터 목록 · 장면
local charPed, bottle, cam, shot = nil, nil, nil, nil
local showToken = 0

--------------------------------------------------------------------------------
-- 도우미
--------------------------------------------------------------------------------
local function loadModel(m)
    if type(m) == 'string' then m = GetHashKey(m) end
    if not IsModelInCdimage(m) then return nil end
    RequestModel(m)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(m) and GetGameTimer() < t do Wait(10) end
    return HasModelLoaded(m) and m or nil
end

local function loadDict(d)
    RequestAnimDict(d)
    local t = GetGameTimer() + 3000
    while not HasAnimDictLoaded(d) and GetGameTimer() < t do Wait(10) end
end

local function groundAt(x, y, z)
    RequestCollisionAtCoord(x, y, z)
    local t = GetGameTimer() + 3000
    while GetGameTimer() < t do
        local ok, gz = GetGroundZFor_3dCoord(x, y, z + 2.0, false)
        if ok and gz > z - 6.0 then return gz end
        Wait(50)
    end
    return z
end

local function street(pos)
    if not pos then return '' end
    local s1, s2 = GetStreetNameAtCoord(pos.x, pos.y, pos.z)
    local name = GetStreetNameFromHashKey(s1)
    if s2 and s2 ~= 0 then name = name .. ' / ' .. GetStreetNameFromHashKey(s2) end
    return name
end

local function dropShot()
    if shot then UnregisterPedheadshot(shot) shot = nil end
end

local function clearPed()
    dropShot()
    if charPed and DoesEntityExist(charPed) then DeleteEntity(charPed) end
    if bottle and DoesEntityExist(bottle) then DeleteEntity(bottle) end
    charPed, bottle = nil, nil
end

local function forward(h)
    local r = math.rad(h)
    return -math.sin(r), math.cos(r)
end

--------------------------------------------------------------------------------
-- 카메라
--------------------------------------------------------------------------------
local function killCam()
    if cam then
        RenderScriptCams(false, false, 0, true, true)
        DestroyCam(cam, false)
        cam = nil
    end
end

local function sceneCam()
    local s = data.scene
    local fx, fy = forward(s.w)
    local rx, ry = fy, -fx -- 오른쪽
    local gz = groundAt(s.x, s.y, s.z)
    killCam()
    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(cam, s.x - fx * 2.6 + rx * 0.9, s.y - fy * 2.6 + ry * 0.9, gz + 1.15)
    PointCamAtCoord(cam, s.x + fx * 8.0 - rx * 0.6, s.y + fy * 8.0 - ry * 0.6, gz + 0.2)
    SetCamFov(cam, 45.0)
    SetCamUseShallowDofMode(cam, true)
    SetCamNearDof(cam, 0.4)
    SetCamFarDof(cam, 4.0)
    SetCamDofStrength(cam, 0.8)
    SetCamActive(cam, true)
    RenderScriptCams(true, false, 0, true, true)
    return gz
end

local function spawnSelectCam()
    local c = data.spawnCam
    killCam()
    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(cam, c.pos.x, c.pos.y, c.pos.z)
    SetCamRot(cam, c.rot.x, c.rot.y, c.rot.z, 2)
    SetCamFov(cam, 50.0)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 900, true, true)
end

--------------------------------------------------------------------------------
-- 캐릭터 보여 주기 (옥상에 앉아 있는 모습)
--------------------------------------------------------------------------------
local function showChar(index)
    showToken = showToken + 1
    local token = showToken
    clearPed()
    local c = data.chars[index]
    local s = data.scene
    local gz = groundAt(s.x, s.y, s.z)
    local model, skin = nil, nil
    if c then
        local p = promise.new()
        QBCore.Functions.TriggerCallback('bnd_start:server:skin', function(r) p:resolve(r) end, c.citizenid)
        local r = Citizen.Await(p)
        if token ~= showToken then return end
        if r and r.model then
            model = tonumber(r.model) or GetHashKey(tostring(r.model))
            local ok, t = pcall(json.decode, r.skin or '')
            skin = ok and t or nil
        end
        if not model then model = (c.gender == 1) and 'mp_f_freemode_01' or 'mp_m_freemode_01' end
    else
        model = 'mp_m_freemode_01'
    end
    local hash = loadModel(model) or loadModel('mp_m_freemode_01')
    if token ~= showToken then return end
    charPed = CreatePed(2, hash, s.x, s.y, gz, s.w, false, true)
    SetModelAsNoLongerNeeded(hash)
    SetPedComponentVariation(charPed, 0, 0, 0, 2)
    FreezeEntityPosition(charPed, true)
    SetEntityInvincible(charPed, true)
    SetBlockingOfNonTemporaryEvents(charPed, true)
    if skin then TriggerEvent('qb-clothing:client:loadPlayerClothing', skin, charPed) end
    if not c then
        -- 새 캐릭터 자리: 검은 후드 실루엣
        SetPedComponentVariation(charPed, 11, 7, 0, 2)  -- 후드
        SetPedComponentVariation(charPed, 4, 7, 0, 2)
        SetPedComponentVariation(charPed, 3, 0, 0, 2)
        SetPedPropIndex(charPed, 0, 14, 0, true)
        SetEntityAlpha(charPed, 200, false)
    end
    local female = GetEntityModel(charPed) == GetHashKey('mp_f_freemode_01')
    local dict = female and 'amb@world_human_picnic@female@base' or 'amb@world_human_picnic@male@base'
    loadDict(dict)
    TaskPlayAnim(charPed, dict, 'base', 8.0, 8.0, -1, 1, 0, false, false, false)
    -- 옆에 술병
    local fx, fy = forward(s.w)
    local rx, ry = fy, -fx
    local bm = loadModel('prop_cs_beer_bot_01')
    if bm then
        bottle = CreateObject(bm, s.x + rx * 0.45 + fx * 0.15, s.y + ry * 0.45 + fy * 0.15, gz, false, false, false)
        PlaceObjectOnGroundProperly(bottle)
        FreezeEntityPosition(bottle, true)
        SetModelAsNoLongerNeeded(bm)
    end
    -- 신분증 사진
    if c then
        Wait(600)
        if token ~= showToken then return end
        local h = RegisterPedheadshot(charPed)
        local t = GetGameTimer() + 2500
        while not (IsPedheadshotReady(h) and IsPedheadshotValid(h)) and GetGameTimer() < t do Wait(50) end
        if token ~= showToken then UnregisterPedheadshot(h) return end
        if IsPedheadshotReady(h) and IsPedheadshotValid(h) then
            shot = h
            local txd = GetPedheadshotTxdString(h)
            SendNUIMessage({ action = 'photo', index = index, photo = ('https://nui-img/%s/%s'):format(txd, txd) })
        else
            UnregisterPedheadshot(h)
        end
    end
end

--------------------------------------------------------------------------------
-- 시작 화면 열기 / 닫기
--------------------------------------------------------------------------------
local function fetch()
    local p = promise.new()
    QBCore.Functions.TriggerCallback('bnd_start:server:chars', function(r) p:resolve(r) end)
    return Citizen.Await(p)
end

-- 내 진짜 캐릭터는 카메라 뒤 바닥에 숨겨 둬요 (공중에 두면 떨어져서 다칠 수 있어요)
local hidePos = nil

local function keepHidden()
    local ped = PlayerPedId()
    if hidePos and #(GetEntityCoords(ped) - hidePos) > 2.0 then
        SetEntityCoordsNoOffset(ped, hidePos.x, hidePos.y, hidePos.z, false, false, false)
    end
    FreezeEntityPosition(ped, true)
    SetEntityVisible(ped, false, false)
    SetEntityInvincible(ped, true)
    SetPlayerInvincible(PlayerId(), true)
    SetEntityCollision(ped, false, false)
end

local function hidePlayer()
    local s = data.scene
    local fx, fy = forward(s.w)
    local hx, hy = s.x - fx * 7.0, s.y - fy * 7.0
    local gz = groundAt(hx, hy, s.z)
    hidePos = vector3(hx, hy, gz + 1.0)
    local ped = PlayerPedId()
    if IsEntityDead(ped) then
        NetworkResurrectLocalPlayer(hidePos.x, hidePos.y, hidePos.z, s.w, true, false)
        ped = PlayerPedId()
    end
    SetEntityCoordsNoOffset(ped, hidePos.x, hidePos.y, hidePos.z, false, false, false)
    keepHidden()
end

local function openStart()
    if active then return end
    active = true
    DoScreenFadeOut(0)
    data = fetch()
    if not data then active = false DoScreenFadeIn(500) return end
    for _, c in ipairs(data.chars) do c.street = street(c.pos) end
    hidePlayer()
    ShutdownLoadingScreen()
    ShutdownLoadingScreenNui()
    DisplayRadar(false)
    sceneCam()
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', chars = data.chars, max = data.max, spawns = data.spawns,
        texts = { server = Config.ServerName, card = Config.CardTitle, mayor = Config.Mayor, lastMax = Config.LastNameMax, firstMax = Config.FirstNameMax },
        newDefault = Config.NewDefaultSpawn })
    showChar(1)
    Wait(300)
    DoScreenFadeIn(1200)
end

local function closeStart()
    active = false
    showToken = showToken + 1
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    clearPed()
    killCam()
    ClearOverrideWeather()
    DisplayRadar(true)
end

-- 시작 화면이 떠 있는 동안: 밤 · 맑음 · 화면 흐림 유지
CreateThread(function()
    while true do
        if active then
            keepHidden()
            NetworkOverrideClockTime(Config.SceneHour, Config.SceneMinute, 0)
            SetWeatherTypeNowPersist('CLEAR')
            SetUseHiDof()
            HideHudAndRadarThisFrame()
            Wait(0)
        else
            Wait(500)
        end
    end
end)

-- 처음 접속했을 때
CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(100) end
    Wait(500)
    TriggerEvent('qb-weathersync:client:DisableSync')
    openStart()
end)

-- /logout (QBCore 기본 명령) 하면 다시 시작 화면
RegisterNetEvent('qb-multicharacter:client:chooseChar', function()
    TriggerEvent('qb-weathersync:client:DisableSync')
    openStart()
end)

RegisterNetEvent('bnd_start:client:refresh', function()
    if not active then return end
    data = fetch()
    for _, c in ipairs(data.chars) do c.street = street(c.pos) end
    SendNUIMessage({ action = 'chars', chars = data.chars })
    sceneCam()
    showChar(1)
end)

RegisterNetEvent('bnd_start:client:error', function(msg, kind)
    if active then SendNUIMessage({ action = 'toast', text = msg, kind = kind })
    else QBCore.Functions.Notify(msg, kind) end
end)

--------------------------------------------------------------------------------
-- 화면 → 게임
--------------------------------------------------------------------------------
RegisterNUICallback('select', function(d, cb)
    cb('ok')
    if active and data then
        if not cam or d.reset then sceneCam() end
        showChar(tonumber(d.index) or 1)
    end
end)

RegisterNUICallback('spawnView', function(_, cb)
    cb('ok')
    if active then spawnSelectCam() end
end)

RegisterNUICallback('backToCard', function(_, cb)
    cb('ok')
    if active then sceneCam() end
end)

RegisterNUICallback('play', function(d, cb)
    cb('ok')
    TriggerServerEvent('bnd_start:server:play', d.citizenid, d.spawn)
end)

RegisterNUICallback('create', function(d, cb)
    cb('ok')
    TriggerServerEvent('bnd_start:server:create', d.data, d.spawn)
end)

RegisterNUICallback('delete', function(d, cb)
    cb('ok')
    TriggerServerEvent('bnd_start:server:delete', d.citizenid)
end)

RegisterNUICallback('quit', function(_, cb)
    cb('ok')
    TriggerServerEvent('bnd_start:server:quit')
end)

--------------------------------------------------------------------------------
-- 게임 시작 (스폰)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_start:client:spawn', function(pos, isNew)
    DoScreenFadeOut(600)
    while not IsScreenFadedOut() do Wait(10) end
    closeStart()
    local ped = PlayerPedId()
    -- 바닥으로 꺼지지 않게: 얼린 채로 옮기고 → 주변 바닥이 다 불러와질 때까지 기다리고 → 진짜 바닥 높이에 세운 다음 풀어요
    FreezeEntityPosition(ped, true)
    SetEntityCoordsNoOffset(ped, pos.x, pos.y, pos.z + 1.0, false, false, false)
    if pos.w then SetEntityHeading(ped, pos.w) end
    local t = GetGameTimer() + 8000
    while GetGameTimer() < t do
        RequestCollisionAtCoord(pos.x, pos.y, pos.z)
        if HasCollisionLoadedAroundEntity(ped) then break end
        Wait(20)
    end
    local gz = groundAt(pos.x, pos.y, pos.z)
    pos = vector4(pos.x, pos.y, gz, pos.w or 0.0)
    SetEntityCoordsNoOffset(ped, pos.x, pos.y, pos.z + 0.05, false, false, false)
    hidePos = nil
    if IsEntityDead(ped) or GetEntityHealth(ped) < 150 then
        NetworkResurrectLocalPlayer(pos.x, pos.y, pos.z, pos.w or 0.0, true, false)
        ped = PlayerPedId()
    end
    SetEntityCollision(ped, true, true)
    FreezeEntityPosition(ped, false)
    SetEntityVisible(ped, true, false)
    SetEntityInvincible(ped, false)
    SetPlayerInvincible(PlayerId(), false)
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    ClearPedBloodDamage(ped)
    TriggerServerEvent('QBCore:Server:OnPlayerLoaded')
    TriggerEvent('QBCore:Client:OnPlayerLoaded')
    TriggerServerEvent('qb-houses:server:SetInsideMeta', 0, false)
    TriggerServerEvent('qb-apartments:server:SetInsideMeta', 0, 0, false)
    TriggerEvent('qb-weathersync:client:EnableSync')
    Wait(500)
    -- 그래도 바닥 아래로 떨어졌으면 다시 올려요
    ped = PlayerPedId()
    if GetEntityCoords(ped).z < pos.z - 2.0 then
        SetEntityCoordsNoOffset(ped, pos.x, pos.y, pos.z + 0.5, false, false, false)
    end
    -- GTA 캐릭터 바꾸기처럼: 하늘 위 화면에서 시작해서 내 캐릭터로 내려와요
    local switched = false
    if Config.SwitchEffect and not IsPlayerSwitchInProgress() then
        ped = PlayerPedId()
        SwitchOutPlayer(ped, 0, Config.SwitchType or 1)
        local st = GetGameTimer() + 8000
        while GetPlayerSwitchState() ~= 5 and GetGameTimer() < st do Wait(0) HideHudAndRadarThisFrame() end
        switched = IsPlayerSwitchInProgress()
    end
    DoScreenFadeIn(1000)
    if switched then
        Wait(600)
        SwitchInPlayer(PlayerPedId())
        local st = GetGameTimer() + 12000
        while IsPlayerSwitchInProgress() and GetGameTimer() < st do Wait(0) HideHudAndRadarThisFrame() end
    end
    CreateThread(function()
        local until_ = GetGameTimer() + 5000
        while GetGameTimer() < until_ do
            local p = PlayerPedId()
            if GetEntityCoords(p).z < pos.z - 3.0 then SetEntityCoordsNoOffset(p, pos.x, pos.y, pos.z + 0.5, false, false, false) end
            Wait(200)
        end
    end)
    if isNew then
        -- 선누도 커스터마이징 (없으면 예전 qb-clothing 창)
        if GetResourceState('bnd_creator') == 'started' then TriggerEvent('bnd_creator:client:open', true)
        else TriggerEvent('qb-clothes:client:CreateFirstCharacter') end
    end
end)

--------------------------------------------------------------------------------
-- 관리자: 장면 저장
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_start:client:grab', function(kind)
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    if kind == 'scene' then
        TriggerServerEvent('bnd_start:server:setScene', 'scene', { x = c.x, y = c.y, z = c.z, w = GetEntityHeading(ped) })
    elseif kind == 'spawncam' then
        local p, r = GetGameplayCamCoord(), GetGameplayCamRot(2)
        TriggerServerEvent('bnd_start:server:setScene', 'spawncam', { pos = { x = p.x, y = p.y, z = p.z }, rot = { x = r.x, y = r.y, z = r.z } })
    else
        local line = ('coords = vector4(%.2f, %.2f, %.2f, %.1f)'):format(c.x, c.y, c.z, GetEntityHeading(ped))
        print(line)
        QBCore.Functions.Notify('F8 콘솔에 좌표를 적어 뒀어요: ' .. line, 'primary', 10000)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if active then
        SetNuiFocus(false, false)
        clearPed()
        killCam()
    end
end)

--------------------------------------------------------------------------------
-- ESC 메뉴
--------------------------------------------------------------------------------
local pauseOpen = false
local pauseShot = nil

local function pauseCam()
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    local h = GetEntityHeading(ped)
    local fx, fy = forward(h)
    local rx, ry = fy, -fx
    killCam()
    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(cam, c.x + fx * 2.3 + rx * 0.3, c.y + fy * 2.3 + ry * 0.3, c.z + 0.45)
    PointCamAtCoord(cam, c.x + rx * 0.75, c.y + ry * 0.75, c.z + 0.25)
    SetCamFov(cam, 42.0)
    SetCamUseShallowDofMode(cam, true)
    SetCamNearDof(cam, 0.5)
    SetCamFarDof(cam, 3.2)
    SetCamDofStrength(cam, 1.0)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 500, true, true)
end

local function closePause(instant)
    if not pauseOpen then return end
    pauseOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    if cam then RenderScriptCams(false, not instant, 400, true, true) DestroyCam(cam, false) cam = nil end
    if pauseShot then UnregisterPedheadshot(pauseShot) pauseShot = nil end
end

local function openPause()
    if pauseOpen or active or IsPauseMenuActive() then return end
    local pd = QBCore.Functions.GetPlayerData()
    if not pd or not pd.citizenid then return end
    pauseOpen = true
    local p = promise.new()
    QBCore.Functions.TriggerCallback('bnd_start:server:me', function(r) p:resolve(r) end)
    local me = Citizen.Await(p)
    if not pauseOpen then return end
    pauseCam()
    SetNuiFocus(true, true)
    local emotes = {}
    for i, e in ipairs(Config.Emotes) do emotes[i] = { label = e.label, icon = e.icon } end
    SendNUIMessage({ action = 'pause', me = me, emotes = emotes, keys = Config.KeyGuide,
        texts = { server = Config.ServerName, card = Config.CardTitle, mayor = Config.Mayor } })
    local ped = PlayerPedId()
    local h = RegisterPedheadshot(ped)
    local t = GetGameTimer() + 2500
    while not (IsPedheadshotReady(h) and IsPedheadshotValid(h)) and GetGameTimer() < t do Wait(50) end
    if pauseOpen and IsPedheadshotReady(h) and IsPedheadshotValid(h) then
        pauseShot = h
        local txd = GetPedheadshotTxdString(h)
        SendNUIMessage({ action = 'photo', index = 0, photo = ('https://nui-img/%s/%s'):format(txd, txd) })
    else
        UnregisterPedheadshot(h)
    end
end

-- ESC / P 를 누르면 GTA 메뉴 대신 이 메뉴
local lastFocus = 0
CreateThread(function()
    while true do
        if Config.PauseMenu and not active and LocalPlayer.state.isLoggedIn then
            DisableControlAction(0, 200, true) -- ESC
            DisableControlAction(0, 199, true) -- P
            -- 휴대폰 같은 다른 화면을 ESC 로 닫은 직후에는 열지 않기
            if IsNuiFocused() or pauseOpen or IsPauseMenuActive() then lastFocus = GetGameTimer() end
            if GetGameTimer() - lastFocus > 400
                and (IsDisabledControlJustReleased(0, 200) or IsDisabledControlJustReleased(0, 199)) then
                CreateThread(openPause)
            end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

RegisterNUICallback('pauseClose', function(_, cb)
    cb('ok')
    closePause()
end)

RegisterNUICallback('emote', function(d, cb)
    cb('ok')
    closePause()
    local ped = PlayerPedId()
    local e = Config.Emotes[tonumber(d.index) or 0]
    if d.cancel or not e then ClearPedTasks(ped) return end
    if IsPedInAnyVehicle(ped, false) then QBCore.Functions.Notify('차 안에서는 할 수 없어요.', 'error') return end
    ClearPedTasks(ped)
    if e.scenario then
        TaskStartScenarioInPlace(ped, e.scenario, 0, true)
    else
        loadDict(e.dict)
        TaskPlayAnim(ped, e.dict, e.anim, 3.0, 3.0, -1, e.flag or 1, 0, false, false, false)
    end
    QBCore.Functions.Notify('X 키를 누르면 동작을 멈춰요.', 'primary', 3000)
end)

-- 전체 지도 바로 열기
RegisterCommand('bnd_fullmap', function()
    if active or pauseOpen or IsPauseMenuActive() or IsNuiFocused() then return end
    if not LocalPlayer.state.isLoggedIn then return end
    -- 일시정지 메뉴를 열고 바로 지도 안으로 들어가서 전체 화면 지도로 보여 줘요
    ActivateFrontendMenu(GetHashKey('FE_MENU_VERSION_MP_PAUSE'), false, -1)
    local t = GetGameTimer() + 2500
    while (not IsPauseMenuActive() or not IsFrontendReadyForControl()) and GetGameTimer() < t do Wait(0) end
    Wait(100)
    PauseMenuceptionGoDeeper(0)            -- 지도 탭 안으로 (오른쪽 장소 목록이 보이는 큰 지도)
    -- G 를 한 번 더 누르거나 ESC 를 한 번만 눌러도 바로 닫혀요 (원래는 ESC 를 두 번)
    Wait(250)
    while IsPauseMenuActive() do
        local function hit(c)
            return IsDisabledControlJustPressed(0, c) or IsControlJustPressed(0, c) or IsDisabledControlJustPressed(2, c) or IsControlJustPressed(2, c)
        end
        if hit(47) or hit(200) or hit(202) then
            SetFrontendActive(false)
            break
        end
        Wait(0)
    end
end, false)
RegisterKeyMapping('bnd_fullmap', '전체 지도 열기 (선누도)', 'keyboard', Config.MapKey)

-- X 로 이모트 멈추기
RegisterCommand('+bnd_emote_cancel', function()
    if not IsNuiFocused() then ClearPedTasks(PlayerPedId()) end
end, false)
RegisterCommand('-bnd_emote_cancel', function() end, false)
RegisterKeyMapping('+bnd_emote_cancel', '이모트 멈추기 (선누도)', 'keyboard', 'X')

RegisterNUICallback('gtaMenu', function(d, cb)
    cb('ok')
    closePause(true)
    Wait(100)
    if d.map then
        ExecuteCommand('bnd_fullmap')
    else
        ActivateFrontendMenu(GetHashKey('FE_MENU_VERSION_LANDING_MENU'), false, -1)
    end
end)

RegisterNUICallback('hudMenu', function(_, cb)
    cb('ok')
    closePause(true)
    ExecuteCommand('menu')
end)

RegisterNUICallback('logout', function(_, cb)
    cb('ok')
    closePause(true)
    DoScreenFadeOut(500)
    Wait(600)
    TriggerServerEvent('bnd_start:server:logout')
end)
