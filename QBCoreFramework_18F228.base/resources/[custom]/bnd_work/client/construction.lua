local QBCore = exports['qb-core']:GetCoreObject()
local C = Config.Construction

local carrying = false
local prop = nil
local lastQuota = nil
local routeBlip = nil

local function vec(v) return vector3(v.x, v.y, v.z) end
local function hubPos() local h = WorkPlace('construction').hub return h and vector3(h.x, h.y, h.z) or nil end
local function stage() return (lastQuota and lastQuota.stage) or 1 end

local function nearestSpot(pos)
    for i, s in ipairs(C.InstallSpots) do
        if #(pos - vec(s)) <= C.Range then return i end
    end
    return nil
end

-- 다음 설치 위치 (방향 안내용)
local function nextSpot()
    local n = lastQuota and lastQuota.done2 or 0
    return (n % #C.InstallSpots) + 1
end

local function refreshNui()
    SendNUIMessage({ action = lastQuota and 'quota' or 'quotaHide', data = lastQuota })
end

local function playCarry(ped)
    RequestAnimDict(C.CarryDict)
    local t = GetGameTimer() + 3000
    while not HasAnimDictLoaded(C.CarryDict) and GetGameTimer() < t do Wait(10) end
    TaskPlayAnim(ped, C.CarryDict, C.CarryAnim, 8.0, -8.0, -1, 49, 0.0, false, false, false)
end

local function clearCarry()
    carrying = false
    if prop and DoesEntityExist(prop) then DeleteEntity(prop) end
    prop = nil
    ClearPedTasks(PlayerPedId())
end

local function attachProp(model)
    local hash = joaat(model)
    RequestModel(hash)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(50) end
    if not HasModelLoaded(hash) then return QBCore.Functions.Notify('자재를 불러오지 못했어요.', 'error') end

    local ped = PlayerPedId()
    local obj = CreateObject(hash, 0.0, 0.0, 0.0, true, true, false)
    local o = C.CarryOffset
    AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, C.CarryBone),
        o[1], o[2], o[3], o[4], o[5], o[6], true, true, false, true, 1, true)
    SetModelAsNoLongerNeeded(hash)
    prop = obj
    carrying = true
    playCarry(ped)
    refreshNui()
    return true
end

local function pickup()
    if not IsModelValid(joaat(C.Model)) then
        return QBCore.Functions.Notify('자재 모델(' .. C.Model .. ')이 없어요. config.lua를 확인하세요.', 'error')
    end
    QBCore.Functions.TriggerCallback('bnd_work:server:cPickup', function(ok, data)
        if not ok then return QBCore.Functions.Notify(data or '가져올 수 없어요.', 'error') end
        if not attachProp(data) then
            TriggerServerEvent('bnd_work:server:cancelCarry')   -- 손에 못 붙였으면 서버 기록도 취소
        end
    end)
end

-- 진행 바가 끝난 뒤에만 서버에 요청 (그 전에는 오브젝트가 생기지 않아요)
local function drop(spotIdx)
    local gz = C.DropPoint.z
    if not spotIdx then
        local ok, z = GetGroundZFor_3dCoord(C.DropPoint.x, C.DropPoint.y, C.DropPoint.z + 5.0, false)
        if ok then gz = z end
    end
    BW.Progress(spotIdx and '설치 중...' or '내려놓는 중...', C.Seconds, { task = 'WORLD_HUMAN_HAMMERING' }, function()
        ClearPedTasksImmediately(PlayerPedId())     -- 진행 후 건설 동작 바로 끝내기
        QBCore.Functions.TriggerCallback('bnd_work:server:cDrop', function(ok, msg)
            if not ok then return QBCore.Functions.Notify(msg or '실패했어요.', 'error') end
            clearCarry()
            refreshNui()
        end, spotIdx, gz)
    end)
end
-- 노가다 완료/종료: 애니메이션과 들고 있던 자재를 모두 정리
RegisterNetEvent('bnd_work:client:finished', function()
    carrying = false
    if prop and DoesEntityExist(prop) then DeleteEntity(prop) end
    prop = nil
    ClearPedTasksImmediately(PlayerPedId())
    FreezeEntityPosition(PlayerPedId(), false)
    BW.SetPrompt(nil)
    refreshNui()
end)

-- 서버가 준 파티 할당량 받기
RegisterNetEvent('bnd_work:client:quota', function(q)
    lastQuota = q
    if not q then
        if carrying then clearCarry() end
        ClearPedTasksImmediately(PlayerPedId())
    end
    refreshNui()
end)

-- 설치된 오브젝트: 고정하고 방향 맞추기
RegisterNetEvent('bnd_work:client:fixProp', function(net, heading)
    CreateThread(function()
        local t = GetGameTimer() + 5000
        local obj = 0
        while GetGameTimer() < t do
            if NetworkDoesNetworkIdExist(net) then obj = NetToObj(net) end
            if obj ~= 0 and DoesEntityExist(obj) then break end
            Wait(100)
        end
        if obj == 0 or not DoesEntityExist(obj) then return end
        SetEntityHeading(obj, heading)
        FreezeEntityPosition(obj, true)
    end)
end)

-- 파티장 F5 메뉴 (qb-menu 확인 창)
RegisterNetEvent('bnd_work:client:endMenu', function()
    exports['qb-menu']:openMenu({
        { header = '정말 노가다를 끝내시겠습니까?', isMenuHeader = true },
        { header = '계속하기', txt = '노가다를 계속 진행해요', params = { event = 'bnd_work:client:noop' } },
        { header = '끝내기', txt = '지급 없이 노가다를 강제로 끝내요', params = { event = 'bnd_work:client:confirmEnd' } },
    })
end)
RegisterNetEvent('bnd_work:client:noop', function() end)
RegisterNetEvent('bnd_work:client:confirmEnd', function() TriggerServerEvent('bnd_work:server:forceEnd') end)

RegisterCommand('bnd_work_end', function() TriggerServerEvent('bnd_work:server:askEnd') end, false)
RegisterKeyMapping('bnd_work_end', '노가다 끝내기 (파티장)', 'keyboard', C.EndKey)

-- 현재 해야 할 목표 (빛기둥과 블립이 같이 쓰여요)
local function pillars()
    local list = {}
    if stage() == 1 then
        if not carrying then list[#list + 1] = { pos = hubPos(), color = C.Colors.pickup }
        else list[#list + 1] = { pos = C.DropPoint, color = C.Colors.drop } end
        if not carrying then list[#list + 1] = { pos = C.DropPoint, color = C.Colors.drop } end
    else
        if not carrying then list[#list + 1] = { pos = C.DropPoint, color = C.Colors.pickup }
        else for _, s in ipairs(C.InstallSpots) do list[#list + 1] = { pos = vec(s), color = C.Colors.install } end end
    end
    return list
end

local function routeTarget()
    if not lastQuota then return nil end            -- 노가다를 시작하지 않았거나 파티가 아니면 경유지 없음
    local st = stage()
    if carrying then
        if st == 1 then return C.DropPoint end
        return vec(C.InstallSpots[nextSpot()])
    end
    if st == 1 then return hubPos() end
    return C.DropPoint
end

-- 블립과 경유지 (1초마다)
CreateThread(function()
    while true do
        local t = routeTarget()
        if t then
            if not routeBlip then
                routeBlip = AddBlipForCoord(t.x, t.y, t.z)
                SetBlipSprite(routeBlip, 1)
                SetBlipColour(routeBlip, 5)
                SetBlipScale(routeBlip, 0.8)
                SetBlipRoute(routeBlip, true)
                BeginTextCommandSetBlipName('STRING')
                AddTextComponentString('노가다 경유지')
                EndTextCommandSetBlipName(routeBlip)
            end
            SetBlipCoords(routeBlip, t.x, t.y, t.z)
        elseif routeBlip then
            RemoveBlip(routeBlip)
            routeBlip = nil
        end
        Wait(1000)
    end
end)

--------------------------------------------------------------------------------
-- 현장 소장 NPC: 가까이 가면 나타나고, 말을 걸면 다른 직업과 같은 대화창이 떠요
--   (예전엔 리소스가 켜질 때 한 번만 멀리서 만들어서, 땅이 안 불러와진 곳에 생기거나 사라져서 안 보였어요)
--------------------------------------------------------------------------------
local npc = nil
local talking = false

local function spawnNpc()
    local p = C.NpcPos
    local hash = BW.LoadModel(Config.Jobs.construction.ped or 's_m_y_construct_01')
    if not hash then return end
    local gz = BW.GroundZ(p.x, p.y, p.z)
    npc = CreatePed(4, hash, p.x, p.y, gz, C.NpcHeading or 0.0, false, true)
    SetEntityAsMissionEntity(npc, true, true)
    SetEntityHeading(npc, C.NpcHeading or 0.0)
    FreezeEntityPosition(npc, true)
    SetEntityInvincible(npc, true)
    SetBlockingOfNonTemporaryEvents(npc, true)
    SetPedCanRagdoll(npc, false)
    TaskStartScenarioInPlace(npc, 'WORLD_HUMAN_CLIPBOARD', 0, true)
    SetModelAsNoLongerNeeded(hash)
end
local function removeNpc()
    if npc and DoesEntityExist(npc) then DeleteEntity(npc) end
    npc = nil
end

CreateThread(function()
    while true do
        local d = #(GetEntityCoords(PlayerPedId()) - C.NpcPos)
        if d < 60.0 and (not npc or not DoesEntityExist(npc)) then spawnNpc()
        elseif d > 90.0 and npc then removeNpc() end
        Wait(1000)
    end
end)

local function fmtLeft(s) s = math.max(0, math.floor(s or 0)) return ('%d분 %02d초'):format(s // 60, s % 60) end

local function talkNpc()
    talking = true
    local q = lastQuota
    local opts, text
    if not q then
        text = '어이, 일하러 왔어? 파티원이랑 같이 자재를 날라서 공사를 끝내면 다 같이 보너스 줄게. 혼자 해도 돼.'
        opts = {
            { id = 'start', label = '노가다 시작하기', icon = 'job' },
            { id = 'how', label = '어떻게 하는 거예요?', icon = 'chat' },
            { id = 'exit', label = '나가기', icon = 'exit' },
        }
    else
        text = ('%d단계 진행 중이야. 진행도 %.1f%% · 남은 시간 %s. 서둘러!'):format(q.stage or 1, q.pct or 0, fmtLeft(q.left))
        opts = {
            { id = 'status', label = '진행 상황 듣기', icon = 'chat' },
            { id = 'how', label = '뭘 하면 돼요?', icon = 'chat' },
            { id = 'end', label = '노가다 끝내기 (파티장)', icon = 'exit' },
            { id = 'exit', label = '나가기', icon = 'exit' },
        }
    end
    exports.bnd_npc:Talk({ ped = npc, name = '현장 소장', text = text, options = opts }, function(pick)
        if pick == 'how' then
            exports.bnd_npc:Say(('1단계: 노란 기둥(자재 보관소)에서 자재를 들고 파란 기둥(옥상)에 내려놔. %d개.\n2단계: 내려놓은 자재를 다시 들고 초록 기둥 자리에 설치해. 이것도 %d개. 제한 시간 %d분이야.'):format(C.Quota, C.Quota, math.floor(C.TimeLimit / 60)))
            return true    -- 대화창 계속
        elseif pick == 'status' then
            local qq = lastQuota
            if not qq then exports.bnd_npc:Say('지금은 진행 중인 공사가 없어.') return true end
            local tops = {}
            for i, t in ipairs(qq.top or {}) do tops[#tops + 1] = ('%d위 %s %.1f%%'):format(i, t.name, t.pct) end
            exports.bnd_npc:Say(('내려놓기 %d/%d · 설치 %d/%d · 남은 시간 %s%s'):format(qq.done1 or 0, qq.total or C.Quota, qq.done2 or 0, qq.total or C.Quota, fmtLeft(qq.left),
                #tops > 0 and ('\n열심히 한 사람: ' .. table.concat(tops, ' · ')) or ''))
            return true
        end
        talking = false
        if pick == 'start' then TriggerServerEvent('bnd_work:server:start')
        elseif pick == 'end' then TriggerServerEvent('bnd_work:server:askEnd') end
    end)
end

AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() then removeNpc() end end)

-- 빛기둥 + NPC 머리 위 안내 + E 키 처리
local curPrompt = nil
local function setPrompt(text)
    if text == curPrompt then return end   -- 같은 문구면 다시 띄우지 않아요
    curPrompt = text
    BW.SetPrompt(text)
end

CreateThread(function()
    while true do
        local sleep = 500
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local want = nil                   -- 이번 프레임에 보여 줄 안내 문구

        -- 블롭 (60m 안에서만)
        for _, p in ipairs(pillars()) do
            if p.pos and #(pos - p.pos) < 60.0 then
                sleep = 0
                DrawMarker(25, p.pos.x, p.pos.y, p.pos.z - 0.9, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                    2.5, 2.5, 1.0, p.color[1], p.color[2], p.color[3], 160, false, true, 2, false, nil, nil, false)
            end
        end

        -- 현장 소장과 대화 (다른 직업과 같은 대화창)
        if talking and not exports.bnd_npc:IsTalking() then talking = false end
        local dn = #(pos - C.NpcPos)
        if dn < 2.5 and not carrying and not talking and not IsPedInAnyVehicle(ped, false) then
            sleep = 0
            want = C.StartPrompt
            if IsControlJustReleased(0, 38) then setPrompt(nil) talkNpc() end
        end

        if carrying then
            sleep = 0
            DisableControlAction(0, 21, true)
            DisableControlAction(0, 22, true)
            DisableControlAction(0, 23, true)
            if IsPedDeadOrDying(ped, true) then
                TriggerServerEvent('bnd_work:server:cancelCarry')
                clearCarry()
            else
                if not IsEntityPlayingAnim(ped, C.CarryDict, C.CarryAnim, 3) then playCarry(ped) end
                if stage() == 1 then
                    if #(pos - C.DropPoint) <= C.Range then
                        want = C.DropPrompt
                        if IsControlJustReleased(0, 38) then drop(nil) end
                    end
                else
                    local idx = nearestSpot(pos)
                    if idx then
                        want = C.InstallPrompt
                        if IsControlJustReleased(0, 38) then drop(idx) end
                    end
                end
            end
        else
            local st = stage()
            local at = (st == 1) and hubPos() or C.DropPoint
            if at and #(pos - at) <= 2.5 then
                sleep = 0
                want = (st == 1) and C.PickupPrompt or C.PickupPrompt2
                if IsControlJustReleased(0, 38) then pickup() end
            end
        end

        setPrompt(want)    -- 문구가 바뀔 때만 실제로 표시
        Wait(sleep)
    end
end)