local QBCore = exports['qb-core']:GetCoreObject()
local Peds = {}
local CurrentBiz = nil

local function loadModel(model)
    local hash = type(model) == 'number' and model or joaat(model)
    RequestModel(hash)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < timeout do Wait(10) end
    return HasModelLoaded(hash) and hash or nil
end

-- 리소스 시작 시 사업체 소유자 정보를 받아, 소유자가 없는 사업체에만 NPC 생성
QBCore.Functions.TriggerCallback('bnd_business:server:getBusinesses', function(allBiz)
    for _, biz in ipairs(Config.Businesses) do
        local data = allBiz[biz.id]
        -- 이미 누군가가 소유한 사업체는 NPC 생성 안 함
        if data and not data.owner then
            local hash = loadModel(biz.ped)
            if hash then
                local ped = CreatePed(4, hash, biz.hub.x, biz.hub.y, biz.hub.z - 1.0, biz.hub.w, false, true)
                SetEntityInvincible(ped, true)
                SetBlockingOfNonTemporaryEvents(ped, true)
                FreezeEntityPosition(ped, true)
                TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
                Peds[biz.id] = ped
            end
        end
    end
end)

-- 블립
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

-- 상호작용 루프
CreateThread(function()
    while true do
        local wait = 1000
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)

        for _, biz in ipairs(Config.Businesses) do
            local dist = #(pos - vector3(biz.hub.x, biz.hub.y, biz.hub.z))
            if dist < 15.0 then
                wait = 0
                DrawMarker(2, biz.hub.x, biz.hub.y, biz.hub.z + 1.0, 0, 0, 0, 0, 180, 0, 0.5, 0.5, 0.5, 255, 255, 0, 180, false, true, 2, nil, nil, false)
                if dist < 2.0 then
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
        -- 미소유자: 사업체 소유 여부 확인 후 구입 버튼 표시
        local bizData = nil
        for _, b in ipairs(Config.Businesses) do
            if b.id == bizId then bizData = b break end
        end
        
        -- 이미 다른 플레이어가 소유한 사업체면 구입 불가
        if bizData and bizData.owner then
            menu[#menu + 1] = { header = '이미 운영 중인 사업체입니다', isMenuHeader = true, disabled = true }
        else
            menu[#menu + 1] = {
                header = '사업체 구입',
                txt = ('설립 비용: %d원'):format(Config.BusinessCost * 1000),
                params = { event = 'bnd_business:client:buyBusiness', args = biz.id }
            }
        end
    else
        if myBiz.id == bizId then
            -- 내 사업체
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

-- 구입
RegisterNetEvent('bnd_business:client:buyBusiness', function(bizId)
    TriggerServerEvent('bnd_business:server:buyBusiness', bizId)
end)

-- 멤버 초대 (서버에 현재 서버 ID 전달)
RegisterNetEvent('bnd_business:client:inviteMember', function(bizId)
    -- qb-input이 없는 환경이므로, 채팅 명령어 안내
    TriggerClientEvent('QBCore:Notify', source, '/bizinvite [서버ID] 명령어를 사용하세요.', 'info', 5000)
end)

-- 멤버 목록 (서버에서 사업체 정보 받아 출력)
RegisterNetEvent('bnd_business:client:memberList', function(bizId)
    QBCore.Functions.TriggerCallback('bnd_business:server:getBusinessInfo', function(bizData)
        if bizData then
            local names = {}
            for _, cid in ipairs(bizData.members) do
                -- 여기서는 CitizenID만 표시 (실제 이름은 서버에서 추가 로직 필요 시)
                table.insert(names, cid:sub(1, 6) .. '..')
            end
            TriggerClientEvent('QBCore:Notify', source, ('멤버: %d명 / %d명'):format(#bizData.members, Config.MaxMembers), 'info', 5000)
        end
    end, bizId)
end)

-- 퇴사
RegisterNetEvent('bnd_business:client:quitBusiness', function(bizId)
    TriggerServerEvent('bnd_business:server:quitBusiness', bizId)
end)

-- 채팅 명령어: 멤버 초대 (사업체 내 NPC 근처에서 사용 권장)
RegisterCommand('bizinvite', function(args)
    local target = tonumber(args[1])
    if not target then
        TriggerClientEvent('QBCore:Notify', source, '사용법: /bizinvite [서버ID]', 'error', 5000)
        return
    end
    if not CurrentBiz then
        TriggerClientEvent('QBCore:Notify', source, '사업체 NPC 근처에서 사용하세요.', 'error', 5000)
        return
    end
    TriggerServerEvent('bnd_business:server:addMember', CurrentBiz, target)
end, false)

-- 채팅 명령어: 멤버 추방
RegisterCommand('bizkick', function(args)
    local citizenId = args[1]
    if not citizenId then
        TriggerClientEvent('QBCore:Notify', source, '사용법: /bizkick [시민ID]', 'error', 5000)
        return
    end
    if not CurrentBiz then
        TriggerClientEvent('QBCore:Notify', source, '사업체 NPC 근처에서 사용하세요.', 'error', 5000)
        return
    end
    TriggerServerEvent('bnd_business:server:kickMember', CurrentBiz, citizenId)
end, false)

-- 서버로부터 특정 사업체 NPC 삭제 요청 수신
RegisterNetEvent('bnd_business:client:removeNPC', function(bizId)
    if Peds[bizId] and DoesEntityExist(Peds[bizId]) then
        DeleteEntity(Peds[bizId])
        Peds[bizId] = nil
    end
end)