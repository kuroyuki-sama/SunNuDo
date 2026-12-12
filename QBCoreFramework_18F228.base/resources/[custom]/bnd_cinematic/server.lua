local function sendToClient(source, eventName)
    if source and source > 0 then
        TriggerClientEvent(eventName, source)
    end
end

RegisterCommand('hideui', function(source)
    sendToClient(source, 'bnd_cinematic:client:hideUI')
end, false)

RegisterCommand('showui', function(source)
    sendToClient(source, 'bnd_cinematic:client:showUI')
end, false)

RegisterCommand('toggleui', function(source)
    sendToClient(source, 'bnd_cinematic:client:toggleUI')
end, false)

RegisterCommand('cam', function(source)
    sendToClient(source, 'bnd_cinematic:client:toggleCamera')
end, false)

RegisterCommand('camslow', function(source)
    sendToClient(source, 'bnd_cinematic:client:toggleSlow')
end, false)

RegisterCommand('camoff', function(source)
    sendToClient(source, 'bnd_cinematic:client:stopAll')
end, false)

-- Korean aliases
RegisterCommand('촬영', function(source)
    sendToClient(source, 'bnd_cinematic:client:toggleCamera')
end, false)

RegisterCommand('시네마틱', function(source)
    sendToClient(source, 'bnd_cinematic:client:toggleCamera')
end, false)

RegisterCommand('촬영느리게', function(source)
    sendToClient(source, 'bnd_cinematic:client:toggleSlow')
end, false)

RegisterCommand('촬영종료', function(source)
    sendToClient(source, 'bnd_cinematic:client:stopAll')
end, false)

RegisterCommand('ui숨김', function(source)
    sendToClient(source, 'bnd_cinematic:client:hideUI')
end, false)

RegisterCommand('ui표시', function(source)
    sendToClient(source, 'bnd_cinematic:client:showUI')
end, false)
