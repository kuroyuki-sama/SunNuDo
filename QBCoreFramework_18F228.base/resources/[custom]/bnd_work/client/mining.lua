-- client/mining.lua
-- 채광(Mining) 전용 미니게임 Hook

BW = BW or {}
BW.JobHooks = BW.JobHooks or {}

-- ★ 채광 Hook 등록
BW.JobHooks['mining'] = function(id, job, where, node)
    local coords = GetEntityCoords(PlayerPedId())
    
    -- 미니게임 NUI 오픈
    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'openMinigame',
        game = 'mining',
        target = 3  -- 3번 성공 시 채광 완료
    })
    
    -- NUI 결과 콜백
    RegisterNUICallback('miningResult', function(data, cb)
        SetNuiFocus(false, false)
        
        if data.success then
            -- 성공: 서버에 채광 완료 이벤트 전송
            TriggerServerEvent('bnd_work:server:done', id, { x = coords.x, y = coords.y, z = coords.z })
            if node and BW.FinishNode then
                BW.FinishNode(id, node)
            end
        else
            BW.Notify('채광에 실패했어요. 다시 시도해 보세요.', 'error', 3000)
        end
        
        cb('ok')
    end)
end