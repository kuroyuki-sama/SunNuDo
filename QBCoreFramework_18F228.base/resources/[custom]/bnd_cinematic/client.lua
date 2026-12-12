local hidden = false

local function setHidden(state)
    hidden = state == true

    if hidden then
        TriggerEvent('chat:addMessage', {
            color = {255, 255, 255},
            args = {'촬영', '촬영용 UI 숨김이 켜졌어요.'}
        })
    else
        TriggerEvent('chat:addMessage', {
            color = {255, 255, 255},
            args = {'촬영', '촬영용 UI 숨김이 꺼졌어요.'}
        })
    end
end

RegisterCommand('hideui', function()
    setHidden(true)
end, false)

RegisterCommand('showui', function()
    setHidden(false)
end, false)

RegisterCommand('toggleui', function()
    setHidden(not hidden)
end, false)

CreateThread(function()
    while true do
        if hidden then
            -- GTA 기본 HUD/레이더만 로컬 플레이어 화면에서 숨깁니다.
            HideHudAndRadarThisFrame()
            DisplayRadar(false)

            -- 촬영 중 기본 알림/도움말 계열이 화면을 가리는 것을 방지합니다.
            ThefeedHideThisFrame()
            HideHelpTextThisFrame()

            -- 무기 휠도 촬영 중에는 표시하지 않습니다.
            DisableControlAction(0, 37, true)

            Wait(0)
        else
            Wait(250)
        end
    end
end)
