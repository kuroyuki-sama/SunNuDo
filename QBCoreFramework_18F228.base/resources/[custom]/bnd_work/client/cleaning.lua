BW = BW or {}
BW.JobHooks = BW.JobHooks or {}

BW.JobHooks['cleaning'] = function(id, job, where, node)
    local coords = GetEntityCoords(PlayerPedId())
    
    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'openMinigame',
        game = 'cleaning', -- 미니게임 타입 지정
        target = 5         -- 오염물 5개 지우기 등
    })
    
    RegisterNUICallback('cleaningResult', function(data, cb)
        SetNuiFocus(false, false)
        if data.success then
            TriggerServerEvent('bnd_work:server:done', id, { x = coords.x, y = coords.y, z = coords.z })
            if node and BW.FinishNode then
                BW.FinishNode(id, node)
            end
        else
            BW.Notify('청소를 제대로 못 했습니다!', 'error', 3000)
        end
        cb('ok')
    end)
end