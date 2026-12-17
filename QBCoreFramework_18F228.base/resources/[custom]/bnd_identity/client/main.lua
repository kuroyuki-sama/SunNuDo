local QBCore = exports['qb-core']:GetCoreObject()

local Known = {}        -- [플레이어 번호] = { name, badge }
local TagsOn = true
local IsAdmin = false
local Shots = {}        -- [보여준 사람 번호] = 얼굴 사진 핸들
local LastSent = false
local CardProp = nil
local Holding = false
local ActiveCards = {}  -- [보여준 사람 번호] = 사라지는 시각 (머리 위 신분증)

RegisterNetEvent('QBCore:Client:UpdateObject', function()
    QBCore = exports['qb-core']:GetCoreObject()
end)

--------------------------------------------------------------------------------
-- 아는 사람 목록
--------------------------------------------------------------------------------
local function civ() return Config.TagFor(nil, nil) end
local function asTag(b) if type(b) == 'table' then return b end return civ() end

-- 내 이름표 (서버가 정한 것: 그룹 계급 · 사업체 이름 등) · 직업 · 갱이 바뀌면 다시 와요
local MyBadge = nil
RegisterNetEvent('bnd_id:client:myBadge', function(b) MyBadge = type(b) == 'table' and b or nil end)
RegisterNetEvent('QBCore:Client:OnJobUpdate', function() MyBadge = nil end)
RegisterNetEvent('QBCore:Client:OnGangUpdate', function() MyBadge = nil end)

RegisterNetEvent('bnd_id:client:knownList', function(list)
    Known = {}
    for id, v in pairs(list or {}) do
        if type(v) == 'table' then Known[tonumber(id)] = { name = v.name, badge = asTag(v.badge) } else Known[tonumber(id)] = { name = v, badge = civ() } end
    end
end)

RegisterNetEvent('bnd_id:client:known', function(serverId, name, badge)
    Known[tonumber(serverId)] = { name = name, badge = asTag(badge) }
end)

RegisterNetEvent('bnd_id:client:forget', function(serverId)
    Known[tonumber(serverId)] = nil
end)

RegisterNetEvent('bnd_id:client:unknown', function(serverId)
    Known[tonumber(serverId)] = nil
end)

local function refresh()
    TriggerServerEvent('bnd_id:server:requestKnown')
    QBCore.Functions.TriggerCallback('bnd_id:server:isAdmin', function(admin) IsAdmin = admin == true end)
end

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() SetTimeout(2000, refresh) end)
CreateThread(function()
    Wait(2000)
    refresh()
end)

--------------------------------------------------------------------------------
-- 신분증 꺼내기 (K): 손에 신분증을 들고, 3m 안 사람들에게 보여요
--------------------------------------------------------------------------------
local function putAwayCard()
    Holding = false
    if CardProp and DoesEntityExist(CardProp) then DeleteEntity(CardProp) end
    CardProp = nil
    StopAnimTask(PlayerPedId(), 'paper_1_rcm_alt1-8', 'player_one_dual-8', 2.0)
end

local function holdCard()
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then return end
    putAwayCard()
    -- 신분증을 앞으로 내밀어 보여주는 동작 + 손에 든 카드
    local dict, anim = 'paper_1_rcm_alt1-8', 'player_one_dual-8'
    RequestAnimDict(dict)
    local model = GetHashKey('prop_franklin_dl')
    RequestModel(model)
    local t = GetGameTimer() + 5000
    while (not HasAnimDictLoaded(dict) or not HasModelLoaded(model)) and GetGameTimer() < t do Wait(10) end
    if HasModelLoaded(model) then
        local c = GetEntityCoords(ped)
        CardProp = CreateObject(model, c.x, c.y, c.z + 0.2, true, true, false)
        SetEntityCollision(CardProp, false, false)
        AttachEntityToEntity(CardProp, ped, GetPedBoneIndex(ped, 57005), 0.10, 0.02, -0.03, -90.0, 170.0, 79.0, true, true, false, true, 1, true)
        SetModelAsNoLongerNeeded(model)
    end
    if HasAnimDictLoaded(dict) then
        TaskPlayAnim(ped, dict, anim, 3.0, 3.0, -1, 49, 0, false, false, false)
        -- 걷거나 다른 동작에 끊기면 다시 틀어요
        CreateThread(function()
            Wait(300)
            while Holding do
                local p = PlayerPedId()
                if not IsEntityPlayingAnim(p, dict, anim, 3) and not IsPedInAnyVehicle(p, false) then TaskPlayAnim(p, dict, anim, 3.0, 3.0, -1, 49, 0, false, false, false) end
                Wait(300)
            end
        end)
    end
    Holding = true
    local untilAt = GetGameTimer() + Config.CardSeconds * 1000
    CreateThread(function()
        while Holding and GetGameTimer() < untilAt do Wait(200) end
        if Holding then putAwayCard() end
    end)
end

local function showId()
    if IsNuiFocused() then return end
    if not LocalPlayer.state.isLoggedIn then return end
    holdCard()
    TriggerServerEvent('bnd_id:server:show')
end

RegisterCommand('showid', showId, false)
RegisterCommand('+bnd_showid', showId, false)
RegisterCommand('-bnd_showid', function() end, false)
RegisterKeyMapping('+bnd_showid', '신분증 꺼내기 (선누도)', 'keyboard', Config.ShowKey)

--------------------------------------------------------------------------------
-- 신분증 카드 화면 (위쪽에 여러 장)
--------------------------------------------------------------------------------
local function dropShot(id)
    if Shots[id] then
        UnregisterPedheadshot(Shots[id])
        Shots[id] = nil
    end
end

local function closeCards()
    SendNUIMessage({ action = 'closeCards' })
    ActiveCards = {}
    for id in pairs(Shots) do dropShot(id) end
    if Holding then putAwayCard() end
end

RegisterNetEvent('bnd_id:client:card', function(card, fromId)
    fromId = tonumber(fromId)
    dropShot(fromId)
    local photo = nil
    local player = GetPlayerFromServerId(fromId)
    if player ~= -1 then
        local handle = RegisterPedheadshot(GetPlayerPed(player))
        local timeout = GetGameTimer() + 2000
        while not (IsPedheadshotReady(handle) and IsPedheadshotValid(handle)) and GetGameTimer() < timeout do Wait(50) end
        if IsPedheadshotReady(handle) and IsPedheadshotValid(handle) then
            local txd = GetPedheadshotTxdString(handle)
            photo = ('https://nui-img/%s/%s'):format(txd, txd)
            Shots[fromId] = handle
        else
            UnregisterPedheadshot(handle)
        end
    end
    PlaySoundFrontend(-1, 'Highlight_Accept', 'DLC_HEIST_PLANNING_BOARD_SOUNDS', true)
    ActiveCards[fromId] = GetGameTimer() + Config.CardSeconds * 1000
    SendNUIMessage({ action = 'card', id = fromId, card = card, photo = photo, seconds = Config.CardSeconds,
        mine = fromId == GetPlayerServerId(PlayerId()), closeKey = Config.CloseKey, scale = Config.CardScale })
    SetTimeout((Config.CardSeconds + 1) * 1000, function() dropShot(fromId) end)
end)

RegisterCommand('+bnd_closeid', function()
    if not IsNuiFocused() then closeCards() end
end, false)
RegisterCommand('-bnd_closeid', function() end, false)
RegisterKeyMapping('+bnd_closeid', '신분증 닫기 (선누도)', 'keyboard', Config.CloseKey)

--------------------------------------------------------------------------------
-- 이름표: 신분증을 본 사람만 이름 + 배지가 보여요 (모르는 사람은 아무것도 안 보임)
--------------------------------------------------------------------------------
RegisterCommand('tags', function()
    TagsOn = not TagsOn
    QBCore.Functions.Notify(TagsOn and '이름표를 켰어요.' or '이름표를 껐어요.', 'primary')
end, false)

-- 카메라에서 머리까지 벽 · 건물 · 물건에 가리는지 (가리면 이름표를 숨겨요)
local LosCache = {}   -- [서버 번호] = { at, ok }
function visibleFromCamera(ped, me, sid)
    local now = GetGameTimer()
    local c = LosCache[sid]
    if c and now - c.at < 150 then return c.ok end
    local cam = GetFinalRenderedCamCoord()
    local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0) + vector3(0.0, 0.0, 0.25)
    -- 1 = 지형 · 건물, 16 = 물건 (사람 · 차는 무시)
    local ray = StartExpensiveSynchronousShapeTestLosProbe(cam.x, cam.y, cam.z, head.x, head.y, head.z, 1 + 16, ped == me and me or ped, 7)
    local _, hit = GetShapeTestResult(ray)
    local ok = hit ~= 1
    if ok and ped ~= me then ok = HasEntityClearLosToEntity(me, ped, 17) end
    LosCache[sid] = { at = now, ok = ok }
    return ok
end


-- 차 · 지하철 안 이름표 자리
--   지하철처럼 타는 사람 위치가 차량 바닥(가운데)으로 잡히는 탈것이 있어서,
--   1) 앉은 좌석 뼈 위치 → 2) 지하철이면 운전석(앞쪽) → 3) 머리 뼈 순서로 찾아요
local SEAT_BONES = { [-1] = 'seat_dside_f', [0] = 'seat_pside_f', [1] = 'seat_dside_r', [2] = 'seat_pside_r' }
local function seatOf(veh, ped)
    for i = -1, GetVehicleMaxNumberOfPassengers(veh) - 1 do
        if GetPedInVehicleSeat(veh, i) == ped then return i end
    end
    return -1
end
function seatTagPos(ped)
    local veh = GetVehiclePedIsIn(ped, false)
    if veh ~= 0 then
        local seat = seatOf(veh, ped)
        local isTrain = GetVehicleClass(veh) == 21
        local bone = SEAT_BONES[seat] and GetEntityBoneIndexByName(veh, SEAT_BONES[seat]) or -1
        if bone ~= -1 and not isTrain then
            local p = GetWorldPositionOfEntityBone(veh, bone)
            return vector3(p.x, p.y, p.z + 0.62 + Config.TagHeadCar)
        end
        if isTrain then
            -- 지하철: 기관사는 맨 앞 운전석 위, 승객은 그 사람 자리 위
            local mn, mx = GetModelDimensions(GetEntityModel(veh))
            local y = seat == -1 and (mx.y - 2.2) or 0.0
            local p = GetOffsetFromEntityInWorldCoords(veh, 0.0, y, mn.z + (mx.z - mn.z) * 0.62)
            return vector3(p.x, p.y, p.z + Config.TagHeadCar)
        end
    end
    local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
    return vector3(head.x, head.y, head.z + Config.TagHeadCar)
end

local Smooth = {}   -- 이름표 위치 (부드럽게 따라가기)
local Bubbles = {}  -- [플레이어 번호] = { t = 말, u = 사라지는 시각 } (bnd_chat 채팅 말풍선)

RegisterNetEvent('bnd_chat:client:say', function(sid, _, text)
    Bubbles[tonumber(sid)] = { t = tostring(text or ''), u = GetGameTimer() + (Config.BubbleSeconds or 7) * 1000 }
end)

CreateThread(function()
    local lastSend = 0
    while true do
        local sleep = 500
        if TagsOn and not IsPauseMenuActive() then
            local me = PlayerPedId()
            local myPos = GetEntityCoords(me)
            local now = GetGameTimer()
            local list = {}
            for _, player in ipairs(GetActivePlayers()) do
                if player ~= PlayerId() or Config.ShowSelf then
                    local sid = GetPlayerServerId(player)
                    local k = Known[sid]
                    if player == PlayerId() then
                        -- 내 이름표 (내 이름 · 소속은 늘 알고 있으니까)
                        local pd = QBCore.Functions.GetPlayerData() or {}
                        local ci = pd.charinfo or {}
                        k = { name = (ci.lastname or '') .. (ci.firstname or ''), badge = MyBadge or Config.TagFor(pd.job, pd.gang) }
                    end
                    local cardOn = ActiveCards[sid] and ActiveCards[sid] > now
                    if ActiveCards[sid] and not cardOn then ActiveCards[sid] = nil end
                    local bub = Bubbles[sid]
                    if bub and bub.u <= now then Bubbles[sid] = nil bub = nil end
                    if k or cardOn or bub or (Config.AdminSeeIds and IsAdmin) then
                        local ped = GetPlayerPed(player)
                        local d = #(GetEntityCoords(ped) - myPos)
                        local range = math.max(k and Config.Distance or 0, cardOn and Config.CardDistance or 0, bub and (Config.BubbleDistance or 20.0) or 0, (Config.AdminSeeIds and IsAdmin) and Config.Distance or 0)
                        if d <= range and IsEntityVisible(ped) and visibleFromCamera(ped, me, sid) then
                            -- 머리 뼈 대신 몸 중심 + 고정 높이에 붙여요 (걷거나 고개를 돌려도 안 흔들려요)
                            -- 그리고 위치를 부드럽게 따라가게 해요
                            local cur
                            if IsPedInAnyVehicle(ped, false) then
                                -- 차 · 지하철 안: 차 위치가 아니라 앉은 사람 머리 위에 (차 안에선 머리가 거의 안 흔들려서 바로 따라가요)
                                cur = seatTagPos(ped)
                                Smooth[sid] = nil
                            else
                                local root = GetEntityCoords(ped)
                                local h = Config.TagHeight
                                if IsPedDucking(ped) or GetPedStealthMovement(ped) then h = h - 0.25 end
                                local target = vector3(root.x, root.y, root.z + h)
                                local prev = Smooth[sid]
                                cur = (prev and #(prev - target) < 3.0) and (prev + (target - prev) * Config.TagSmooth) or target
                                Smooth[sid] = cur
                            end
                            local onScreen, sx, sy = GetScreenCoordFromWorldCoord(cur.x, cur.y, cur.z)
                            if onScreen then
                                list[#list + 1] = {
                                    id = sid, x = sx, y = sy, d = d,
                                    name = k and k.name or nil, badge = k and k.badge or nil,
                                    talk = Config.ShowTalking and NetworkIsPlayerTalking(player) or false,
                                    showId = Config.AdminSeeIds and IsAdmin,
                                    card = cardOn or nil,
                                    bubble = bub and bub.t or nil,
                                }
                            end
                        end
                    end
                end
            end
            if #list > 0 then
                sleep = 0
                if now - lastSend > 15 then
                    lastSend = now
                    SendNUIMessage({ action = 'tags', list = list })
                    LastSent = true
                end
            elseif LastSent then
                SendNUIMessage({ action = 'tags', list = {} })
                LastSent = false
            end
        elseif LastSent then
            SendNUIMessage({ action = 'tags', list = {} })
            LastSent = false
        end
        Wait(sleep)
    end
end)

-- 직업이 바뀌면 다시 받아오기
CreateThread(function()
    while true do
        Wait(60000)
        if LocalPlayer.state.isLoggedIn then TriggerServerEvent('bnd_id:server:requestKnown') end
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    for id in pairs(Shots) do dropShot(id) end
    putAwayCard()
end)
