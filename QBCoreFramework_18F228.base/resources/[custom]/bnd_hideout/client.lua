local QBCore = exports['qb-core']:GetCoreObject()

local activePoints = nil
local spawnedPeds = {}
local pedByKey = {}   -- NPC key → ped (중간에 하나가 안 생겨도 대화 상대가 어긋나지 않게)
local spawnedProps = {}
local gateEntity = nil
local gateClosedHeading = 0.0
local isGateOpen = false
local isUiOpen = false

-- 3D 텍스트: GTA 글꼴에는 한글이 없어서 깨져요 → bnd_label (Pretendard) 로 그려요 (개발 규칙 6)
-- 설정의 '~n~' 줄바꿈은 ' · ' 로 바꿔서 한 줄로 보여요
-- [E] 안내: 시청 NPC 처럼 화면 왼쪽 qb-core 안내창으로 (머리 위 글자 대신)
--   그리는 곳에서 매 프레임 hint(글자) 를 부르면, 안 부르게 되면 알아서 사라져요
local HintText, HintAt, HintShown = nil, 0, nil
local function hint(text)
    HintText = tostring(text or ''):gsub('~n~', ' · ')
    HintAt = GetGameTimer()
end
CreateThread(function()
    while true do
        local want = (HintText and GetGameTimer() - HintAt < 250) and HintText or nil
        if want and GetResourceState('bnd_npc') == 'started' and (exports.bnd_npc:IsTalking() or exports.bnd_npc:IsPanelOpen()) then want = nil end   -- 대화 중엔 숨겨요
        if want ~= HintShown then
            if want then exports['qb-core']:DrawText(want, 'left') else exports['qb-core']:HideText() end
            HintShown = want
        end
        Wait(100)
    end
end)
AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() and HintShown then exports['qb-core']:HideText() end end)
local function DrawText3D(x, y, z, text) hint(text) end   -- 예전 이름 그대로 (이제 머리 위 글자 대신 안내창)

--------------------------------------------------------------------------------
-- 지도 표시: 갱단 조직원에게만 보여요 (갱단이 없으면 지도에 안 나와요)
--------------------------------------------------------------------------------
local hideoutBlip = nil
local function myGang()
    local pd = QBCore.Functions.GetPlayerData() or {}
    local g = pd.gang or {}
    return g.name
end
local function RefreshGangBlip(gangName)
    gangName = gangName or myGang()
    local B = Config.GangBlip or {}
    local show = B.Enabled ~= false and gangName and gangName ~= 'none' and activePoints and activePoints.center
    if not show then
        if hideoutBlip and DoesBlipExist(hideoutBlip) then RemoveBlip(hideoutBlip) end
        hideoutBlip = nil
        return
    end
    local c = activePoints.center
    if hideoutBlip and DoesBlipExist(hideoutBlip) then
        SetBlipCoords(hideoutBlip, c.x, c.y, c.z)
        return
    end
    hideoutBlip = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(hideoutBlip, B.Sprite or 84)
    SetBlipColour(hideoutBlip, B.Colour or 1)
    SetBlipScale(hideoutBlip, B.Scale or 0.85)
    SetBlipAsShortRange(hideoutBlip, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(B.Name or '언더그라운드')
    EndTextCommandSetBlipName(hideoutBlip)
end
RegisterNetEvent('QBCore:Client:OnGangUpdate', function(gang) RefreshGangBlip(gang and gang.name or 'none') end)
RegisterNetEvent('QBCore:Client:OnPlayerUnload', function() RefreshGangBlip('none') end)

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
    pedByKey = {}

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
local buildToken = 0
local function BuildHideoutWorld()
    buildToken = buildToken + 1
    local myToken = buildToken
    CleanupHideoutWorld()
    if not activePoints or not activePoints.center then return end

    local center = activePoints.center
    local baseHeading = center.w or 0.0

    -- 1~3 은 예전 밖 공장 소굴 (Config.OutdoorBuild = true 일 때만). 지금은 클럽하우스 실내라 NPC 만 깔아요
    if Config.OutdoorBuild then
    -- 1. 외곽 철망 펜스 스폰 (prop_fnclink_03e)
    local fenceHash = LoadModelSync(Config.GateSettings.FenceModel)
    if myToken ~= buildToken then return end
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
    if myToken ~= buildToken then return end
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
        if myToken ~= buildToken then return end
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

    end -- Config.OutdoorBuild

    -- 4. 상주 NPC 4인 스폰 (한실장, 강실장, 진사장, 장씨)
    for _, npcCfg in ipairs(Config.HideoutNpcs) do
        local pt = activePoints[npcCfg.key]
        if pt then
            local pedHash = LoadModelSync(npcCfg.pedModel)
            if myToken ~= buildToken then return end -- 그사이 새로 짓기 시작했으면 이 판은 그만 (새 판이 정리하고 다시 지어요)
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
                    pedByKey[npcCfg.key] = ped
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
        RefreshGangBlip()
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
    if hideoutBlip and DoesBlipExist(hideoutBlip) then RemoveBlip(hideoutBlip) end
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    FetchAndBuildHideout()
end)

-- /hideoutpoint 실시간 좌표 동기화 수신
RegisterNetEvent('bnd_hideout:client:UpdatePoints', function(updatedPoints)
    activePoints = updatedPoints
    BuildHideoutWorld()
    RefreshGangBlip()
end)

local function won(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    local r = s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    if r:sub(1, 1) == ',' then r = r:sub(2) end
    return r .. '원'
end

-- 강실장: 인사 → [습격 작전 보기] → 작전 설명 창 (조건 · 보상 · 설명)
local function pveTalk(npcCfg, ped, data)
    local ops = data.operations or {}
    exports.bnd_npc:Talk({
        ped = ped, name = npcCfg.name, speech = false,
        text = #ops > 0 and (npcCfg.greeting or '오늘 들어온 작전이에요.') or '지금은 들어온 작전이 없어요.',
        options = {
            { id = 'ops', label = npcCfg.menuLabel or '습격 작전 보기', icon = 'job', disabled = #ops == 0 },
            { id = 'exit', label = '나가기', icon = 'exit' },
        },
    }, function(id)
        if id ~= 'ops' then return end
        SetTimeout(300, function()
            local items = {}
            for _, op in ipairs(ops) do
                items[#items + 1] = {
                    id = op.id, title = op.title,
                    meta = ('%s · %d명 이상'):format(op.difficulty or '보통', tonumber(op.minMembers) or 1),
                    desc = op.description, reward = op.rewardText, rows = op.rows or {},
                    section = '작전 시작 조건',
                }
            end
            exports.bnd_npc:Panel({
                title = '습격 작전', icon = 'job',
                desc = '크루(파티)와 함께 할 작전을 고르세요. 파티장이 수락하면 파티원 모두 같이 들어가요.',
                items = items,
                info = '조건이 모두 충족돼야 수락할 수 있어요.',
                buttons = { { id = 'accept', label = '작전 수락', primary = true }, { id = 'cancel', label = '취소' } },
            }, function(b, d)
                if b == 'accept' and d.item then TriggerServerEvent('bnd_hideout:server:StartPveBriefing', { opId = d.item }) end
            end)
        end)
    end)
end

-- 장씨: 암시장 (다른 NPC 와 같은 대화 화면)
local function marketTalk(npcCfg, ped, data)
    local items = data.marketItems or {}
    local function cur(it) return it.currency == 'dirty_money' and '검은돈' or '현금' end
    local mainText = npcCfg.greeting or '찾는 물건이 있으면 조용히 말하세요.'
    local cat, sel = nil, nil   -- 고른 분류 · 고른 물건
    local function catOpts()
        local o = {}
        for _, c in ipairs(Config.MarketCats) do if Config.MarketMaterials or not c.bulk then o[#o + 1] = { id = 'cat:' .. c.id, label = c.label, icon = 'store' } end end
        o[#o + 1] = { id = 'exit', label = '나가기', icon = 'exit' }
        return o
    end
    local function itemOpts()
        local o = {}
        for i, it in ipairs(items) do
            if (it.cat or 'gear') == cat.id then o[#o + 1] = { id = 'it' .. i, label = ('%s · %s %s'):format(it.name, cur(it), won(it.price)), icon = 'cart' } end
        end
        o[#o + 1] = { id = 'back', label = '뒤로', icon = 'back' }
        return o
    end
    exports.bnd_npc:Talk({ ped = ped, name = npcCfg.name, text = mainText, speech = false, options = catOpts() }, function(id)
        id = tostring(id or '')
        if sel then
            local n = tonumber(id:match('^buy(%d+)$'))
            if n then TriggerServerEvent('bnd_hideout:server:BuyBlackMarketItem', { itemId = sel.id, qty = n }) end
            sel = nil
            exports.bnd_npc:Say(n and '또 필요한 거 있어요?' or '천천히 골라 보세요.', itemOpts())
            return true
        end
        if cat then
            local it = items[tonumber(id:match('^it(%d+)$')) or 0]
            if it then
                sel = it
                local o = { { id = 'buy1', label = ('1개 사기 · %s'):format(won(it.price)), icon = 'money' } }
                local n = Config.MarketBulk
                if cat.bulk then o[#o + 1] = { id = 'buy' .. n, label = ('%d개 사기 · %s'):format(n, won(it.price * n)), icon = 'money' } end
                o[#o + 1] = { id = 'back', label = '뒤로', icon = 'back' }
                exports.bnd_npc:Say(('%s\n%s · 1개 %s'):format(it.description or it.name, cur(it), won(it.price)), o)
                return true
            end
            if id ~= 'back' then return end
            cat = nil
            exports.bnd_npc:Say(mainText, catOpts())
            return true
        end
        for _, c in ipairs(Config.MarketCats) do
            if id == 'cat:' .. c.id then
                cat = c
                exports.bnd_npc:Say('천천히 골라 보세요.', itemOpts())
                return true
            end
        end
    end)
end

local function TalkToHideoutNpc(npcCfg, ped)
    if GetResourceState('bnd_npc') ~= 'started' or not ped or not DoesEntityExist(ped) then
        OpenHideoutUI(npcCfg.tab)
        return
    end
    -- 한실장: 언더그라운드 브로커 메뉴 (같은 대화 화면)
    if npcCfg.key == 'gang' and GetResourceState('bnd_underground') == 'started' then
        TriggerEvent('bnd_ug:client:openMenu')
        return
    end
    QBCore.Functions.TriggerCallback('bnd_hideout:server:GetHideoutData', function(data)
        if not data or not data.authorized then
            QBCore.Functions.Notify('보안 등급 미달: 3등급 시민 이상만 이용할 수 있습니다.', 'error')
            return
        end
        if npcCfg.key == 'pve' then return pveTalk(npcCfg, ped, data) end
        if npcCfg.key == 'market' then return marketTalk(npcCfg, ped, data) end
        exports.bnd_npc:Talk({
            ped = ped, name = npcCfg.name, speech = false,
            text = npcCfg.greeting or (npcCfg.name .. '이(가) 당신을 바라봅니다.'),
            options = { { id = 'work', label = npcCfg.menuLabel or '업무 보기', icon = npcCfg.icon or 'info' }, { id = 'exit', label = '나가기', icon = 'exit' } },
        }, function(id)
            if id == 'work' then SetTimeout(250, function() OpenHideoutUI(npcCfg.tab) end) end
        end)
    end)
end

-- 메인 상호작용 루프 (보안 게이트 자동 개폐 + 4인 NPC 상호작용)
CreateThread(function()
    while true do
        local sleep = 1000
        if activePoints and activePoints.center then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)

            -- 1. 보안 게이트 상호작용 (예전 밖 소굴일 때만. 지금은 bnd_portal 문이 출입을 확인해요)
            if Config.OutdoorBuild then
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

            end -- Config.OutdoorBuild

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
                                    HintText = nil
                                    TalkToHideoutNpc(npcCfg, pedByKey[npcCfg.key])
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
