BW = BW or {}
BW.JobHooks = BW.JobHooks or {}

-- NUI 콜백은 파일 로드 시 1회만 등록 (중복 실행 방지)
RegisterNUICallback('cleaningResult', function(data, cb)
    SetNuiFocus(false, false)
    ClearPedTasks(PlayerPedId())
    
    if data and data.success then
        if data.jobId then
            TriggerServerEvent('bnd_work:server:done', data.jobId, data.coords)
            if data.node and BW.FinishNode then
                BW.FinishNode(data.jobId, data.node)
            end
        end
    else
        BW.Notify('청소를 중단하거나 실패했습니다.', 'error', 3000)
    end
    cb('ok')
end)

-- 청소 Hook 등록
BW.JobHooks['cleaning'] = function(id, job, where, node)
    local coords = GetEntityCoords(PlayerPedId())
    local playerPed = PlayerPedId()
    
    -- 빗자루 쓸기 애니메이션 시작
    TaskStartScenarioInPlace(playerPed, 'WORLD_HUMAN_JANITOR', 0, true)
    
    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'openMinigame',
        game = 'cleaning',
        jobId = id,
        coords = { x = coords.x, y = coords.y, z = coords.z }
    })
end