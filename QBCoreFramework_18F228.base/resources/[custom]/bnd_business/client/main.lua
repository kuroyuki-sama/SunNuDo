local QBCore = exports['qb-core']:GetCoreObject()
local CurrentBiz = nil

local function loadModel(model)
    local hash = type(model) == 'number' and model or joaat(model)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < timeout do Wait(10) end
    return HasModelLoaded(hash) and hash or nil
end

-- 블립 생성
for _, biz in ipairs(Config.Businesses) do
    local blip = AddBlipForCoord(biz.hub.x, biz.hub.y, biz.hub.z)
    SetBlipSprite(blip, biz.blip.sprite)
    SetBlipColour(blip, biz.blip.colour)
    SetBlipScale(blip, 0.7)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(biz.label .. ' 사업체')
    EndTextCommandSetBlipName(blip)
end

-- 상호작용 루프 (허브 근처에서만 [E] 표시)
CreateThread(function()
    while true do
        local wait = 1000
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local nearAnyBiz = false

        for _, biz in ipairs(Config.Businesses) do
            local dist = #(pos - vector3(biz.hub.x, biz.hub.y, biz.hub.z))
            if dist < 15.0 then
                wait = 0
                DrawMarker(2, biz.hub.x, biz.hub.y, biz.hub.z + 1.0, 0, 0, 0, 0, 180, 0, 0.5, 0.5, 0.5, 255, 255, 0, 180, false, true, 2, nil, nil, false)
                if dist < 2.0 then
                    nearAnyBiz = true
                    exports['qb-core']:DrawText('[E] 사업체 상호작용', 'left')
                    if IsControlJustReleased(0, 38) then
                        CurrentBiz = biz.id
                        QBCore.Functions.TriggerCallback('bnd_business:server:getMyBusiness', function(myBiz)
                            OpenBizMenu(CurrentBiz, myBiz)
                        end)
                    end
                end
            end
        end

        if not nearAnyBiz then
            exports['qb-core']:HideText()
            CurrentBiz = nil
        end

        Wait(wait)
    end
end)

function OpenBizMenu(bizId, myBiz)
    local biz = nil
    for _, b in ipairs(Config.Businesses) do
        if b.id == bizId then biz = b break end
    end
    if not biz then return end

    local menu = {
        { header = biz.label .. ' 사업체', isMenuHeader = true }
    }

    if not myBiz then
        menu[#menu + 1] = {
            header = '사업체 구입',
            txt = ('설립 비용: %d원'):format(Config.BusinessCost * 1000),
            params = { event = 'bnd_business:client:buyBusiness', args = biz.id }
        }
    else
        if myBiz.id == bizId then
            menu[#menu + 1] = { header = '멤버 초대', params = { event = 'bnd_business:client:inviteMember', args = biz.id } }
            menu[#menu + 1] = { header = '멤버 목록', params = { event = 'bnd_business:client:memberList', args = biz.id } }
            menu[#menu + 1] = { header = '퇴사', params = { event = 'bnd_business:client:quitBusiness', args = biz.id } }
        else
            menu[#menu + 1] = { header = '이미 다른 사업체 소속입니다', isMenuHeader = true, disabled = true }
        end
    end
    menu[#menu + 1] = { header = '닫기', params = { event = 'qb-menu:closeMenu' } }
    exports['qb-menu']:openMenu(menu)
end

-- 사업체 구입
RegisterNetEvent('bnd_business:client:buyBusiness', function(bizId)
    TriggerServerEvent('bnd_business:server:buyBusiness', bizId)
end)

-- 멤버 초대 (서버 ID 입력)
RegisterNetEvent('bnd_business:client:inviteMember', function(bizId)
    exports['qb-input']:OpenInput({
        header = '멤버 초대',
        submitText = '초대',
        inputs = {
            {
                type = 'number',
                isRequired = true,
                name = 'serverId',
                text = '초대할 플레이어 서버 ID'
            }
        }
    }, function(data)
        if not data then return end
        local targetId = tonumber(data.serverId)
        if not targetId then
            QBCore.Functions.Notify('잘못된 서버 ID입니다.', 'error', 5000)
            return
        end
        TriggerServerEvent('bnd_business:server:inviteMember', bizId, targetId)
    end)
end)

-- 멤버 목록 (인원 수만 확인)
RegisterNetEvent('bnd_business:client:memberList', function(bizId)
    QBCore.Functions.TriggerCallback('bnd_business:server:getBusinessInfo', function(bizData)
        if bizData then
            QBCore.Functions.Notify(('멤버: %d명 / %d명'):format(#bizData.members, Config.MaxMembers), 'info', 5000)
        else
            QBCore.Functions.Notify('사업체 정보를 불러올 수 없습니다.', 'error', 5000)
        end
    end, bizId)
end)

-- 퇴사
RegisterNetEvent('bnd_business:client:quitBusiness', function(bizId)
    TriggerServerEvent('bnd_business:server:quitBusiness', bizId)
end)

-- 초대 수락/거절 팝업 수신
RegisterNetEvent('bnd_business:client:inviteOffer', function(businessId, inviterName, bizLabel)
    exports['qb-menu']:openMenu({
        { header = bizLabel .. ' 사업체 초대', isMenuHeader = true },
        { header = ('%s 님이 초대했습니다.'):format(inviterName), txt = '', isMenuHeader = true },
        { header = '수락 [Y]', params = { event = 'bnd_business:client:respondInvite', args = { businessId = businessId, accept = true } } },
        { header = '거절 [X]', params = { event = 'bnd_business:client:respondInvite', args = { businessId = businessId, accept = false } } },
    })
end)

-- 초대 응답 전송
RegisterNetEvent('bnd_business:client:respondInvite', function(data)
    TriggerServerEvent('bnd_business:server:respondInvite', data.businessId, data.accept)
end)

-- 명령어: /bizinvite [서버ID]  (직접 초대)
RegisterCommand('bizinvite', function(args)
    if not CurrentBiz then
        QBCore.Functions.Notify('사업체 허브 근처에서 사용하세요.', 'error', 5000)
        return
    end

    local targetId = tonumber(args[1])
    if not targetId then
        QBCore.Functions.Notify('사용법: /bizinvite [서버ID]', 'error', 5000)
        return
    end

    TriggerServerEvent('bnd_business:server:inviteMember', CurrentBiz, targetId)
end, false)

-- 명령어: /bizkick [시민ID]
RegisterCommand('bizkick', function(args)
    local citizenId = args[1]
    if not citizenId then
        QBCore.Functions.Notify('사용법: /bizkick [시민ID]', 'error', 5000)
        return
    end
    if not CurrentBiz then
        QBCore.Functions.Notify('사업체 허브 근처에서 사용하세요.', 'error', 5000)
        return
    end
    TriggerServerEvent('bnd_business:server:kickMember', CurrentBiz, citizenId)
end, false)