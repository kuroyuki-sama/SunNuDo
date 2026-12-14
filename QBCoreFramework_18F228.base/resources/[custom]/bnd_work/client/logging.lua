BW = BW or {}
BW.JobHooks = BW.JobHooks or {}

local currentLoggingNode = nil

-- NUI 콜백 등록 (1회만 실행)
RegisterNUICallback('loggingResult', function(data, cb)
    SetNuiFocus(false, false)
    ClearPedTasks(PlayerPedId())

    if data and data.success then
        -- 성공 시 서버에 아이템 지급 요청
        TriggerServerEvent('bnd_work:server:done', 'logging', data.coords)
        if currentLoggingNode and BW.FinishNode then
            BW.FinishNode('logging', currentLoggingNode)
        end
    else
        BW.Notify('나무 베기에 실패했습니다.', 'error', 3000)
    end
    currentLoggingNode = nil
    cb('ok')
end)

-- 벌목 Hook 등록
BW.JobHooks['logging'] = function(id, job, where, node)
    local coords = GetEntityCoords(PlayerPedId())
    currentLoggingNode = node

    -- 망치/나무 베기 모션 시작
    TaskStartScenarioInPlace(PlayerPedId(), job.action.scenario or 'WORLD_HUMAN_HAMMERING', 0, true)

    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'openMinigame',
        game = 'logging',
        jobId = id,
        target = 3, -- 3번 타이밍 맞추면 성공
        coords = { x = coords.x, y = coords.y, z = coords.z }
    })
end