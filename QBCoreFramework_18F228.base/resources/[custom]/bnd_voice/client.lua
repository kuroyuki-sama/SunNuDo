-- 선누도 음성 범위
--  ` 짧게 누르기 : 속삭임 → 보통 → 크게 → 외침
--  ` 누른 채 마우스 휠 : 1m 씩 늘리기 / 줄이기
--  /voicerange 12 : 12m 로 바로 맞추기
local KVP = 'bnd_voice_range'
local meters = tonumber(GetResourceKvpString(KVP) or '') or Config.Default
local holding, usedWheel, ringUntil = false, false, 0

local function native() return GetConvar('voice_useNativeAudio', 'false') == 'true' end
local function clamp(v) return math.max(Config.Min, math.min(Config.Max, math.floor(v + 0.5))) end

local function nameOf(m)
    local name = Config.Presets[1][2]
    for _, p in ipairs(Config.Presets) do if m >= p[1] then name = p[2] end end
    return name
end

local function toPma(m) return (native() and m * Config.NativeFactor or m) + 0.0 end

local function apply(show)
    -- pma-voice 의 기본 ` 단계 바꾸기는 끄고 우리 범위로 덮어써요
    pcall(function() exports['pma-voice']:setAllowProximityCycleState(true) end)
    pcall(function() exports['pma-voice']:overrideProximityRange(toPma(meters), false) end)
    LocalPlayer.state:set('voiceMeters', meters, false)
    if show then
        ringUntil = GetGameTimer() + math.floor(Config.RingSeconds * 1000)
        SendNUIMessage({ action = 'show', meters = meters, name = nameOf(meters), min = Config.Min, max = Config.Max, ms = math.floor(Config.RingSeconds * 1000) })
    end
end

local function set(m, show)
    meters = clamp(m)
    SetResourceKvp(KVP, tostring(meters))
    apply(show)
end

local function nextPreset()
    for _, p in ipairs(Config.Presets) do
        if p[1] > meters then return set(p[1], true) end
    end
    set(Config.Presets[1][1], true)
end

-- 발밑 범위 원
local function drawRing()
    local c = GetEntityCoords(PlayerPedId())
    local d = meters * 2.0
    DrawMarker(1, c.x, c.y, c.z - 0.98, 0, 0, 0, 0, 0, 0, d, d, 0.25, 61, 220, 132, 45, false, false, 2, false, nil, nil, false)
    DrawMarker(25, c.x, c.y, c.z - 0.96, 0, 0, 0, 0, 0, 0, d, d, 1.0, 61, 220, 132, 140, false, false, 2, false, nil, nil, false)
end

RegisterCommand('+bndvoice', function()
    if holding then return end
    holding, usedWheel = true, false
    SendNUIMessage({ action = 'hold', on = true, meters = meters, name = nameOf(meters), min = Config.Min, max = Config.Max })
    CreateThread(function()
        while holding do
            -- 누르고 있는 동안 무기 휠 · 카메라 줌 대신 범위 조절
            DisableControlAction(0, 14, true) DisableControlAction(0, 15, true)
            DisableControlAction(0, 16, true) DisableControlAction(0, 17, true)
            DisableControlAction(0, 241, true) DisableControlAction(0, 242, true)
            DisableControlAction(0, 261, true) DisableControlAction(0, 262, true)
            if IsDisabledControlJustPressed(0, 241) or IsDisabledControlJustPressed(0, 15) then usedWheel = true set(meters + Config.Step, true) end
            if IsDisabledControlJustPressed(0, 242) or IsDisabledControlJustPressed(0, 14) then usedWheel = true set(meters - Config.Step, true) end
            if Config.ShowRing then drawRing() end
            Wait(0)
        end
    end)
end, false)

RegisterCommand('-bndvoice', function()
    if not holding then return end
    holding = false
    SendNUIMessage({ action = 'hold', on = false })
    if not usedWheel then nextPreset() else apply(true) end
end, false)

RegisterKeyMapping('+bndvoice', '음성 범위 (짧게: 단계 · 누른 채 휠: 세밀 조절)', 'keyboard', Config.Key)

RegisterCommand('voicerange', function(_, args)
    local m = tonumber(args[1])
    if not m then
        TriggerEvent('chat:addMessage', { args = { '음성 범위', ('지금 %dm (%s) · /voicerange %d~%d'):format(meters, nameOf(meters), Config.Min, Config.Max) } })
        return
    end
    set(m, true)
end, false)
TriggerEvent('chat:addSuggestion', '/voicerange', '내 목소리가 들리는 범위 (미터)', { { name = '미터', help = ('%d ~ %d'):format(Config.Min, Config.Max) } })

-- 원 남은 시간 동안 그리기
CreateThread(function()
    while true do
        if not holding and Config.ShowRing and GetGameTimer() < ringUntil then drawRing() Wait(0) else Wait(250) end
    end
end)

-- pma-voice 가 다시 켜지거나 접속 직후 기본값으로 돌아가면 다시 맞춰요
CreateThread(function()
    Wait(3000)
    apply(false)
    while true do
        Wait(3000)
        local p = LocalPlayer.state.proximity
        if not p or math.abs((tonumber(p.distance) or 0) - toPma(meters)) > 0.01 then apply(false) end
    end
end)

AddEventHandler('onClientResourceStart', function(res) if res == 'pma-voice' then SetTimeout(2000, function() apply(false) end) end end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() SetTimeout(2000, function() apply(false) end) end)

exports('GetRange', function() return meters, nameOf(meters) end)
exports('SetRange', function(m) set(tonumber(m) or Config.Default, true) end)
