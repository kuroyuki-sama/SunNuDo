local hidden = false
local cinematic = false
local slowMotion = false
local cam = nil
local camDistance = 7.0
local camHeight = 2.0
local camHeading = 0.0
local camSmooth = 0.12
local oldTimeScale = 1.0

local function notify(message)
    TriggerEvent('chat:addMessage', {
        color = {255, 255, 255},
        args = {'촬영', message}
    })
end

local function setHudHidden(state)
    hidden = state == true
    if hidden then
        notify('촬영용 UI 숨김이 켜졌어요.')
    else
        notify('촬영용 UI 숨김이 꺼졌어요.')
    end
end

local function setSlowMotion(state)
    slowMotion = state == true
    if slowMotion then
        oldTimeScale = 1.0
        SetTimeScale(0.35)
        notify('시네마틱 슬로우 모션이 켜졌어요.')
    else
        SetTimeScale(1.0)
        notify('시네마틱 슬로우 모션이 꺼졌어요.')
    end
end

local function stopCamera()
    if cam and DoesCamExist(cam) then
        RenderScriptCams(false, true, 700, true, true)
        DestroyCam(cam, false)
    end

    cam = nil
    cinematic = false
    SetTimeScale(1.0)
    slowMotion = false
    DisplayRadar(false)
    notify('시네마틱 촬영을 종료했어요.')
end

local function startCamera()
    if cinematic then
        stopCamera()
        return
    end

    local ped = PlayerPedId()
    if not DoesEntityExist(ped) then return end

    local coords = GetEntityCoords(ped)
    camHeading = GetEntityHeading(ped) + 180.0
    camDistance = 7.0
    camHeight = 2.0

    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(cam, coords.x, coords.y, coords.z + camHeight)
    PointCamAtEntity(cam, ped, 0.0, 0.0, 0.8, true)
    SetCamFov(cam, 52.0)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 900, true, true)

    cinematic = true
    hidden = true
    notify('시네마틱 촬영을 시작했어요. 방향키/마우스 휠로 카메라를 조절할 수 있어요.')
end

local function updateCamera()
    if not cinematic or not cam or not DoesCamExist(cam) then return end

    local ped = PlayerPedId()
    if not DoesEntityExist(ped) then return end

    -- 방향키: 카메라 회전 / Q,E: 높이 / 마우스 휠: 거리
    if IsControlPressed(0, 174) then
        camHeading = camHeading + 0.55
    end
    if IsControlPressed(0, 175) then
        camHeading = camHeading - 0.55
    end
    if IsControlPressed(0, 44) then -- Q
        camHeight = camHeight + 0.025
    end
    if IsControlPressed(0, 38) then -- E
        camHeight = camHeight - 0.025
    end

    if IsControlJustPressed(0, 241) then -- wheel up
        camDistance = math.max(1.5, camDistance - 0.5)
    end
    if IsControlJustPressed(0, 242) then -- wheel down
        camDistance = math.min(18.0, camDistance + 0.5)
    end

    camHeight = math.max(-1.0, math.min(8.0, camHeight))

    local headingRad = math.rad(camHeading)
    local target = GetEntityCoords(ped)
    local desired = vector3(
        target.x + math.sin(headingRad) * camDistance,
        target.y + math.cos(headingRad) * camDistance,
        target.z + camHeight
    )

    local current = GetCamCoord(cam)
    local nextPos = vector3(
        current.x + (desired.x - current.x) * camSmooth,
        current.y + (desired.y - current.y) * camSmooth,
        current.z + (desired.z - current.z) * camSmooth
    )

    SetCamCoord(cam, nextPos.x, nextPos.y, nextPos.z)
    PointCamAtEntity(cam, ped, 0.0, 0.0, 0.75, true)
end

RegisterNetEvent('bnd_cinematic:client:hideUI', function()
    setHudHidden(true)
end)

RegisterNetEvent('bnd_cinematic:client:showUI', function()
    setHudHidden(false)
end)

RegisterNetEvent('bnd_cinematic:client:toggleUI', function()
    setHudHidden(not hidden)
end)

RegisterNetEvent('bnd_cinematic:client:toggleCamera', function()
    startCamera()
end)

RegisterNetEvent('bnd_cinematic:client:toggleSlow', function()
    setSlowMotion(not slowMotion)
end)

RegisterNetEvent('bnd_cinematic:client:stopAll', function()
    if cinematic then
        stopCamera()
    else
        hidden = false
        SetTimeScale(1.0)
        slowMotion = false
        DisplayRadar(true)
        notify('촬영 설정을 원래대로 복구했어요.')
    end
end)

-- 리소스가 실제로 시작되었는지 확인하기 위한 키 바인딩입니다.
RegisterKeyMapping('cam', '시네마틱 촬영 시작/종료', 'keyboard', 'F6')
RegisterKeyMapping('camoff', '시네마틱 촬영 종료', 'keyboard', 'F7')
CreateThread(function()
    while true do
        if hidden or cinematic then
            HideHudAndRadarThisFrame()
            DisplayRadar(false)
            ThefeedHideThisFrame()
            HideHelpTextThisFrame()
            DisableControlAction(0, 37, true)

            -- GTA 기본 멀티플레이어 이름표/게이머태그를 로컬 촬영 화면에서 숨깁니다.
            SetMpGamerTagsVisible(0.0, false)
            SetMpGamerTagsVisibleDistance(0.0)

            if cinematic then
                DisableControlAction(0, 30, true)
                DisableControlAction(0, 31, true)
                DisableControlAction(0, 32, true)
                DisableControlAction(0, 33, true)
                updateCamera()

                -- 영화 촬영용 레터박스
                DrawRect(0.5, 0.055, 1.0, 0.11, 0, 0, 0, 255)
                DrawRect(0.5, 0.945, 1.0, 0.11, 0, 0, 0, 255)
            end

            Wait(0)
        else
            Wait(250)
        end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    if cam and DoesCamExist(cam) then
        RenderScriptCams(false, false, 0, true, true)
        DestroyCam(cam, false)
    end
    SetTimeScale(1.0)
    SetMpGamerTagsVisibleDistance(100.0)
end)
