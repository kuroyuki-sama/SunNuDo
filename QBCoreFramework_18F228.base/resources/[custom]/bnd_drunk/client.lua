local QBCore = exports['qb-core']:GetCoreObject()
local KVP = 'bnd_drunk_bac'

--------------------------------------------------------------------------------
-- 취기 (혈중알코올농도). 다른 사람도 보이게 state bag 'bac' 에 올려요 (음주측정기용)
--------------------------------------------------------------------------------
local bac = 0.0
do  -- 다시 접속해도 이어져요 (나가 있던 시간만큼은 깨요)
    -- (예전에는 여기서 오류가 나서 담배 · 음주측정기 같은 아래 기능이 전부 멈췄어요)
    local ok = pcall(function()
        local raw = GetResourceKvpString(KVP)
        if not raw then return end
        local v, t = raw:match('^([%d%.]+):(%d+)$')
        v, t = tonumber(v), tonumber(t)
        if v and t then bac = math.max(0.0, v - math.max(0, GetCloudTimeAsInt() - t) / 60 * Config.SoberPerMinute) end
    end)
    if not ok then bac = 0.0 DeleteResourceKvp(KVP) end
end

local function publish()
    LocalPlayer.state:set('bac', math.floor(bac * 1000 + 0.5) / 1000, true)
    SetResourceKvp(KVP, ('%.4f:%d'):format(bac, GetCloudTimeAsInt()))
end

local function addDrink(item)
    local before = bac
    bac = math.min(Config.MaxBac, bac + (Config.Drinks[item] or Config.DefaultDrink))
    publish()
    -- 취기가 올라간 다음에 서버에 알려요 (서버가 state bag 'bac' 로 확인해요)
    SetTimeout(300, function() TriggerServerEvent('bnd_drunk:server:calm', 'drink') end)
    if before < Config.Drunk and bac >= Config.Drunk then QBCore.Functions.Notify('술기운이 확 올라와요... 운전은 하지 마세요.', 'error')
    elseif before < Config.Tipsy and bac >= Config.Tipsy then QBCore.Functions.Notify('살짝 취기가 올라요.', 'primary') end
end

RegisterNetEvent('bnd_drunk:client:drink', addDrink)
exports('GetBac', function() return bac end)
exports('AddDrink', addDrink)
exports('SetBac', function(v) bac = math.max(0.0, math.min(Config.MaxBac, tonumber(v) or 0)) publish() end)

-- 효과
local WALK = { 'move_m@drunk@slightlydrunk', 'move_m@drunk@moderatedrunk', 'move_m@drunk@verydrunk' }
local curWalk, curShake, tcOn = nil, 0.0, false

local function loadClip(c)
    RequestClipSet(c)
    local t = GetGameTimer() + 3000
    while not HasClipSetLoaded(c) and GetGameTimer() < t do Wait(10) end
end

local function clearEffects()
    local ped = PlayerPedId()
    if curWalk then ResetPedMovementClipset(ped, 0.5) curWalk = nil end
    if curShake > 0 then StopGameplayCamShaking(true) curShake = 0.0 end
    if tcOn then ClearTimecycleModifier() ClearExtraTimecycleModifier() tcOn = false end
    SetPedIsDrunk(ped, false)
    SetPedMotionBlur(ped, false)
    SetAudioSpecialEffectMode(0)
end

local function applyEffects()
    local ped = PlayerPedId()
    if bac < Config.Tipsy then return clearEffects() end
    -- 화면: 취할수록 흐리고 뿌옇게
    local k = math.min(1.0, (bac - Config.Tipsy) / (Config.Blackout - Config.Tipsy))
    SetTimecycleModifier('Drunk')
    SetTimecycleModifierStrength(0.15 + k * 0.85)
    if bac >= Config.Wasted then SetExtraTimecycleModifier('spectator5') SetExtraTimecycleModifierStrength(math.min(1.0, (bac - Config.Wasted) * 6)) else ClearExtraTimecycleModifier() end
    tcOn = true
    -- 흔들림
    local shake = bac >= Config.Drunk and (0.3 + k * 1.4) or 0.0
    if math.abs(shake - curShake) > 0.05 then
        if shake <= 0 then StopGameplayCamShaking(true)
        elseif curShake <= 0 then ShakeGameplayCam('DRUNK_SHAKE', shake)
        else SetGameplayCamShakeAmplitude(shake) end
        curShake = shake
    end
    -- 걸음
    local w = bac >= Config.Blackout and WALK[3] or bac >= Config.Wasted and WALK[2] or bac >= Config.Drunk and WALK[1] or nil
    if w ~= curWalk then
        if w then loadClip(w) SetPedMovementClipset(ped, w, 1.0) else ResetPedMovementClipset(ped, 0.5) end
        curWalk = w
    end
    SetPedIsDrunk(ped, bac >= Config.Drunk)
    SetPedMotionBlur(ped, bac >= Config.Drunk)
end

-- 1초마다: 깨기 · 효과
CreateThread(function()
    Wait(2000)
    publish()
    local lastPub = 0
    while true do
        if bac > 0 then
            bac = math.max(0.0, bac - Config.SoberPerMinute / 60)
            applyEffects()
            local t = GetGameTimer()
            if bac == 0 or t - lastPub > 10000 then publish() lastPub = t end
            if bac == 0 then QBCore.Functions.Notify('술이 다 깼어요.', 'success') end
            -- 만취: 가끔 비틀거리다 넘어져요
            local ped = PlayerPedId()
            if bac >= Config.Blackout and not IsPedInAnyVehicle(ped, false) and IsPedWalking(ped) and math.random() < 0.02 then
                SetPedToRagdoll(ped, 2500, 3500, 0, false, false, false)
            end
        elseif tcOn or curWalk then
            clearEffects()
        end
        Wait(1000)
    end
end)

-- 많이 취했을 때 운전대가 흔들려요
CreateThread(function()
    while true do
        local sleep = 1000
        if bac >= Config.Wasted then
            local ped = PlayerPedId()
            local veh = GetVehiclePedIsIn(ped, false)
            if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped and GetEntitySpeed(veh) > 5.0 then
                sleep = 0
                local t = GetGameTimer() / 1000
                local amt = math.min(0.35, (bac - Config.Wasted) * 2.5 + 0.08)
                SetVehicleSteerBias(veh, math.sin(t * 0.9) * amt)
            end
        end
        Wait(sleep)
    end
end)

-- 맞으면 술이 깨요 (주먹 · 근접무기)
local hits, hitStep, lastHit = 0, 0.0, 0
AddEventHandler('gameEventTriggered', function(name, args)
    if name ~= 'CEventNetworkEntityDamage' or (Config.SoberHits or 0) <= 0 then return end
    local victim, attacker, weapon = args[1], args[2], args[7]
    local ped = PlayerPedId()
    if victim ~= ped or not attacker or attacker == ped or not DoesEntityExist(attacker) or not IsEntityAPed(attacker) then return end
    if bac <= 0 then return end
    local melee = weapon == GetHashKey('WEAPON_UNARMED') or GetWeaponDamageType(weapon) == 2 or args[12] == 1
    if not melee then return end
    local now = GetGameTimer()
    if hits == 0 or now - lastHit > Config.SoberHitReset * 1000 then hits, hitStep = 0, bac / Config.SoberHits end
    lastHit = now
    hits = hits + 1
    bac = hits >= Config.SoberHits and 0.0 or math.max(0.0, bac - hitStep)
    publish()
    AnimpostfxPlay('MP_SmugglerCheckpoint', 600, false)
    if bac <= 0 then
        hits = 0
        clearEffects()
        QBCore.Functions.Notify('정신이 번쩍 들어요! 술이 다 깼어요.', 'success')
    else
        applyEffects()
        QBCore.Functions.Notify(('정신이 조금 드네요... (%d/%d)'):format(hits, Config.SoberHits), 'primary', 2500)
    end
end)

-- 죽거나 캐릭터 바꾸면 효과 정리
RegisterNetEvent('QBCore:Client:OnPlayerUnload', function() clearEffects() end)

--------------------------------------------------------------------------------
-- 음주운전 신고 (오래 할수록 확률 ↑)
--------------------------------------------------------------------------------
local COLORS = { [0] = '검정', [1] = '검정', [2] = '검정', [3] = '은색', [4] = '은색', [5] = '은색', [27] = '빨강', [28] = '빨강', [29] = '빨강',
    [38] = '주황', [42] = '노랑', [49] = '초록', [53] = '초록', [61] = '파랑', [62] = '파랑', [64] = '파랑', [70] = '파랑', [88] = '노랑',
    [111] = '흰색', [112] = '흰색', [134] = '흰색', [135] = '분홍', [145] = '보라' }
local function colorName(veh)
    local p = GetVehicleColours(veh)
    if COLORS[p] then return COLORS[p] end
    if p >= 6 and p <= 26 then return '회색' end
    if p >= 30 and p <= 37 then return '빨강' end
    if p >= 50 and p <= 60 then return '초록' end
    if p >= 63 and p <= 87 then return '파랑' end
    if p >= 89 and p <= 110 then return '갈색' end
    return '기타'
end

local driveSec = 0
CreateThread(function()
    while true do
        Wait(Config.CheckSeconds * 1000)
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        if bac < Config.DriveLimit then
            driveSec = 0
        elseif veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped and GetEntitySpeed(veh) * 3.6 > 15
            and (IsThisModelACar(GetEntityModel(veh)) or IsThisModelABike(GetEntityModel(veh)) or IsThisModelAQuadbike(GetEntityModel(veh))) then
            driveSec = driveSec + Config.CheckSeconds
            local chance = Config.AlertBase + (driveSec / 60) * Config.AlertPerMinute
            chance = chance * math.max(0.7, math.min(2.0, bac / 0.08))   -- 많이 취할수록 더 티가 나요
            chance = math.min(Config.AlertMax, chance)
            if math.random() < chance then
                local c = GetEntityCoords(ped)
                local s1, s2 = GetStreetNameAtCoord(c.x, c.y, c.z)
                local street = GetStreetNameFromHashKey(s1)
                if s2 ~= 0 then street = street .. ' / ' .. GetStreetNameFromHashKey(s2) end
                local model = GetDisplayNameFromVehicleModel(GetEntityModel(veh))
                local label = GetLabelText(model)
                TriggerServerEvent('bnd_drunk:server:report', { street = street, car = (label ~= 'NULL' and label or model), color = colorName(veh) })
            end
        end
    end
end)

-- 경찰: 신고 받기
RegisterNetEvent('bnd_drunk:client:alert', function(d)
    PlaySoundFrontend(-1, 'Event_Start_Text', 'GTAO_FM_Events_Soundset', false)
    QBCore.Functions.Notify(('🚨 음주운전 의심 신고 · %s\n%s %s · 번호판 %s'):format(d.street ~= '' and d.street or '위치 확인 중', d.color, d.car, d.plate), 'error', 10000)
    local b = AddBlipForCoord(d.x, d.y, d.z)
    SetBlipSprite(b, 326)
    SetBlipColour(b, 1)
    SetBlipScale(b, 0.9)
    SetBlipFlashes(b, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('음주운전 의심')
    EndTextCommandSetBlipName(b)
    SetTimeout(Config.AlertBlipSeconds * 1000, function() RemoveBlip(b) end)
end)

--------------------------------------------------------------------------------
-- 음주측정기 (경찰)
--------------------------------------------------------------------------------
local function closestPlayer(range)
    local me = PlayerPedId()
    local my = GetEntityCoords(me)
    local best, bestD = nil, range
    for _, pl in ipairs(GetActivePlayers()) do
        local p = GetPlayerPed(pl)
        if p ~= me then
            local d = #(GetEntityCoords(p) - my)
            if d < bestD then best, bestD = pl, d end
        end
    end
    return best
end

RegisterNetEvent('bnd_drunk:client:breath', function()
    local pl = closestPlayer(Config.BreathRange)
    if not pl then return QBCore.Functions.Notify('가까이에 측정할 사람이 없어요.', 'error') end
    local target = GetPlayerServerId(pl)
    TaskTurnPedToFaceEntity(PlayerPedId(), GetPlayerPed(pl), 800)
    TriggerServerEvent('bnd_drunk:server:measureStart', target)
    QBCore.Functions.Progressbar('bnd_breath', '음주 측정하는 중...', Config.BreathSeconds * 1000, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
    }, { animDict = 'amb@code_human_police_investigate@idle_a', anim = 'idle_b', flags = 49 }, {}, {}, function()
        ClearPedTasks(PlayerPedId())
        TriggerServerEvent('bnd_drunk:server:measure', target)
    end, function()
        ClearPedTasks(PlayerPedId())
        TriggerServerEvent('bnd_drunk:server:measureCancel')
        QBCore.Functions.Notify('측정을 그만뒀어요.', 'error')
    end)
end)

-- 측정기 화면 (경찰 · 측정받는 사람 둘 다)
RegisterNetEvent('bnd_drunk:client:breathUI', function(d)
    if d.phase == 'result' then PlaySoundFrontend(-1, d.kind == 'error' and 'CHECKPOINT_MISSED' or 'CHECKPOINT_PERFECT', 'HUD_MINI_GAME_SOUNDSET', false)
    elseif d.phase == 'blow' then PlaySoundFrontend(-1, 'NAV_UP_DOWN', 'HUD_FRONTEND_DEFAULT_SOUNDSET', false) end
    d.action = 'breath'
    SendNUIMessage(d)
end)

--------------------------------------------------------------------------------
-- 담배
--------------------------------------------------------------------------------
local smoking = false
local function ptfx(name, ent, bone, scale)
    UseParticleFxAsset('core')
    if bone then return StartParticleFxNonLoopedOnPedBone(name, ent, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, bone, scale, false, false, false) end
    return StartParticleFxLoopedOnEntity(name, ent, -0.08, 0.0, 0.0, 0.0, 0.0, 0.0, scale, false, false, false)
end

RegisterNetEvent('bnd_drunk:client:smoke', function()
    if smoking then return QBCore.Functions.Notify('이미 피우고 있어요.', 'error') end
    QBCore.Functions.Progressbar('bnd_cig_light', '담배에 불 붙이는 중...', 2500, false, true, {
        disableMovement = false, disableCarMovement = false, disableMouse = false, disableCombat = true,
    }, { animDict = 'amb@world_human_smoking@male@male_a@enter', anim = 'enter', flags = 49 }, {}, {}, function()
        StopAnimTask(PlayerPedId(), 'amb@world_human_smoking@male@male_a@enter', 'enter', 1.0)
        TriggerServerEvent('bnd_drunk:server:lit')
    end, function()
        StopAnimTask(PlayerPedId(), 'amb@world_human_smoking@male@male_a@enter', 'enter', 1.0)
    end)
end)

RegisterNetEvent('bnd_drunk:client:smokeStart', function()
    if smoking then return end
    smoking = true
    local ped = PlayerPedId()
    local h = GetHashKey('prop_amb_ciggy_01')
    RequestModel(h)
    local t0 = GetGameTimer() + 3000
    while not HasModelLoaded(h) and GetGameTimer() < t0 do Wait(10) end
    RequestNamedPtfxAsset('core')
    while not HasNamedPtfxAssetLoaded('core') and GetGameTimer() < t0 + 2000 do Wait(10) end
    local c = GetEntityCoords(ped)
    local cig = CreateObject(h, c.x, c.y, c.z + 0.2, true, true, false)
    SetModelAsNoLongerNeeded(h)
    AttachEntityToEntity(cig, ped, GetPedBoneIndex(ped, 47419), 0.015, -0.009, 0.003, 55.0, 0.0, 110.0, true, true, false, true, 1, true)
    local tip = ptfx('ent_anim_cig_smoke', cig, nil, 1.0)
    QBCore.Functions.Notify(('담배를 피워요 · X 를 누르면 꺼요 (%d초)'):format(Config.CigSeconds), 'primary', 4000)
    local endAt = GetGameTimer() + Config.CigSeconds * 1000
    local nextPuff = GetGameTimer() + 3000
    CreateThread(function()
        while smoking and GetGameTimer() < endAt do
            ped = PlayerPedId()
            if IsControlJustPressed(0, 73) or IsEntityDead(ped) or IsPedSwimming(ped) then break end
            if GetGameTimer() >= nextPuff then
                nextPuff = GetGameTimer() + Config.CigPuffEvery * 1000
                ptfx('ent_anim_cig_exhale_mth', ped, 31086, 1.0)
                TriggerServerEvent('hud:server:RelieveStress', Config.CigStress)
            end
            Wait(0)
        end
        smoking = false
        if tip then StopParticleFxLooped(tip, false) end
        if DoesEntityExist(cig) then
            DetachEntity(cig, true, true)
            SetEntityAsNoLongerNeeded(cig)
            SetTimeout(5000, function() if DoesEntityExist(cig) then DeleteEntity(cig) end end)
        end
        QBCore.Functions.Notify('담배를 다 피웠어요.', 'primary')
    end)
end)

-- 가만히 쉬면 스트레스가 조금씩 풀려요 (서 있기 · 앉기, 차 안 · 싸우는 중은 빼고)
CreateThread(function()
    local still, last = 0, nil
    while true do
        Wait(1000)
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local calm = LocalPlayer.state.isLoggedIn and not IsEntityDead(ped) and not IsPedInAnyVehicle(ped, false)
            and not IsPedRagdoll(ped) and not IsPedShooting(ped) and not IsPlayerFreeAiming(PlayerId())
            and not IsPedInMeleeCombat(ped) and not IsPedSwimming(ped)
            and last and #(pos - last) < 0.3
        last = pos
        if calm then
            still = still + 1
            if still >= Config.RestSeconds then
                still = 0
                TriggerServerEvent('bnd_drunk:server:calm', 'rest')
            end
        else
            still = 0
        end
    end
end)

AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() then clearEffects() end end)
