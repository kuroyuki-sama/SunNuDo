local QBCore = exports['qb-core']:GetCoreObject()
local HiddenHubs = {}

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
    TriggerServerEvent('bnd_business:server:quitBusiness')
end, false)

-- 사업체 구매 시 해당 사업체 허브(블록·마커·인터랙션)를 모든 클라이언트에서 숨김
RegisterNetEvent('bnd_business:client:hideHub', function(bizId)
    HiddenHubs[bizId] = true
end)

-- 사업체 해산(사장 퇴사) 시 해당 사업체 허브를 모든 클라이언트에서 다시 표시
RegisterNetEvent('bnd_business:client:showHub', function(bizId)
    HiddenHubs[bizId] = nil
end)