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
    -- 구매 성공 후 모든 클라이언트에게 해당 사업체 허브 숨김 요청
    TriggerClientEvent('bnd_business:client:hideHub', -1, businessId)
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
RegisterNetEvent('bnd_business:server:quitBusiness', function()
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end

    local citizenId = P.PlayerData.citizenid
    local meta = P.PlayerData.metadata or {}
    local bizId = meta.business

    if not bizId then
        TriggerClientEvent('QBCore:Notify', src, '사업체 소속이 아니에요.', 'error', 5000)
        return
    end

    local biz = Businesses[bizId]
    if not biz then
        -- 데이터 불일치: 메타데이터에는 있지만 Businesses 테이블에 없는 경우
        setPlayerBusiness(src, nil)
        TriggerClientEvent('QBCore:Notify', src, '사업체 정보가 이상해요. 소속을 해제했습니다.', 'error', 5000)
        return
    end

    if citizenId == biz.owner then
        -- 사장 퇴사: 사업체 해산, 모든 멤버 퇴사 처리
        for _, memberCid in ipairs(biz.members) do
            local memberP = QBCore.Functions.GetPlayerByCitizenId(memberCid)
            if memberP then
                setPlayerBusiness(memberP.source, nil)
                TriggerClientEvent('QBCore:Notify', memberP.source, '사업체가 해산되었습니다.', 'error', 5000)
            end
        end
        biz.owner = nil
        biz.members = {}
        saveBusiness(bizId)
        setPlayerBusiness(src, nil)
        TriggerClientEvent('QBCore:Notify', src, '사업체를 퇴사(해산)했습니다.', 'info', 5000)
        return
    end

    -- 일반 멤버 퇴사
    local found = false
    for i, id in ipairs(biz.members) do
        if id == citizenId then
            table.remove(biz.members, i)
            found = true
            break
        end
    end

    if not found then
        -- biz.members에는 없는데 메타데이터에만 남아있는 경우 (데이터 불일치)
        setPlayerBusiness(src, nil)
        TriggerClientEvent('QBCore:Notify', src, '사업체 소속이 아니에요.', 'error', 5000)
        return
    end

    saveBusiness(bizId)
    setPlayerBusiness(src, nil)
    TriggerClientEvent('QBCore:Notify', src, '사업체를 퇴사했습니다.', 'info', 5000)
end)

-- 사업체 상세 정보 조회 (멤버 목록 등)
QBCore.Functions.CreateCallback('bnd_business:server:getBusinessInfo', function(_, cb, bizId)
    local biz = Businesses[bizId]
    if biz then
        cb(biz)
    else
        cb(nil)
    end
end)

-- 초대 요청 대기 목록
local PendingInvites = {}

-- 멤버 초대 (사장 → 서버)
RegisterNetEvent('bnd_business:server:inviteMember', function(businessId, targetServerId)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local biz = Businesses[businessId]
    if not biz or biz.owner ~= P.PlayerData.citizenid then return end

    local targetP = QBCore.Functions.GetPlayer(targetServerId)
    if not targetP then
        TriggerClientEvent('QBCore:Notify', src, '플레이어를 찾을 수 없습니다.', 'error', 5000)
        return
    end

    local targetMeta = targetP.PlayerData.metadata
    if targetMeta and targetMeta.business then
        TriggerClientEvent('QBCore:Notify', src, '이미 다른 사업체 소속입니다.', 'error', 5000)
        return
    end

    -- 거리 확인: 대상과 사업체 허브 사이 5m 이내
    local targetPos = GetEntityCoords(GetPlayerPed(targetServerId))
    local hubPos = vector3(biz.hub.x, biz.hub.y, biz.hub.z)
    local dist = #(targetPos - hubPos)
    if dist > 5.0 then
        TriggerClientEvent('QBCore:Notify', src, '상대가 사업체 근처에 있지 않습니다.', 'error', 5000)
        return
    end

    PendingInvites[targetServerId] = { businessId = businessId, inviter = src }
    TriggerClientEvent('bnd_business:client:inviteOffer', targetServerId, businessId, P.PlayerData.name, biz.label)
    TriggerClientEvent('QBCore:Notify', src, '초대를 보냈습니다.', 'primary', 5000)
end)

-- 초대 응답 (수락/거절)
RegisterNetEvent('bnd_business:server:respondInvite', function(businessId, accept)
    local src = source
    local invite = PendingInvites[src]
    if not invite or invite.businessId ~= businessId then return end

    if accept then
        local P = QBCore.Functions.GetPlayer(src)
        local biz = Businesses[businessId]
        if not biz then return end
        if #biz.members >= Config.MaxMembers then
            TriggerClientEvent('QBCore:Notify', src, '인원이 가득 찼습니다.', 'error', 5000)
            PendingInvites[src] = nil
            return
        end

        table.insert(biz.members, P.PlayerData.citizenid)
        saveBusiness(businessId)
        setPlayerBusiness(src, businessId)

        TriggerClientEvent('QBCore:Notify', src, ('%s 사업체에 입사했습니다.'):format(biz.label), 'success', 5000)

        local inviterP = QBCore.Functions.GetPlayer(invite.inviter)
        if inviterP then
            TriggerClientEvent('QBCore:Notify', inviterP, ('%s 님이 입사했습니다.'):format(P.PlayerData.name), 'success', 5000)
        end
    else
        local inviterP = QBCore.Functions.GetPlayer(invite.inviter)
        if inviterP then
            TriggerClientEvent('QBCore:Notify', inviterP, '초대가 거절되었습니다.', 'error', 5000)
        end
    end
    PendingInvites[src] = nil
end)

-- 사업체 앱용 정보 조회 (bnd_phone 연동)
QBCore.Functions.CreateCallback('bnd_business:server:getBizInfo', function(src, cb, bizId)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return cb({ ok = false }) end

    local biz = Businesses[bizId]
    if not biz then return cb({ ok = false, error = '사업체를 찾을 수 없어요.' }) end

    local members = {}
    for _, cid in ipairs(biz.members) do
        local memberP = QBCore.Functions.GetPlayerByCitizenId(cid)
        local name = memberP and memberP.PlayerData.name or ('ID:' .. cid)
        table.insert(members, { name = name, citizenid = cid })
    end

    cb({
        ok = true,
        business = { label = biz.label },
        isOwner = biz.owner == P.PlayerData.citizenid,
        members = members,
        maxMembers = Config.MaxMembers
    })
end)

-- ============================================================
-- 사업체 앱 연동 (bnd_phone 서버에서 호출)
-- ============================================================

-- 시민의 사업체 정보 조회 (소유자 또는 멤버)
exports('GetBizInfo', function(citizenid)
    for bid, biz in pairs(Businesses) do
        -- 소유자인지 확인
        if biz.owner == citizenid then
            local members = {}
            for _, mcid in ipairs(biz.members) do
                local mp = QBCore.Functions.GetPlayerByCitizenId(mcid)
                table.insert(members, {
                    name = (mp and mp.PlayerData.name) or ('ID:' .. mcid),
                    citizenid = mcid
                })
            end
            return {
                ok = true,
                business = { label = biz.label },
                isOwner = true,
                members = members,
                maxMembers = Config.MaxMembers
            }
        end
        -- 멤버인지 확인
        for _, mcid in ipairs(biz.members) do
            if mcid == citizenid then
                local members = {}
                for _, mcid2 in ipairs(biz.members) do
                    local mp = QBCore.Functions.GetPlayerByCitizenId(mcid2)
                    table.insert(members, {
                        name = (mp and mp.PlayerData.name) or ('ID:' .. mcid2),
                        citizenid = mcid2
                    })
                end
                return {
                    ok = true,
                    business = { label = biz.label },
                    isOwner = false,
                    members = members,
                    maxMembers = Config.MaxMembers
                }
            end
        end
    end
    return { ok = false, error = '사업체 소속이 아니에요.' }
end)

-- 사업체에 멤버 초대 (앱에서 호출)
exports('InviteMember', function(bizId, targetSrc)
    local biz = Businesses[bizId]
    if not biz then return { ok = false, error = '사업체를 찾을 수 없어요.' } end
    local targetP = QBCore.Functions.GetPlayer(targetSrc)
    if not targetP then return { ok = false, error = '플레이어를 찾을 수 없어요.' } end
    local targetMeta = targetP.PlayerData.metadata
    if targetMeta and targetMeta.business then
        return { ok = false, error = '이미 다른 사업체 소속입니다.' }
    end
    if #biz.members >= Config.MaxMembers then
        return { ok = false, error = '인원이 가득 찼어요 (최대 8명).' }
    end
    table.insert(biz.members, targetP.PlayerData.citizenid)
    saveBusiness(bizId)
    setPlayerBusiness(targetP.source, bizId)
    TriggerClientEvent('QBCore:Notify', targetP.source, ('%s 사업체에 입사했습니다.'):format(biz.label), 'success', 5000)
    return { ok = true }
end)

-- 사업체에서 멤버 해고 (앱에서 호출)
exports('KickMember', function(bizId, citizenId)
    local biz = Businesses[bizId]
    if not biz then return { ok = false, error = '사업체를 찾을 수 없어요.' } end
    for i, id in ipairs(biz.members) do
        if id == citizenId then
            table.remove(biz.members, i)
            break
        end
    end
    saveBusiness(bizId)
    local targetP = QBCore.Functions.GetPlayerByCitizenId(citizenId)
    if targetP then
        setPlayerBusiness(targetP.source, nil)
        TriggerClientEvent('QBCore:Notify', targetP.source, '사업체에서 퇴사했습니다.', 'error', 5000)
    end
    return { ok = true }
end)