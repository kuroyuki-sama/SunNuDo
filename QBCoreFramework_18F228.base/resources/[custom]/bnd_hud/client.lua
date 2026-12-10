local QBCore = exports['qb-core']:GetCoreObject()

local Cfg = {
    -- 미니맵 위치 (화면 비율 0~1). 미니맵이 옮겨져 있으면 여기를 맞추세요
    MapLeft = 0.0146, MapWidth = 0.162, BarTop = 0.942,
    ShowClock = true,
}

local hidden = false

RegisterCommand('hud', function()
    hidden = not hidden
    SendNUIMessage({ action = 'visible', on = not hidden })
end, false)

CreateThread(function()
    Wait(1500)
    SendNUIMessage({ action = 'layout', left = Cfg.MapLeft, width = Cfg.MapWidth, top = Cfg.BarTop, clock = Cfg.ShowClock, pid = GetPlayerServerId(PlayerId()) })
    while true do
        local ped = PlayerPedId()
        local loggedIn = LocalPlayer.state.isLoggedIn
        local show = loggedIn and not hidden and not IsPauseMenuActive() and not IsRadarHidden()
        if show then
            local pd = QBCore.Functions.GetPlayerData() or {}
            local meta = pd.metadata or {}
            local maxH = GetEntityMaxHealth(ped) - 100
            local hp = IsEntityDead(ped) and 0 or math.max(0, math.min(100, (GetEntityHealth(ped) - 100) / math.max(1, maxH) * 100))
            SendNUIMessage({
                action = 'status', show = true,
                health = hp, armor = GetPedArmour(ped),
                hunger = tonumber(meta.hunger) or 100, thirst = tonumber(meta.thirst) or 100, stress = tonumber(meta.stress) or 0,
                talking = NetworkIsPlayerTalking(PlayerId()),
                range = LocalPlayer.state.voiceMeters,   -- bnd_voice 음성 범위 (마이크 옆에 12m 처럼)
                pid = GetPlayerServerId(PlayerId()),
            })
        else
            SendNUIMessage({ action = 'status', show = false })
        end
        Wait(250)
    end
end)
