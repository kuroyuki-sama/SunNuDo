local QBCore = exports['qb-core']:GetCoreObject()

-- 사업체 구입 (채팅 명령어)
RegisterCommand('bizbuy', function(_, args)
    local bizId = args[1]
    if not bizId then
        QBCore.Functions.Notify('사용법: /bizbuy [사업체ID]', 'error', 5000)
        return
    end
    TriggerServerEvent('bnd_business:server:buyBusiness', bizId)
end, false)

-- 멤버 초대 (채팅 명령어)
RegisterCommand('bizinvite', function(_, args)
    local targetServerId = tonumber(args[1])
    if not targetServerId then
        QBCore.Functions.Notify('사용법: /bizinvite [서버ID]', 'error', 5000)
        return
    end
    TriggerServerEvent('bnd_business:server:inviteMember', targetServerId)
end, false)

-- 멤버 추방 (채팅 명령어)
RegisterCommand('bizkick', function(_, args)
    local citizenId = args[1]
    if not citizenId then
        QBCore.Functions.Notify('사용법: /bizkick [시민ID]', 'error', 5000)
        return
    end
    TriggerServerEvent('bnd_business:server:kickMember', citizenId)
end, false)

-- 퇴사 (채팅 명령어)
-- 명령어: /bizquit (사업체 퇴사)
RegisterCommand('bizquit', function()
    if not CurrentBiz then
        QBCore.Functions.Notify('사업체 소속이 아니에요.', 'error', 5000)
        return
    end
    TriggerServerEvent('bnd_business:server:quitBusiness', CurrentBiz)
end, false)