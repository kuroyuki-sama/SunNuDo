local QBCore = exports['qb-core']:GetCoreObject()

local activePoints = nil
local spawnedPeds = {}
local spawnedProps = {}
local gateEntity = nil
local gateClosedHeading = 0.0
local isGateOpen = false
local isUiOpen = false

-- 3D 텍스트 렌더링 (줄바꿈은 반드시 ~n~ 태그 한 줄 문자열 사용)
local function DrawText3D(x, y, z, text)
    SetTextScale(0.35, 0.35)
    SetTextFont(4)
    SetTextProportional(1)
    SetTextColour(255, 255, 255, 240)
    SetTextEntry('STRING')
    SetTextCentre(true)
    AddTextComponentString(text)
    SetDrawOrigin(x, y, z, 0)
    DrawText(0.0, 0.0)
    local factor = (string.len(text)) / 380
    DrawRect(0.0, 0.0125 + 0.01, 0.018 + factor, 0.040, 12, 15, 22, 190)
    ClearDrawOrigin()
end

-- 모델 안전 로드 유틸
local function LoadModelSync(modelName)
    local hash = type(modelName) == 'number' and modelName or joaat(modelName)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local timeout = 0
    while not HasModelLoaded(hash) and timeout < 150 do
        Wait(20)
        timeout = timeout + 1
    end
    if not HasModelLoaded(hash) then return nil end
    return hash
end

-- 중심 좌표 기준 로컬 오프셋을 월드 좌표로 변환
local function GetOffsetWorldCoords(centerVec4, offsetVec3)
    local rad = math.rad(centerVec4.w or 0.0)
    local cosH = math.cos(rad)
    local sinH = math.sin(rad)
    local wx = centerVec4.x + (offsetVec3.x * cosH - offsetVec3.y * sinH)
    local wy = centerVec4.y + (offsetVec3.x * sinH + offsetVec3.y * cosH)
    local wz = centerVec4.z + offsetVec3.z
    return vector3(wx, wy, wz)
end

-- 기존 스폰된 엔티티(NPC, 울타리, 게이트, 프롭) 일괄 정리
local function CleanupHideoutWorld()
    for _, ped in ipairs(spawnedPeds) do
        if DoesEntityExist(ped) then
            DeleteEntity(ped)
        end
    end
    spawnedPeds = {}

    for _, obj in ipairs(spawnedProps) do
        if DoesEntityExist(obj) then
            DeleteEntity(obj)
        end
    end
    spawnedProps = {}

    if gateEntity and DoesEntityExist(gateEntity) then
        DeleteEntity(gateEntity)
    end
    gateEntity = nil
    isGateOpen = false
end

-- 소굴 지역(울타리, 자동 보안 게이트, 프롭, 4인 NPC) 전체 빌드
local function BuildHideoutWorld()
    CleanupHideoutWorld()
    if not activePoints or not activePoints.center then return end

    local center = activePoints.center
    local baseHeading = center.w or 0.0

    -- 1. 외곽 철망 펜스 스폰 (prop_fnclink_03e)
    local fenceHash = LoadModelSync(Config.GateSettings.FenceModel)
    if fenceHash then
        for _, fence in ipairs(Config.PerimeterLayout.fences) do
            local pos = GetOffsetWorldCoords(center, fence.offset)
            local obj = CreateObjectNoOffset(fenceHash, pos.x, pos.y, pos.z, false, false, false)
            if DoesEntityExist(obj) then
                SetEntityHeading(obj, (baseHeading + fence.headingOffset) % 360.0)
                FreezeEntityPosition(obj, true)
                SetEntityInvincible(obj, true)
                table.insert(spawnedProps, obj)
            end
        end
        SetModelAsNoLongerNeeded(fenceHash)
    end

    -- 2. 자동 보안 게이트 스폰 (prop_fnclink_03gate1)
    local gateHash = LoadModelSync(Config.GateSettings.GateModel)
    if gateHash then
        local gateCfg = Config.PerimeterLayout.gate
        local gPos = GetOffsetWorldCoords(center, gateCfg.offset)
        local gObj = CreateObjectNoOffset(gateHash, gPos.x, gPos.y, gPos.z, false, false, false)
        if DoesEntityExist(gObj) then
            gateClosedHeading = (baseHeading + gateCfg.headingOffset) % 360.0
            SetEntityHeading(gObj, gateClosedHeading)
            FreezeEntityPosition(gObj, true)
            SetEntityInvincible(gObj, true)
            gateEntity = gObj
        end
        SetModelAsNoLongerNeeded(gateHash)
    end

    -- 3. 소굴 분위기 프롭 스폰 (테이블, 무기 상자, 현금 가방 등)
    for _, propCfg in ipairs(Config.AtmosphereProps) do
        local pHash = LoadModelSync(propCfg.model)
        if pHash then
            local pPos = GetOffsetWorldCoords(center, propCfg.offset)
            local pObj = CreateObjectNoOffset(pHash, pPos.x, pPos.y, pPos.z, false, false, false)
            if DoesEntityExist(pObj) then
                SetEntityHeading(pObj, (baseHeading + propCfg.headingOffset) % 360.0)
                FreezeEntityPosition(pObj, true)
                SetEntityInvincible(pObj, true)
                table.insert(spawnedProps, pObj)
            end
            SetModelAsNoLongerNeeded(pHash)
        end
    end

    -- 4. 상주 NPC 4인 스폰 (한실장, 강실장, 진사장, 장씨)
    for _, npcCfg in ipairs(Config.HideoutNpcs) do
        local pt = activePoints[npcCfg.key]
        if pt then
            local pedHash = LoadModelSync(npcCfg.pedModel)
            if pedHash then
                local ped = CreatePed(4, pedHash, pt.x, pt.y, pt.z - 1.0, pt.w or 0.0, false, true)
                if DoesEntityExist(ped) then
                    SetEntityHeading(ped, pt.w or 0.0)
                    FreezeEntityPosition(ped, true)
                    SetEntityInvincible(ped, true)
                    SetBlockingOfNonTemporaryEvents(ped, true)
                    if npcCfg.scenario then
                        TaskStartScenarioInPlace(ped, npcCfg.scenario, 0, true)
                    end
                    table.insert(spawnedPeds, ped)
                end
                SetModelAsNoLongerNeeded(pedHash)
            end
        end
    end
end

-- 보안 게이트 자동 개폐 애니메이션
local function TriggerSecurityGateOpen()
    if not gateEntity or not DoesEntityExist(gateEntity) then return end
    if isGateOpen then return end
    isGateOpen = true

    CreateThread(function()
        local targetHeading = (gateClosedHeading + 95.0) % 360.0
        for i = 1, 20 do
            if not gateEntity or not DoesEntityExist(gateEntity) then return end
            local current = GetEntityHeading(gateEntity)
            local nextH = current + (95.0 / 20.0)
            SetEntityHeading(gateEntity, nextH % 360.0)
            Wait(15)
        end
        SetEntityHeading(gateEntity, targetHeading)

        Wait(Config.GateSettings.AutoOpenDuration)

        for i = 1, 20 do
            if not gateEntity or not DoesEntityExist(gateEntity) then
                isGateOpen = false
                return
            end
            local current = GetEntityHeading(gateEntity)
            local nextH = current - (95.0 / 20.0)
            SetEntityHeading(gateEntity, nextH % 360.0)
            Wait(15)
        end
        if gateEntity and DoesEntityExist(gateEntity) then
            SetEntityHeading(gateEntity, gateClosedHeading)
        end
        isGateOpen = false
    end)
end

-- 서버로부터 최신 좌표 테이블 받아 스폰 초기화
local function FetchAndBuildHideout()
    QBCore.Functions.TriggerCallback('bnd_hideout:server:GetPoints', function(points)
        activePoints = points or Config.DefaultPoints
        BuildHideoutWorld()
    end)
end

-- 소굴 NUI 열기 / 닫기
local function OpenHideoutUI(initialTab)
    if isUiOpen then return end
    QBCore.Functions.TriggerCallback('bnd_hideout:server:GetHideoutData', function(data)
        if not data or not data.authorized then
            QBCore.Functions.Notify('보안 등급 미달: 3등급 시민 이상만 이용할 수 있습니다.', 'error')
            return
        end
        isUiOpen = true
        SetNuiFocus(true, true)
        SendNUIMessage({
            action = 'open',
            tab = initialTab or 'gang',
            payload = data
        })
    end)
end

local function CloseHideoutUI()
    if not isUiOpen then return end
    isUiOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

-- 리소스 시작 / 종료 / 플레이어 로드
AddEventHandler('onResourceStart', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    FetchAndBuildHideout()
end)

AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    CloseHideoutUI()
    CleanupHideoutWorld()
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    FetchAndBuildHideout()
end)

-- /hideoutpoint 실시간 좌표 동기화 수신
RegisterNetEvent('bnd_hideout:client:UpdatePoints', function(updatedPoints)
    activePoints = updatedPoints
    BuildHideoutWorld()
end)

local function TalkToHideoutNpc(npcCfg, ped)
    if GetResourceState('bnd_npc') ~= 'started' or not ped or not DoesEntityExist(ped) then
        OpenHideoutUI(npcCfg.tab)
        return
    end

    exports.bnd_npc:Talk({
        ped = ped,
        name = npcCfg.name,
        text = npcCfg.greeting or (npcCfg.name .. '이(가) 당신을 바라봅니다.'),
        speech = false,
        options = {
            { id = 'work', label = npcCfg.menuLabel or '업무 보기', icon = npcCfg.icon or 'info' },
            { id = 'exit', label = '나가기', icon = 'exit' },
        },
    }, function(id)
        if id == 'work' then
            SetTimeout(250, function()
                if npcCfg.key == 'gang' and GetResourceState('bnd_underground') == 'started' then
                    TriggerEvent('bnd_ug:client:openMenu')
                else
                    OpenHideoutUI(npcCfg.tab)
                end
            end)
        end
    end)
end

-- 메인 상호작용 루프 (보안 게이트 자동 개폐 + 4인 NPC 상호작용)
CreateThread(function()
    while true do
        local sleep = 1000
        if activePoints and activePoints.center then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)

            -- 1. 보안 게이트 상호작용
            local gateCoords = gateEntity and DoesEntityExist(gateEntity) and GetEntityCoords(gateEntity) or GetOffsetWorldCoords(activePoints.center, Config.PerimeterLayout.gate.offset)
            local distGate = #(pos - gateCoords)
            if distGate < Config.GateSettings.DrawDist then
                sleep = 0
                if distGate < Config.GateSettings.InteractDist then
                    local gateLabel = isGateOpen and '[보안 게이트 개방됨]~n~통과 가능' or '[E] 보안 게이트 인증~n~[3등급 시민 전용]'
                    DrawText3D(gateCoords.x, gateCoords.y, gateCoords.z + 1.25, gateLabel)
                    if not isGateOpen and IsControlJustReleased(0, 38) then -- E
                        QBCore.Functions.TriggerCallback('bnd_hideout:server:CheckAccess', function(allowed, reason)
                            if allowed then
                                QBCore.Functions.Notify('3등급 시민 인증 완료. 보안 게이트가 개방됩니다.', 'success')
                                TriggerSecurityGateOpen()
                            else
                                QBCore.Functions.Notify(reason or '출입 거부: 3등급 시민 전용 구역입니다.', 'error')
                            end
                        end)
                    end
                end
            end

            -- 2. 상주 NPC 4인 상호작용
            if not isUiOpen then
                for _, npcCfg in ipairs(Config.HideoutNpcs) do
                    local pt = activePoints[npcCfg.key]
                    if pt then
                        local npcPos = vector3(pt.x, pt.y, pt.z)
                        local distNpc = #(pos - npcPos)
                        if distNpc < 8.0 then
                            sleep = 0
                            if distNpc < 2.3 then
                                DrawText3D(pt.x, pt.y, pt.z + 1.05, npcCfg.prompt)
                                if IsControlJustReleased(0, 38) then -- E
                                    local idx = nil
                                    for i, cfg in ipairs(Config.HideoutNpcs) do
                                        if cfg.key == npcCfg.key then
                                            idx = i
                                            break
                                        end
                                    end
                                    TalkToHideoutNpc(npcCfg, spawnedPeds[idx])
                                end
                            end
                        end
                    end
                end
            end
        end
        Wait(sleep)
    end
end)

-- NUI 콜백 등록
RegisterNUICallback('closeUI', function(_, cb)
    CloseHideoutUI()
    cb('ok')
end)

RegisterNUICallback('createGang', function(data, cb)
    TriggerServerEvent('bnd_hideout:server:CreateGang', data)
    cb('ok')
end)

RegisterNUICallback('inviteMember', function(data, cb)
    TriggerServerEvent('bnd_hideout:server:InviteMember', data)
    cb('ok')
end)

RegisterNUICallback('startPveBriefing', function(data, cb)
    TriggerServerEvent('bnd_hideout:server:StartPveBriefing', data)
    cb('ok')
end)

RegisterNUICallback('launderMoney', function(data, cb)
    TriggerServerEvent('bnd_hideout:server:LaunderMoney', data)
    cb('ok')
end)

RegisterNUICallback('buyMarketItem', function(data, cb)
    TriggerServerEvent('bnd_hideout:server:BuyBlackMarketItem', data)
    cb('ok')
end)

RegisterNetEvent('bnd_hideout:client:SyncData', function(updatedData)
    if isUiOpen and updatedData then
        SendNUIMessage({
            action = 'sync',
            payload = updatedData
        })
    end
end)
