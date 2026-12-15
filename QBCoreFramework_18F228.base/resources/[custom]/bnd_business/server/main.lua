local QBCore = exports['qb-core']:GetCoreObject()
local Businesses = {}

-- 서버 시작 시 KVP에서 사업체 데이터 로드
CreateThread(function()
    for _, slot in ipairs(Config.Businesses) do
        local raw = GetResourceKvpString('bnd_business:' .. slot.id)
        if raw then
            local ok, data = pcall(json.decode, raw)
            if ok then
                Businesses[slot.id] = data
            else
                Businesses[slot.id] = {
                    id = slot.id,
                    label = slot.label,
                    owner = nil,
                    members = {},
                    level = 1,
                    total_sales = 0,
                }
            end
        else
            Businesses[slot.id] = {
                id = slot.id,
                label = slot.label,
                owner = nil,
                members = {},
                level = 1,
                total_sales = 0,
            }
        end
    end
end)

local function saveBusiness(id)
    if Businesses[id] then
        SetResourceKvp('bnd_business:' .. id, json.encode(Businesses[id]))
    end
end

local function setPlayerBusiness(src, businessId)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local citizenId = P.PlayerData.citizenid
    P.Functions.SetMetaData('business', businessId)
    if businessId then
        SetResourceKvp('bnd_player:' .. citizenId, businessId)
    else
        SetResourceKvp('bnd_player:' .. citizenId, nil)
    end
end

-- 플레이어 접속 시 소속 사업체 메타데이터 복원
AddEventHandler('QBCore:Server:PlayerJoined', function(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local citizenId = P.PlayerData.citizenid
    local raw = GetResourceKvpString('bnd_player:' .. citizenId)
    if raw then
        P.Functions.SetMetaData('business', raw)
    end
end)

-- 콜백: 사업체 목록 (클라이언트 메뉴용)
QBCore.Functions.CreateCallback('bnd_business:server:getBusinesses', function(_, cb)
    cb(Businesses)
end)

-- 콜백: 내 사업체 정보
QBCore.Functions.CreateCallback('bnd_business:server:getMyBusiness', function(src, cb)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return cb(nil) end
    local meta = P.PlayerData.metadata
    local bizId = meta and meta.business or nil
    cb(Businesses[bizId] or nil)
end)

-- 이벤트: 사업체 구입
RegisterNetEvent('bnd_business:server:buyBusiness', function(businessId)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local biz = Businesses[businessId]
    if not biz or biz.owner or not P then return end

    if not P.Functions.RemoveMoney('cash', Config.BusinessCost, 'business-buy') then
        TriggerClientEvent('QBCore:Notify', src, '비용이 부족합니다.', 'error', 5000)
        return
    end

    biz.owner = P.PlayerData.citizenid
    biz.members = { P.PlayerData.citizenid }
    saveBusiness(businessId)
    setPlayerBusiness(src, businessId)

    TriggerClientEvent('QBCore:Notify', src, ('%s 사업체를 구입했습니다.'):format(biz.label), 'success', 7000)
    -- 구매 성공 후 모든 클라이언트에게 해당 사업체 NPC 제거 명령
    TriggerClientEvent('bnd_business:client:removeNPC', -1, businessId)
end)

-- 이벤트: 멤버 초대 (사장만)
RegisterNetEvent('bnd_business:server:addMember', function(businessId, targetSrc)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local biz = Businesses[businessId]
    if not biz or biz.owner ~= P.PlayerData.citizenid then return end
    if #biz.members >= Config.MaxMembers then
        TriggerClientEvent('QBCore:Notify', src, '인원이 가득 찼습니다 (최대 8명).', 'error', 5000)
        return
    end

    local targetP = QBCore.Functions.GetPlayer(targetSrc)
    if not targetP then return end
    local targetMeta = targetP.PlayerData.metadata
    if targetMeta and targetMeta.business then
        TriggerClientEvent('QBCore:Notify', src, '이미 다른 사업체 소속입니다.', 'error', 5000)
        return
    end

    table.insert(biz.members, targetP.PlayerData.citizenid)
    saveBusiness(businessId)
    setPlayerBusiness(targetSrc, businessId)

    TriggerClientEvent('QBCore:Notify', src, ('%s 님을 영입했습니다.'):format(targetP.PlayerData.name), 'success', 5000)
    TriggerClientEvent('QBCore:Notify', targetSrc, ('%s 사업체에 입사했습니다.'):format(biz.label), 'success', 5000)
end)

-- 이벤트: 멤버 추방 (사장만)
RegisterNetEvent('bnd_business:server:kickMember', function(businessId, citizenId)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local biz = Businesses[businessId]
    if not biz or biz.owner ~= P.PlayerData.citizenid then return end
    if citizenId == biz.owner then return end

    for i, id in ipairs(biz.members) do
        if id == citizenId then
            table.remove(biz.members, i)
            break
        end
    end
    saveBusiness(businessId)

    local targetP = QBCore.Functions.GetPlayerByCitizenId(citizenId)
    if targetP then
        setPlayerBusiness(targetP.source, nil)
        TriggerClientEvent('QBCore:Notify', targetP.source, '사업체에서 퇴사했습니다.', 'error', 5000)
    end

    TriggerClientEvent('QBCore:Notify', src, '멤버를 추방했습니다.', 'success', 5000)
end)

-- 이벤트: 자발적 퇴사
RegisterNetEvent('bnd_business:server:quitBusiness', function(businessId)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local biz = Businesses[businessId]
    if not biz or not P then return end

    local citizenId = P.PlayerData.citizenid
    if citizenId == biz.owner then
        TriggerClientEvent('QBCore:Notify', src, '사장은 퇴사할 수 없습니다.', 'error', 5000)
        return
    end

    for i, id in ipairs(biz.members) do
        if id == citizenId then
            table.remove(biz.members, i)
            break
        end
    end
    saveBusiness(businessId)
    setPlayerBusiness(src, nil)

    TriggerClientEvent('QBCore:Notify', src, '사업체를 퇴사했습니다.', 'info', 5000)
end)