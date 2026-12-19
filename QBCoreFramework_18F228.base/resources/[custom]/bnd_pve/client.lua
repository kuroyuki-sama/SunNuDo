local QBCore = exports['qb-core']:GetCoreObject()

local States = {}
local SiteBlips = {}
local SpawnedGuards = {}
local ActiveCombatSite = nil
local HackingSite = nil
local ShownPrompt = nil
local PursuitEndsAt = 0
local PursuitSiteName = ''
local AssignedHeist = nil -- { siteId, name, difficulty, briefing, terminal, cashMin, cashMax }

local function notify(msg, kind)
    QBCore.Functions.Notify(msg, kind or 'primary', 5000)
end

local function v3(p)
    return vector3(p.x, p.y, p.z)
end

local function prompt(text)
    if ShownPrompt == text then return end
    local ok, cur = pcall(function() return exports['qb-core']:CurrentText() end)
    if ok and cur and cur ~= '' and cur ~= ShownPrompt then return end
    exports['qb-core']:DrawText(text, 'left')
    ShownPrompt = text
end

local function hidePrompt()
    if not ShownPrompt then return end
    exports['qb-core']:HideText()
    ShownPrompt = nil
end

local function updateObjectiveHud()
    if ActiveCombatSite then
        local st = States[ActiveCombatSite] or { status = 'combat', guardsLeft = 0 }
        local sname = Config.Sites[ActiveCombatSite] and Config.Sites[ActiveCombatSite].name or 'PVE 거점'
        local lootReady = (st.status == 'lootable')
        SendNUIMessage({
            action = 'objectiveHud',
            show = true,
            phase = lootReady and 'PHASE 03 · 전리품 회수' or 'PHASE 02 · 무장 교전',
            title = sname,
            detail = lootReady
                and '보급 상자에 접근해 전리품을 회수하십시오.'
                or ('무장 경비 전원 제압 (남은 경비: %d명)'):format(st.guardsLeft or 0),
        })
        return
    end

    if AssignedHeist and AssignedHeist.terminal then
        local pos = GetEntityCoords(PlayerPedId())
        local target = v3(AssignedHeist.terminal)
        local dist = math.floor(#(pos - target))
        local arrived = dist <= 45
        SendNUIMessage({
            action = 'objectiveHud',
            show = true,
            phase = arrived and 'PHASE 01 · 현장 침투' or 'HEIST APPROACH · 작전 이동',
            title = AssignedHeist.name or '비밀 작전 구역',
            detail = arrived
                and '목표 구역에 진입했습니다. 보안 단말기를 찾아 해킹하십시오.'
                or ('GPS 경로를 따라 목표 지점으로 이동하십시오 (남은 거리: %dm)'):format(dist),
        })
        return
    end

    SendNUIMessage({ action = 'objectiveHud', show = false })
end

--------------------------------------------------------------------------------
-- 지도 블립 관리 (기본 비활성화 — GTA5 스토리모드 습격 스타일)
--------------------------------------------------------------------------------
local function rebuildBlips()
    for _, b in pairs(SiteBlips) do
        if DoesBlipExist(b) then RemoveBlip(b) end
    end
    SiteBlips = {}
    if not Config.ShowBlips then return end

    for i, site in ipairs(Config.Sites or {}) do
        local st = States[i] or { status = 'idle' }
        local b = AddBlipForCoord(site.terminal.x, site.terminal.y, site.terminal.z)
        SetBlipSprite(b, 161)
        SetBlipScale(b, 0.8)
        SetBlipAsShortRange(b, true)
        if st.status == 'cooldown' then
            SetBlipColour(b, 40)
        elseif st.status == 'idle' then
            SetBlipColour(b, 2)
        else
            SetBlipColour(b, 1)
        end
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(('PVE 습격 · %s [%s]'):format(site.name, site.difficulty or '중'))
        EndTextCommandSetBlipName(b)
        SiteBlips[i] = b
    end
end

RegisterNetEvent('bnd_pve:client:syncStates', function(snap)
    States = snap or {}
    rebuildBlips()
    local myId = GetPlayerServerId(PlayerId())
    if ActiveCombatSite then
        local st = States[ActiveCombatSite]
        if not st or st.raider ~= myId then
            ActiveCombatSite = nil
        end
    end
    updateObjectiveHud()
end)

RegisterNetEvent('bnd_pve:client:updatePoint', function(sid, kind, gid, val)
    local site = Config.Sites[sid]
    if not site then return end
    local vec = vector4(val.x, val.y, val.z, val.w or 0.0)
    if kind == 'guard' and gid then
        site.guards[gid] = vec
    else
        site[kind] = vec
    end
    rebuildBlips()
end)

CreateThread(function()
    Wait(1000)
    TriggerServerEvent('bnd_pve:server:requestSync')
end)

--------------------------------------------------------------------------------
-- 소굴 작전 브리핑 수락 수신 (비밀 GPS 경로 설정 + 스토리모드 목표 HUD)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_pve:client:assignHeist', function(info)
    if type(info) ~= 'table' or not info.terminal then return end
    AssignedHeist = info
    SetNewWaypoint(info.terminal.x + 0.0, info.terminal.y + 0.0)
    PlaySoundFrontend(-1, 'WAYPOINT_SET', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
    notify(('[작전 개시] %s — 비밀 좌표가 GPS에 등록되었어요. 지도에 표시되지 않으니 경로를 따라 은밀히 접근하세요.'):format(info.name), 'success')
    updateObjectiveHud()
end)

--------------------------------------------------------------------------------
-- 무장 경비 NPC 스폰 및 정리
--------------------------------------------------------------------------------
local function clearGuards()
    for _, ped in ipairs(SpawnedGuards) do
        if DoesEntityExist(ped) then
            DeleteEntity(ped)
        end
    end
    SpawnedGuards = {}
end

RegisterNetEvent('bnd_pve:client:cleanupGuards', function(siteId)
    if not siteId or ActiveCombatSite == siteId then
        clearGuards()
        ActiveCombatSite = nil
        updateObjectiveHud()
    end
end)

RegisterNetEvent('bnd_pve:client:siteEnded', function(siteId)
    if ActiveCombatSite == siteId then
        clearGuards()
        ActiveCombatSite = nil
        updateObjectiveHud()
    end
end)

RegisterNetEvent('bnd_pve:client:startCombat', function(siteId)
    local site = Config.Sites[siteId]
    if not site then return end

    clearGuards()
    ActiveCombatSite = siteId
    if AssignedHeist and AssignedHeist.siteId == siteId then
        AssignedHeist = nil
    end

    local _, guardGroup = AddRelationshipGroup('BND_PVE_GUARDS')
    SetRelationshipBetweenGroups(5, guardGroup, GetHashKey('PLAYER'))
    SetRelationshipBetweenGroups(5, GetHashKey('PLAYER'), guardGroup)
    SetRelationshipBetweenGroups(0, guardGroup, guardGroup)

    local models = Config.GuardModels or { 's_m_y_blackops_01' }
    local weapons = Config.GuardWeapons or { 'weapon_smg' }

    for idx, gpos in ipairs(site.guards or {}) do
        local modelName = models[((idx - 1) % #models) + 1]
        local weaponName = weapons[((idx - 1) % #weapons) + 1]
        local hash = GetHashKey(modelName)
        RequestModel(hash)
        local timeout = GetGameTimer() + 4000
        while not HasModelLoaded(hash) and GetGameTimer() < timeout do
            Wait(20)
        end
        if HasModelLoaded(hash) then
            local ped = CreatePed(4, hash, gpos.x, gpos.y, gpos.z - 1.0, gpos.w or 0.0, true, true)
            SetEntityAsMissionEntity(ped, true, true)
            SetPedRelationshipGroupHash(ped, guardGroup)
            SetPedMaxHealth(ped, site.guardHealth or 250)
            SetEntityHealth(ped, site.guardHealth or 250)
            SetPedArmour(ped, site.guardArmor or 75)
            SetPedAccuracy(ped, site.guardAccuracy or 35)
            SetPedCombatAttributes(ped, 46, true)
            SetPedCombatAttributes(ped, 5, true)
            SetPedCombatRange(ped, 2)
            SetPedCombatAbility(ped, math.floor(Config.GuardAbility or 2))
            SetPedSeeingRange(ped, Config.GuardSight or 60.0)
            SetPedHearingRange(ped, Config.GuardSight or 60.0)
            Entity(ped).state:set('bnd_npcDmg', Config.GuardDamage or 1.0, true)   -- 주는 피해 배율 (bnd_combat)
            SetPedFleeAttributes(ped, 0, false)
            SetPedDropsWeaponsWhenDead(ped, false)
            GiveWeaponToPed(ped, GetHashKey(weaponName), 250, false, true)
            SetCurrentPedWeapon(ped, GetHashKey(weaponName), true)
            TaskCombatPed(ped, PlayerPedId(), 0, 16)
            SpawnedGuards[#SpawnedGuards + 1] = ped
            SetModelAsNoLongerNeeded(hash)
        end
    end

    updateObjectiveHud()

    CreateThread(function()
        local lastReported = #SpawnedGuards
        while ActiveCombatSite == siteId do
            Wait(600)
            local alive = 0
            for _, ped in ipairs(SpawnedGuards) do
                if DoesEntityExist(ped) and not IsEntityDead(ped) then
                    alive = alive + 1
                    local gc = GetEntityCoords(ped)
                    DrawMarker(2, gc.x, gc.y, gc.z + 1.15, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.25, 0.25, 0.25, 255, 70, 70, 190, false, true, 2, false, nil, nil, false)
                end
            end
            if alive ~= lastReported then
                lastReported = alive
                TriggerServerEvent('bnd_pve:server:guardKilled', siteId, alive)
                if States[siteId] then
                    States[siteId].guardsLeft = alive
                    if alive == 0 then States[siteId].status = 'lootable' end
                end
                updateObjectiveHud()
                if alive == 0 then
                    break
                end
            end
        end
    end)
end)

--------------------------------------------------------------------------------
-- 해킹 NUI 미니게임
--------------------------------------------------------------------------------
local function openHack(siteId)
    if HackingSite then return end
    QBCore.Functions.TriggerCallback('bnd_pve:server:canStart', function(ok, res)
        if not ok then
            return notify(res or '습격을 시작할 수 없어요.', 'error')
        end
        HackingSite = siteId
        hidePrompt()
        SetNuiFocus(true, true)
        SendNUIMessage({
            action = 'openHack',
            siteName = res.siteName,
            nodes = res.nodes or 5,
            duration = res.duration or 25,
        })
    end, siteId)
end

RegisterNUICallback('hackComplete', function(data, cb)
    SetNuiFocus(false, false)
    local sid = HackingSite
    HackingSite = nil
    if sid then
        TriggerServerEvent('bnd_pve:server:hackResult', sid, data and data.success == true)
    end
    cb('ok')
end)

--------------------------------------------------------------------------------
-- 3단계: 보급 상자 전리품 회수
--------------------------------------------------------------------------------
local looting = false
local function startLoot(siteId)
    if looting then return end
    looting = true
    hidePrompt()
    local durationMs = (Config.LootDuration or 10) * 1000
    local ped = PlayerPedId()
    RequestAnimDict('anim@amb@clubhouse@tutorial@bkr_tut_ig3@')
    local t = GetGameTimer() + 2000
    while not HasAnimDictLoaded('anim@amb@clubhouse@tutorial@bkr_tut_ig3@') and GetGameTimer() < t do
        Wait(20)
    end
    TaskPlayAnim(ped, 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@', 'machinic_loop_mechandplayer', 8.0, -8.0, -1, 1, 0, false, false, false)

    if GetResourceState('progressbar') == 'started' then
        exports['progressbar']:Progress({
            name = 'bnd_pve_loot',
            duration = durationMs,
            label = '보급 상자 전리품 회수 중...',
            useWhileDead = false,
            canCancel = true,
            controlDisables = {
                disableMovement = true,
                disableCarMovement = true,
                disableMouse = false,
                disableCombat = true,
            },
        }, function(cancelled)
            ClearPedTasks(ped)
            looting = false
            if cancelled then
                notify('전리품 회수를 취소했어요.', 'error')
            else
                TriggerServerEvent('bnd_pve:server:claimLoot', siteId)
            end
        end)
    else
        Wait(durationMs)
        ClearPedTasks(ped)
        looting = false
        TriggerServerEvent('bnd_pve:server:claimLoot', siteId)
    end
end

--------------------------------------------------------------------------------
-- 4단계: 10분 경찰 실시간 추적 HUD 타이머 & 스토리모드 습격 결과 배너
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_pve:client:startPursuit', function(siteName, seconds)
    AssignedHeist = nil
    ActiveCombatSite = nil
    updateObjectiveHud()
    PursuitSiteName = siteName or 'PVE 거점'
    PursuitEndsAt = GetGameTimer() + (seconds or 600) * 1000
    CreateThread(function()
        while PursuitEndsAt > GetGameTimer() do
            local left = math.max(0, math.ceil((PursuitEndsAt - GetGameTimer()) / 1000))
            SendNUIMessage({
                action = 'pursuitHud',
                show = true,
                siteName = PursuitSiteName,
                secondsLeft = left,
            })
            Wait(500)
        end
        SendNUIMessage({ action = 'pursuitHud', show = false })
    end)
end)

RegisterNetEvent('bnd_pve:client:endPursuit', function()
    PursuitEndsAt = 0
    SendNUIMessage({ action = 'pursuitHud', show = false })
end)

RegisterNetEvent('bnd_pve:client:heistOutcome', function(payload)
    if type(payload) ~= 'table' then return end
    AssignedHeist = nil
    updateObjectiveHud()
    if payload.passed then
        PlaySoundFrontend(-1, 'Mission_Pass_Notify', 'DLC_HEISTS_GENERAL_FRONTEND_SOUNDS', true)
    else
        PlaySoundFrontend(-1, 'ScreenFlash', 'WastedSounds', true)
    end
    SendNUIMessage({
        action = 'heistResult',
        data = payload,
    })
end)

--------------------------------------------------------------------------------
-- 작전 접근 거리 갱신 루프
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        if AssignedHeist and not ActiveCombatSite then
            updateObjectiveHud()
        end
        Wait(1000)
    end
end)

--------------------------------------------------------------------------------
-- 거점 상호작용 루프 (근거리에서만 표시 — 멀리서 아케이드 마커 숨김)
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local sleep = 700
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local nearAny = false
        local mc = Config.MarkerColor or { 61, 220, 132 }
        local markerDist = tonumber(Config.ShowFloorMarkerDistance) or 4.5

        for i, site in ipairs(Config.Sites or {}) do
            local st = States[i] or { status = 'idle' }
            local dTerm = #(pos - v3(site.terminal))
            local dLoot = #(pos - v3(site.loot))

            if dTerm < markerDist or dLoot < markerDist then
                sleep = 0
                if st.status == 'idle' and dTerm < markerDist then
                    DrawMarker(1, site.terminal.x, site.terminal.y, site.terminal.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.35, mc[1], mc[2], mc[3], 120, false, true, 2, false, nil, nil, false)
                elseif st.status == 'lootable' and dLoot < markerDist then
                    DrawMarker(1, site.loot.x, site.loot.y, site.loot.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.2, 1.2, 0.45, 255, 205, 60, 160, false, true, 2, false, nil, nil, false)
                end
            end

            if not HackingSite and not looting then
                if st.status == 'idle' and dTerm < 2.2 then
                    nearAny = true
                    prompt(('[E] %s 보안 단말기 해킹 (난이도: %s)'):format(site.name, site.difficulty or '중'))
                    if IsControlJustReleased(0, 38) then
                        openHack(i)
                    end
                elseif st.status == 'cooldown' and dTerm < 2.2 then
                    nearAny = true
                    local mins = math.max(1, math.ceil((st.cooldownLeft or 60) / 60))
                    prompt(('보안 복구 중 · 약 %d분 뒤 습격 가능'):format(mins))
                elseif st.status == 'lootable' and dLoot < 2.4 then
                    nearAny = true
                    prompt('[E] 보급 상자 전리품 회수 (회수 시 10분 경찰 추적 시작)')
                    if IsControlJustReleased(0, 38) then
                        startLoot(i)
                    end
                end
            end
        end

        if not nearAny and ShownPrompt then
            hidePrompt()
        end

        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    clearGuards()
    hidePrompt()
    SetNuiFocus(false, false)
end)
