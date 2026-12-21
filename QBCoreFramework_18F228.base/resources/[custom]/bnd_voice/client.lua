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
local megaOn = false   -- 확성기를 들고 있으면 범위를 확성기 거리로 바꿔요
local muted = false    -- 마이크 끄기 (음소거): 주변에 내 목소리가 안 들려요 (F2 퀵슬롯 · /음소거)
local function effective() return megaOn and (Config.Megaphone.Range or 50) or meters end

-- 듣는 거리는 내 말하는 범위와 따로 (FiveM 은 말하는 범위를 바꾸면 듣는 거리도 같이 줄어들어서,
-- 속삭임으로 두면 남의 외침 · 확성기가 안 들렸어요). 듣는 건 언제나 가장 먼 범위(확성기 · 최대)까지
local function listenMax() return toPma(math.max(Config.Max, (Config.Megaphone and Config.Megaphone.Range) or 0, Config.ListenRange or 0)) end
local function applyListen()
    MumbleSetAudioOutputDistance(listenMax())
end

local function apply(show)
    -- pma-voice 의 기본 ` 단계 바꾸기는 끄고 우리 범위로 덮어써요
    pcall(function() exports['pma-voice']:setAllowProximityCycleState(true) end)
    pcall(function() exports['pma-voice']:overrideProximityRange(muted and 0.01 or toPma(effective()), false) end)
    if muted then pcall(function() MumbleSetTalkerProximity(0.01) end) end
    applyListen()
    LocalPlayer.state:set('voiceMeters', muted and 0 or effective(), false)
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
--   pma-voice 는 음성 서버에 다시 붙을 때(handleInitialState) 말하는 범위를 기본값으로 바꾸면서 상태값(proximity)은 그대로 둬요.
--   MumbleSetTalkerProximity 는 듣는 거리까지 같이 줄여서, 그때부터 확성기 · 외침이 '듣는 사람 말하기 범위'까지만 들렸어요.
--   그래서 상태값 말고 실제 값을 보고, 듣는 거리는 1초마다 다시 넓혀요
CreateThread(function()
    Wait(3000)
    apply(false)
    while true do
        Wait(1000)
        if math.abs(MumbleGetTalkerProximity() - toPma(effective())) > 0.01 then apply(false) else applyListen() end
    end
end)

AddEventHandler('onClientResourceStart', function(res) if res == 'pma-voice' then SetTimeout(2000, function() apply(false) end) end end)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() SetTimeout(2000, function() apply(false) end) end)

exports('GetRange', function() return meters, nameOf(meters) end)
exports('SetRange', function(m) set(tonumber(m) or Config.Default, true) end)

--------------------------------------------------------------------------------
-- 확성기: 아이템을 쓰면 손에 들고 Config.Megaphone.Range(m) 까지 들려요
--------------------------------------------------------------------------------
local M = Config.Megaphone
local megaProp = nil
local tuning = false   -- /megafix 로 자리 맞추는 중
local ANIM_DICT, ANIM = 'amb@world_human_mobile_film_shocking@female@base', 'base'   -- 한 손을 입 앞에 드는 동작

local function hasItem()
    local items = ((exports['qb-core']:GetCoreObject().Functions.GetPlayerData() or {}).items) or {}
    for _, it in pairs(items) do if it and it.name == M.Item then return true end end
    return false
end

-- 오른손에 쥐어요 (동작이 손을 입 앞으로 들어 올려요)
function attachMega(ped)
    if not megaProp or not DoesEntityExist(megaProp) then return end
    local p, r = M.HandPos, M.HandRot
    AttachEntityToEntity(megaProp, ped, GetPedBoneIndex(ped, M.Bone or 28422), p.x + 0.0, p.y + 0.0, p.z + 0.0, r.x + 0.0, r.y + 0.0, r.z + 0.0, true, true, false, true, 1, true)
end

local function megaOff(msg)
    if not megaOn then return end
    megaOn = false
    LocalPlayer.state:set('megaphone', false, true)
    local ped = PlayerPedId()
    StopAnimTask(ped, ANIM_DICT, ANIM, 1.0)
    if megaProp and DoesEntityExist(megaProp) then DeleteEntity(megaProp) end
    megaProp = nil
    apply(false)
    SendNUIMessage({ action = 'mega', on = false })
    if msg then TriggerEvent('QBCore:Notify', msg, 'primary', 3000) end
end

local function megaStart()
    local ped = PlayerPedId()
    if IsEntityDead(ped) then return end
    if IsPedInAnyVehicle(ped, false) and not M.AllowInVehicle then return TriggerEvent('QBCore:Notify', '차에서는 확성기를 쓸 수 없어요.', 'error') end
    megaOn = true
    LocalPlayer.state:set('megaphone', true, true)
    apply(false)
    -- 손에 들기 (걸으면서도 써요)
    if not IsPedInAnyVehicle(ped, false) then
        local h = GetHashKey(M.Prop)
        RequestModel(h)
        local t = GetGameTimer() + 3000
        while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
        if HasModelLoaded(h) then
            local c = GetEntityCoords(ped)
            megaProp = CreateObject(h, c.x, c.y, c.z + 0.2, true, true, false)
            attachMega(ped)
            SetModelAsNoLongerNeeded(h)
        end
        RequestAnimDict(ANIM_DICT)
        t = GetGameTimer() + 3000
        while not HasAnimDictLoaded(ANIM_DICT) and GetGameTimer() < t do Wait(10) end
        TaskPlayAnim(ped, ANIM_DICT, ANIM, 3.0, 3.0, -1, 49, 0, false, false, false)
    end
    SendNUIMessage({ action = 'mega', on = true, meters = M.Range })
    TriggerEvent('QBCore:Notify', ('📢 확성기를 들었어요. %dm 까지 들려요. 다시 쓰거나 X 를 누르면 내려요.'):format(M.Range), 'success', 4000)
    CreateThread(function()
        local nextCheck = 0
        while megaOn do
            local p = PlayerPedId()
            DisableControlAction(0, 24, true) DisableControlAction(0, 25, true)   -- 들고 있는 동안 공격 · 조준 막기
            if not tuning and IsControlJustPressed(0, 73) then megaOff('확성기를 내렸어요.') break end
            if IsEntityDead(p) or IsPedSwimming(p) or IsPedRagdoll(p) then megaOff() break end
            if GetGameTimer() > nextCheck then
                nextCheck = GetGameTimer() + 1500
                if not hasItem() then megaOff('확성기가 가방에 없어서 내렸어요.') break end
                if megaProp and not IsPedInAnyVehicle(p, false) and not IsEntityPlayingAnim(p, ANIM_DICT, ANIM, 3) then
                    TaskPlayAnim(p, ANIM_DICT, ANIM, 3.0, 3.0, -1, 49, 0, false, false, false)
                end
            end
            Wait(0)
        end
    end)
end

RegisterNetEvent('bnd_voice:client:megaphone', function()
    if megaOn then megaOff('확성기를 내렸어요.') else megaStart() end
end)
exports('IsMegaphoneOn', function() return megaOn end)

-- 듣는 쪽: 확성기 든 사람 목소리를 지직거리는 확성기 소리로 (pma-voice 무전 소리처럼)
if M.Effect then
    local fx = CreateAudioSubmix('BndMegaphone')
    SetAudioSubmixEffectRadioFx(fx, 0)
    SetAudioSubmixEffectParamInt(fx, 0, GetHashKey('default'), 1)
    SetAudioSubmixEffectParamFloat(fx, 0, GetHashKey('freq_low'), 300.0)
    SetAudioSubmixEffectParamFloat(fx, 0, GetHashKey('freq_hi'), 5500.0)
    SetAudioSubmixEffectParamFloat(fx, 0, GetHashKey('rm_mix'), 0.05)
    SetAudioSubmixOutputVolumes(fx, 0, 1.0, 1.0, 0.0, 0.0, 1.0, 1.0)
    AddAudioSubmixOutput(fx, 0)
    local applied = {}
    CreateThread(function()
        while true do
            local seen = {}
            for _, pl in ipairs(GetActivePlayers()) do
                local sid = GetPlayerServerId(pl)
                if pl ~= PlayerId() and Player(sid).state.megaphone then
                    seen[sid] = true
                    if not applied[sid] then MumbleSetSubmixForServerId(sid, fx) applied[sid] = true end
                end
            end
            for sid in pairs(applied) do
                if not seen[sid] then MumbleSetSubmixForServerId(sid, -1) applied[sid] = nil end
            end
            Wait(500)
        end
    end)
end

AddEventHandler('onResourceStop', function(r)
    if r == GetCurrentResourceName() then
        if megaProp and DoesEntityExist(megaProp) then DeleteEntity(megaProp) end
        if megaOn then LocalPlayer.state:set('megaphone', false, true) end
    end
end)

--------------------------------------------------------------------------------
-- 관리자: 확성기 자리 맞추기  /megafix
--   ← → 좌우 돌리기 · ↑ ↓ 위아래 기울이기 · Q E 옆으로 기울이기 · Page Up/Down 높이 · Shift + ↑ ↓ 앞뒤 · Enter 저장 · Backspace 취소
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_voice:client:megafix', function()
    if tuning then return end
    if not megaOn then megaStart() Wait(500) end
    if not megaProp then return TriggerEvent('QBCore:Notify', '걸어 다니는 상태에서 해 주세요.', 'error') end
    tuning = true
    local P = { x = M.HandPos.x, y = M.HandPos.y, z = M.HandPos.z }
    local R = { x = M.HandRot.x, y = M.HandRot.y, z = M.HandRot.z }
    TriggerEvent('QBCore:Notify', '← → 돌리기 · ↑ ↓ 기울이기 · Q E 옆 기울기 · PgUp/PgDn 높이 · Shift+↑↓ 앞뒤 · Enter 저장 · Backspace 취소', 'primary', 12000)
    CreateThread(function()
        while tuning do
            -- 확성기가 내려가면 (쓰러짐 · 가방에서 빠짐 등) 맞추기도 끝내요. 예전엔 여기서 멈춰서 /megafix 가 다시 안 됐어요
            if not megaOn or not megaProp or not DoesEntityExist(megaProp) then
                tuning = false
                TriggerEvent('QBCore:Notify', '확성기를 내려서 맞추기를 끝냈어요. 다시 /megafix 를 쓰세요.', 'primary')
                break
            end
            DisableControlAction(0, 73, true)   -- 맞추는 중엔 X 로 확성기가 내려가지 않게
            local step = IsControlPressed(0, 21) and 0.01 or 0.0
            for _, c in ipairs({ 172, 173, 174, 175, 44, 38, 10, 11, 191, 177, 194 }) do DisableControlAction(0, c, true) end
            local ch = false
            if IsDisabledControlJustPressed(0, 174) then R.z = R.z + 15 ch = true end
            if IsDisabledControlJustPressed(0, 175) then R.z = R.z - 15 ch = true end
            if step > 0 then
                if IsDisabledControlJustPressed(0, 172) then P.y = P.y + step ch = true end
                if IsDisabledControlJustPressed(0, 173) then P.y = P.y - step ch = true end
            else
                if IsDisabledControlJustPressed(0, 172) then R.x = R.x + 15 ch = true end
                if IsDisabledControlJustPressed(0, 173) then R.x = R.x - 15 ch = true end
            end
            if IsDisabledControlJustPressed(0, 44) then R.y = R.y + 15 ch = true end
            if IsDisabledControlJustPressed(0, 38) then R.y = R.y - 15 ch = true end
            if IsDisabledControlJustPressed(0, 10) then P.z = P.z + 0.01 ch = true end
            if IsDisabledControlJustPressed(0, 11) then P.z = P.z - 0.01 ch = true end
            if ch then
                M.HandPos, M.HandRot = { x = P.x, y = P.y, z = P.z }, { x = R.x % 360, y = R.y % 360, z = R.z % 360 }
                attachMega(PlayerPedId())
            end
            if IsDisabledControlJustPressed(0, 191) or IsDisabledControlJustPressed(0, 201) then
                TriggerServerEvent('bnd_voice:server:megafix', M.HandPos, M.HandRot)
                tuning = false
            elseif IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 194) then
                tuning = false
                TriggerEvent('QBCore:Notify', '맞추기를 그만뒀어요. (저장 안 됨)', 'primary')
            end
            Wait(0)
        end
    end)
end)

-- pma-voice 가 다시 연결되거나 범위를 다시 맞춰도 듣는 거리는 넓게 유지 (가벼운 확인)
CreateThread(function()
    while true do
        Wait(3000)
        applyListen()
    end
end)

--------------------------------------------------------------------------------
-- 마이크 끄기 (음소거) · F2 퀵슬롯 › 시민 행동 · /음소거
--   주변 사람에게 내 목소리가 안 들려요 (남의 목소리는 그대로 들려요 · 무전기는 따로)
--------------------------------------------------------------------------------
local function setMute(v)
    muted = v == true
    LocalPlayer.state:set('bnd_muted', muted, true)
    apply(false)
    SendNUIMessage({ action = 'mute', on = muted })
    TriggerEvent('QBCore:Notify', muted and '마이크를 껐어요. 주변 사람에게 내 목소리가 안 들려요.' or '마이크를 켰어요.', muted and 'error' or 'success', 3000)
end
exports('ToggleMute', function() setMute(not muted) end)
exports('IsMuted', function() return muted end)
RegisterCommand('음소거', function() setMute(not muted) end, false)
RegisterCommand('mute', function() setMute(not muted) end, false)
-- 음소거 중엔 pma-voice 가 범위를 다시 맞춰도 계속 꺼 둬요
CreateThread(function()
    while true do
        Wait(2000)
        if muted then pcall(function() exports['pma-voice']:overrideProximityRange(0.01, false) end) end
    end
end)
