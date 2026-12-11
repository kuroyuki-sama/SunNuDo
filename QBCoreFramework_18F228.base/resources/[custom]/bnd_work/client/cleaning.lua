BW = BW or {}
BW.JobHooks = BW.JobHooks or {}

-- ★ 현재 청소 중인 노드 참조 (NUI에 못 보내므로 메모리에 보관)
local currentCleaningNode = nil

-- NUI 콜백 (파일 로드 시 1회만 등록)
RegisterNUICallback('cleaningResult', function(data, cb)
    SetNuiFocus(false, false)
    ClearPedTasks(PlayerPedId())

    if data and data.success then
        TriggerServerEvent('bnd_work:server:done', data.jobId, data.coords)
        -- ★ 메모리에 저장된 노드 참조로 finishNode 호출
        if currentCleaningNode and BW.FinishNode then
            BW.FinishNode(data.jobId, currentCleaningNode)
        end
    else
        BW.Notify('청소를 중단했습니다.', 'error', 3000)
    end
    currentCleaningNode = nil  -- 초기화
    cb('ok')
end)

-- 청소 Hook 등록
BW.JobHooks['cleaning'] = function(id, job, where, node)
    local coords = GetEntityCoords(PlayerPedId())
    
    -- ★ 노드 참조를 클라이언트 메모리에 저장
    currentCleaningNode = node
    
    TaskStartScenarioInPlace(PlayerPedId(), 'WORLD_HUMAN_JANITOR', 0, true)
    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'openMinigame',
        game = 'cleaning',
        jobId = id,
        coords = { x = coords.x, y = coords.y, z = coords.z }
    })
end