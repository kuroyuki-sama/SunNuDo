local QBCore = exports['qb-core']:GetCoreObject()
local C = Config.Construction

local carrying = false
local prop = nil
local lastQuota = nil

local function stageNow()
    return (lastQuota and lastQuota.stage) or 1
end

local function hubPos()
    local h = WorkPlace('construction').hub
    return h and vector3(h.x, h.y, h.z) or nil
end

local function nearestSpot(pos)
    for i, s in ipairs(C.InstallSpots) do
        if #(pos - vector3(s.x, s.y, s.z)) <= C.Range then return i end
    end
    return nil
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

local function cancelCarry()
    TriggerServerEvent('bnd_work:server:cCancel')
    clearCarry()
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
end

local function pickup()
    QBCore.Functions.TriggerCallback('bnd_work:server:cPickup', function(ok, data)
        if not ok then return QBCore.Functions.Notify(data or '가져올 수 없어요.', 'error') end
        attachProp(data)
    end)
end

local function drop(spotIdx)
    BW.Progress(spotIdx and '설치 중...' or '내려놓는 중...', C.Seconds, { task = 'WORLD_HUMAN_HAMMERING' }, function()
        QBCore.Functions.TriggerCallback('bnd_work:server:cDrop', function(ok, msg)
            if not ok then return QBCore.Functions.Notify(msg or '실패했어요.', 'error') end
            clearCarry()
            refreshNui()
        end, spotIdx)
    end)
end

RegisterNetEvent('bnd_work:client:quota', function(q)
    lastQuota = q
    refreshNui()
end)

CreateThread(function()
    while true do
        local sleep = 500
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)

        if carrying then
            sleep = 0
            DisableControlAction(0, 21, true)   -- 달리기
            DisableControlAction(0, 22, true)   -- 점프
            DisableControlAction(0, 23, true)   -- 차 타기

            if IsPedDeadOrDying(ped, true) then
                cancelCarry()
            else
                if not IsEntityPlayingAnim(ped, C.CarryDict, C.CarryAnim, 3) then playCarry(ped) end

                if stageNow() == 1 then
                    if #(pos - C.DropPoint) <= C.Range then
                        BW.SetPrompt(C.DropPrompt)
                        if IsControlJustReleased(0, 38) then drop(nil) end
                    else
                        BW.SetPrompt(nil)
                    end
                else
                    local idx = nearestSpot(pos)
                    if idx then
                        BW.SetPrompt(C.InstallPrompt)
                        if IsControlJustReleased(0, 38) then drop(idx) end
                    else
                        BW.SetPrompt(nil)
                    end
                end
            end
        else
            local st = stageNow()
            local at = (st == 1) and hubPos() or C.DropPoint
            if at and #(pos - at) <= 2.5 then
                sleep = 0
                BW.SetPrompt(st == 1 and C.PickupPrompt or C.PickupPrompt2)
                if IsControlJustReleased(0, 38) then pickup() end
            end
        end

        Wait(sleep)
    end
end)