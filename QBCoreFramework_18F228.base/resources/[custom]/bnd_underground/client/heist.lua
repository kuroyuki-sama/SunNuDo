-- 습격 진행과 경찰 추격전 (클라이언트)

local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Client:UpdateObject', function()
    QBCore = exports['qb-core']:GetCoreObject()
end)

local Heist = nil
local Points = nil
local Guards = {}
local HeistBlip = nil
local Drilling = false
local Looting = false
local Hacking = false
local HackState = nil   -- nil: 아직 / 'done': 성공 / 'failed': 실패
local arrivedSent = false

local ChaseBlips = {}
local lastChaseUpdate = 0
local ChaseEndsAt = 0

local GuardGroup = joaat('BND_UG_GUARDS')

-- 경비원은 모든 플레이어에게 적대적 (경비원 조종 권한이 다른 사람에게 넘어가도 유지되게 모두 설정)
CreateThread(function()
    AddRelationshipGroup('BND_UG_GUARDS')
    SetRelationshipBetweenGroups(5, GuardGroup, joaat('PLAYER'))
    SetRelationshipBetweenGroups(5, joaat('PLAYER'), GuardGroup)
    SetRelationshipBetweenGroups(0, GuardGroup, GuardGroup)
end)

local function stageMessage(stage)
    if stage == 1 then
        return '1/5 · 현장으로 이동하세요. 지도에 경로를 표시했어요.'
    elseif stage == 2 then
        return '2/5 · 경비원을 모두 처치하세요!'
    elseif stage == 3 then
        if Heist and Heist.hack then
            return '3/5 · 금고 옆 보안 장치를 해킹한 뒤 드릴을 설치하세요. 해킹에 실패하면 바로 경보가 울려요.'
        end
        return '3/5 · 노란 표시에 금고 드릴을 설치하세요. 경보가 울리니 각오하세요.'
    elseif stage == 4 then
        return '4/5 · 초록 표시의 장물을 모두 챙기세요.'
    elseif stage == 5 then
        return ('5/5 · 현장에서 %dm 넘게 벗어나세요! 그 순간부터 %d분 추격전이에요.'):format(math.floor(Config.Heist.EscapeDistance), Config.Heist.ChaseMinutes)
    end
    return ''
end

local function removeHeistBlip()
    if HeistBlip then
        RemoveBlip(HeistBlip)
        HeistBlip = nil
    end
end

local function cleanupGuards(delete)
    for _, ped in ipairs(Guards) do
        if DoesEntityExist(ped) then
            if delete and NetworkHasControlOfEntity(ped) then
                DeleteEntity(ped)
            else
                SetEntityAsNoLongerNeeded(ped)
            end
        end
    end
    Guards = {}
end

local function closeHack()
    if Hacking then
        Hacking = false
        SetNuiFocus(false, false)
        SendNUIMessage({ action = 'hackClose' })
    end
end

local function resetHeist()
    closeHack()
    Heist = nil
    Points = nil
    Drilling = false
    Looting = false
    HackState = nil
    arrivedSent = false
    removeHeistBlip()
    BNDC.HidePrompt('heist')
end

local function computePoints()
    local s = Heist.spot
    local function at(offset)
        local x, y = s.x + offset.x, s.y + offset.y
        return vector3(x, y, BNDC.GroundZ(x, y, s.z + offset.z))
    end
    local loot = {}
    for i = 1, Heist.lootCount do
        loot[i] = at(Config.Heist.LootOffsets[i])
    end
    local refined = Points ~= nil
    Points = { vault = at(Config.Heist.VaultOffset), loot = loot, refined = refined }
end

local function drawPoint(p, r, g, b)
    DrawMarker(2, p.x, p.y, p.z + 1.0, 0.0, 0.0, 0.0, 0.0, 180.0, 0.0, 0.35, 0.35, 0.35, r, g, b, 200, true, true, 2, false, nil, nil, false)
end

local function isNear(pos, p)
    return #(vector2(pos.x, pos.y) - vector2(p.x, p.y)) < 1.8 and math.abs(pos.z - p.z) < 4.0
end

--------------------------------------------------------------------------------
-- 서버에서 오는 습격 이벤트
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_ug:client:heistStart', function(data, isLeader)
    resetHeist()
    cleanupGuards(false)
    Heist = data
    Heist.stage = 1
    Heist.isLeader = isLeader
    Heist.lootTaken = {}

    HeistBlip = AddBlipForCoord(data.spot.x, data.spot.y, data.spot.z)
    SetBlipSprite(HeistBlip, 1)
    SetBlipColour(HeistBlip, 1)
    SetBlipScale(HeistBlip, 1.0)
    SetBlipRoute(HeistBlip, true)
    SetBlipRouteColour(HeistBlip, 1)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('습격 현장')
    EndTextCommandSetBlipName(HeistBlip)
    SetNewWaypoint(data.spot.x, data.spot.y)

    local who = isLeader and '파티장' or '파티원'
    BNDC.Notify(('[%s] 습격 시작! 장소: %s · 파티 %d명 (나는 %s)'):format(data.label, data.spot.label, data.partySize, who), 'primary', 10000)
    BNDC.Notify(stageMessage(1), 'primary', 10000)
end)

RegisterNetEvent('bnd_ug:client:heistStage', function(stage)
    if not Heist then return end
    Heist.stage = stage
    if stage >= 5 then
        removeHeistBlip()
        BNDC.HidePrompt('heist')
    end
    BNDC.Notify(stageMessage(stage), stage == 5 and 'error' or 'primary', 10000)
end)

RegisterNetEvent('bnd_ug:client:lootTaken', function(index)
    if Heist and Heist.lootTaken then
        Heist.lootTaken[index] = true
    end
end)

RegisterNetEvent('bnd_ug:client:heistEnd', function(success, msg)
    BNDC.Notify(msg or (success and '습격 성공!' or '습격 실패'), success and 'success' or 'error', 12000)
    cleanupGuards(not success)
    resetHeist()
end)

--------------------------------------------------------------------------------
-- 경비원
--------------------------------------------------------------------------------
local function spawnGuard(center, weapon, reinforcement)
    local models = Config.Heist.GuardModels
    local model = BNDC.LoadModel(models[math.random(#models)])
    if not model then return nil end

    local angle = math.random() * 2.0 * math.pi
    local dist = reinforcement and (30.0 + math.random() * 15.0) or (8.0 + math.random() * 12.0)
    local x = center.x + math.cos(angle) * dist
    local y = center.y + math.sin(angle) * dist
    local z = BNDC.GroundZ(x, y, center.z)

    local ped = CreatePed(4, model, x, y, z, math.random(0, 359) + 0.0, true, true)
    SetModelAsNoLongerNeeded(model)
    if not DoesEntityExist(ped) then return nil end

    SetPedRelationshipGroupHash(ped, GuardGroup)
    GiveWeaponToPed(ped, joaat(weapon), 250, false, true)
    local G = Config.GuardStats or {}
    SetPedMaxHealth(ped, G.Health or 200) SetEntityHealth(ped, G.Health or 200)
    SetPedArmour(ped, G.Armor or 50)
    SetPedAccuracy(ped, G.Accuracy or 35)
    SetPedSeeingRange(ped, G.Sight or 80.0)
    SetPedHearingRange(ped, G.Sight or 80.0)
    Entity(ped).state:set('bnd_npcDmg', G.Damage or 1.0, true)   -- 주는 피해 배율 (bnd_combat)
    SetPedDropsWeaponsWhenDead(ped, false)
    SetPedFleeAttributes(ped, 0, false)
    SetPedCombatAttributes(ped, 46, true)
    SetPedCombatAbility(ped, math.floor(G.Ability or 2))
    SetPedCombatRange(ped, 2)
    SetPedCombatMovement(ped, 2)
    SetPedKeepTask(ped, true)
    TaskCombatHatedTargetsAroundPed(ped, 80.0, 0)
    return ped
end

RegisterNetEvent('bnd_ug:client:spawnGuards', function(count, weapon, reinforcement)
    if not Heist then return end
    local center = vector3(Heist.spot.x, Heist.spot.y, Heist.spot.z)
    local spawned = {}
    for _ = 1, count do
        local ped = spawnGuard(center, weapon, reinforcement)
        if ped then
            spawned[#spawned + 1] = ped
            Guards[#Guards + 1] = ped
        end
        Wait(50)
    end
    if reinforcement then return end

    -- 처음 나온 경비원이 모두 쓰러지면 다음 단계
    CreateThread(function()
        Wait(3000)
        while Heist and Heist.stage == 2 do
            local alive = 0
            for _, ped in ipairs(spawned) do
                if DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) then
                    alive = alive + 1
                end
            end
            if alive == 0 then
                TriggerServerEvent('bnd_ug:server:guardsCleared')
                break
            end
            Wait(1000)
        end
    end)
end)

--------------------------------------------------------------------------------
-- 드릴 / 장물
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_ug:client:drillApproved', function(seconds)
    if not Heist or Drilling then return end
    Drilling = true
    BNDC.HidePrompt('heist')
    QBCore.Functions.Progressbar('bnd_ug_drill', '금고 드릴 작동 중...', seconds * 1000, false, true, {
        disableMovement = true,
        disableCarMovement = true,
        disableMouse = false,
        disableCombat = true,
    }, {
        animDict = 'anim@heists@fleeca_bank@drilling',
        anim = 'drill_straight_idle',
        flags = 1,
    }, {
        model = 'hei_prop_heist_drill',
        bone = 57005,
        coords = vector3(0.14, 0.0, -0.01),
        rotation = vector3(90.0, -90.0, 180.0),
    }, {}, function()
        Drilling = false
        TriggerServerEvent('bnd_ug:server:drillDone')
    end, function()
        Drilling = false
        TriggerServerEvent('bnd_ug:server:drillCancel')
        BNDC.Notify('드릴 설치를 멈췄어요. 다시 설치해야 해요.', 'error')
    end)
end)

--------------------------------------------------------------------------------
-- 보안 해킹 미니게임 (html/hack.html)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_ug:client:hackBegin', function(seq, showSeconds, inputSeconds)
    if not Heist or Hacking then return end
    Hacking = true
    BNDC.HidePrompt('heist')
    SetNuiFocus(true, false) -- 키보드만 화면이 받아요 (마우스 커서는 안 띄움)
    SendNUIMessage({ action = 'hack', seq = seq, show = showSeconds, seconds = inputSeconds })
    CreateThread(function()
        TaskStartScenarioInPlace(PlayerPedId(), 'WORLD_HUMAN_STAND_MOBILE', 0, true) -- 해킹 장비(폰) 만지는 동작
        while Hacking do Wait(200) end
        ClearPedTasks(PlayerPedId())
    end)
end)

RegisterNUICallback('hackResult', function(data, cb)
    if Hacking then
        Hacking = false
        SetNuiFocus(false, false)
        local inputs = type(data) == 'table' and type(data.inputs) == 'table' and data.inputs or {}
        TriggerServerEvent('bnd_ug:server:hackResult', inputs)
    end
    cb({ ok = true })
end)

RegisterNetEvent('bnd_ug:client:hackState', function(state)
    if not Heist then return end
    HackState = state
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName == GetCurrentResourceName() and Hacking then
        SetNuiFocus(false, false)
    end
end)

local function startLoot(index)
    Looting = true
    BNDC.HidePrompt('heist')
    QBCore.Functions.Progressbar('bnd_ug_loot', '장물 챙기는 중...', 8000, false, true, {
        disableMovement = true,
        disableCarMovement = true,
        disableMouse = false,
        disableCombat = true,
    }, {
        animDict = 'mini@repair',
        anim = 'fixing_a_ped',
        flags = 1,
    }, {}, {}, function()
        Looting = false
        TriggerServerEvent('bnd_ug:server:takeLoot', index)
    end, function()
        Looting = false
    end)
end

--------------------------------------------------------------------------------
-- 현장 확인 루프
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local sleep = 1000
        if Heist then
            local pos = GetEntityCoords(PlayerPedId())
            local dist = #(vector2(pos.x, pos.y) - vector2(Heist.spot.x, Heist.spot.y))

            if Heist.stage == 1 and dist < Config.Heist.ArriveDistance and not arrivedSent then
                arrivedSent = true
                TriggerServerEvent('bnd_ug:server:arrived')
                SetTimeout(5000, function() arrivedSent = false end)
            end

            -- 멀리서 한 번, 가까이 와서 땅이 다 불러와진 뒤에 한 번 더 위치를 잡아요
            if dist < 80.0 and not Points then
                computePoints()
            elseif dist < 20.0 and Points and not Points.refined then
                computePoints()
            end

            local prompt = nil
            if Points and dist < 40.0 and (Heist.stage == 3 or Heist.stage == 4) then
                sleep = 0
                if Heist.stage == 3 and not Drilling and not Hacking then
                    local mustHack = Heist.hack and HackState == nil
                    if mustHack then
                        drawPoint(Points.vault, 0, 190, 255)
                    else
                        drawPoint(Points.vault, 255, 200, 0)
                    end
                    if isNear(pos, Points.vault) then
                        prompt = mustHack and '[E] 보안 장치 해킹' or '[E] 금고 드릴 설치'
                        if IsControlJustReleased(0, 38) then
                            TriggerServerEvent(mustHack and 'bnd_ug:server:hackStart' or 'bnd_ug:server:drillStart')
                            Wait(500)
                        end
                    end
                elseif Heist.stage == 4 and not Looting then
                    for i = 1, Heist.lootCount do
                        if not Heist.lootTaken[i] then
                            local p = Points.loot[i]
                            drawPoint(p, 0, 200, 80)
                            if not prompt and isNear(pos, p) then
                                prompt = '[E] 장물 챙기기'
                                if IsControlJustReleased(0, 38) then
                                    startLoot(i)
                                end
                            end
                        end
                    end
                end
            end

            if prompt and not Drilling and not Looting and not Hacking then
                BNDC.ShowPrompt('heist', prompt)
            else
                BNDC.HidePrompt('heist')
            end
        end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- 경찰: 경보와 도주자 위치
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_ug:client:policeAlert', function(title, msg, coords, kind)
    BNDC.Notify(('[경찰 무전] %s - %s'):format(title, msg), 'police', 12000)
    TriggerEvent('chat:addMessage', {
        color = { 66, 135, 245 },
        multiline = true,
        args = { '[경찰 무전] ' .. title, msg },
    })
    PlaySoundFrontend(-1, 'TIMER_STOP', 'HUD_MINI_GAME_SOUNDSET', true)

    if coords then
        local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
        SetBlipSprite(blip, 161)
        SetBlipColour(blip, 1)
        SetBlipScale(blip, 1.2)
        SetBlipFlashes(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(title)
        EndTextCommandSetBlipName(blip)
        SetTimeout(180000, function() RemoveBlip(blip) end)
    end
end)

local function clearChaseBlips()
    for _, blip in pairs(ChaseBlips) do
        RemoveBlip(blip)
    end
    ChaseBlips = {}
end

RegisterNetEvent('bnd_ug:client:chaseBlips', function(list)
    lastChaseUpdate = GetGameTimer()
    local seen = {}
    for n, s in ipairs(list) do
        seen[s.id] = true
        local blip = ChaseBlips[s.id]
        if not blip or not DoesBlipExist(blip) then
            blip = AddBlipForCoord(s.x, s.y, s.z)
            SetBlipSprite(blip, 1)
            SetBlipColour(blip, 1)
            SetBlipScale(blip, 1.0)
            SetBlipFlashes(blip, true)
            ChaseBlips[s.id] = blip
        else
            SetBlipCoords(blip, s.x, s.y, s.z)
        end
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(('도주 용의자 %d (%d:%02d)'):format(n, math.floor(s.left / 60), s.left % 60))
        EndTextCommandSetBlipName(blip)
    end
    for id, blip in pairs(ChaseBlips) do
        if not seen[id] then
            RemoveBlip(blip)
            ChaseBlips[id] = nil
        end
    end
end)

-- 근무 종료 등으로 위치 갱신이 끊기면 지도 표시 정리
CreateThread(function()
    while true do
        Wait(5000)
        if next(ChaseBlips) and GetGameTimer() - lastChaseUpdate > 15000 then
            clearChaseBlips()
        end
    end
end)

--------------------------------------------------------------------------------
-- 도주자: 남은 시간 표시
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_ug:client:chaseStart', function(seconds)
    BNDC.InChase = true
    ChaseEndsAt = GetGameTimer() + seconds * 1000
    CreateThread(function()
        while BNDC.InChase do
            local left = math.max(0, math.floor((ChaseEndsAt - GetGameTimer()) / 1000))
            BNDC.ShowPrompt('chase', ('경찰 추격 중 · 버티기 %d:%02d'):format(math.floor(left / 60), left % 60), 'right')
            Wait(1000)
        end
        BNDC.HidePrompt('chase')
    end)
end)

RegisterNetEvent('bnd_ug:client:chaseEnd', function()
    BNDC.InChase = false
end)

--------------------------------------------------------------------------------
-- 정리
--------------------------------------------------------------------------------
AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    cleanupGuards(true)
    removeHeistBlip()
    clearChaseBlips()
end)
