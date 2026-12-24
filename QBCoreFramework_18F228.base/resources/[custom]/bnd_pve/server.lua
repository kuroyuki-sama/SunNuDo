local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

-- 거점 상태: 'idle' | 'hacking' | 'combat' | 'lootable' | 'cooldown'
local SiteState = {}
local PlayerCooldowns = {}   -- [citizenid] = os.time() 만료 시각
local ActivePursuits = {}    -- [src] = { siteId, siteName, endsAt, cid, dirtyCash, items }
local AssignedContracts = {} -- [src] = siteId (소굴 브리핑에서 수락한 작전)

local function notify(src, msg, kind)
    TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', 5000)
end

local function v3(p)
    return vector3(p.x, p.y, p.z)
end

local function near(src, pos, radius)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return #(GetEntityCoords(ped) - v3(pos)) <= radius
end

local function countDutyPolice()
    local count = 0
    local policeSet = {}
    for _, jname in ipairs(Config.PoliceJobs or { 'police' }) do
        policeSet[jname] = true
    end
    for _, P in pairs(QBCore.Functions.GetQBPlayers()) do
        local j = P and P.PlayerData and P.PlayerData.job
        if j and j.onduty and (policeSet[j.name] or j.type == 'leo') then
            count = count + 1
        end
    end
    return count
end

local function isPolice(P)
    local j = P and P.PlayerData and P.PlayerData.job
    if not j then return false end
    if j.type == 'leo' then return true end
    for _, jname in ipairs(Config.PoliceJobs or { 'police' }) do
        if j.name == jname then return true end
    end
    return false
end

local function hasGang(P)
    local g = P and P.PlayerData and P.PlayerData.gang
    return g and g.name and g.name ~= 'none' and g.name ~= ''
end

local function isDeadOrCuffed(P)
    local m = P and P.PlayerData and P.PlayerData.metadata or {}
    return m.isdead or m.inlaststand or m.ishandcuffed or (m.bnd_jail and m.bnd_jail > 0)
end

local function getItemInfo(name)
    local items = QBCore.Shared and QBCore.Shared.Items
    if not items then
        pcall(function() items = exports['qb-core']:GetShared('Items') end)
    end
    return items and items[name]
end

local function hasReqItem(src, name)
    if not name or name == '' then return true end
    if GetResourceState('qb-inventory') ~= 'started' then return false end
    local ok, cnt = pcall(function() return exports['qb-inventory']:GetItemCount(src, name) end)
    return ok and (tonumber(cnt) or 0) >= 1
end

local function addRep(src, delta)
    if delta == 0 or GetResourceState('bnd_underground') ~= 'started' then return end
    pcall(function() exports['bnd_underground']:AddRep(src, delta) end)
end

local function alertPolice(src, title, msg, seconds)
    if GetResourceState('bnd_police') == 'started' then
        pcall(function()
            exports['bnd_police']:TrackSuspect(src, title, msg, seconds or 120)
        end)
    end
end

local function stopPoliceTrack(src)
    if GetResourceState('bnd_police') == 'started' then
        pcall(function()
            exports['bnd_police']:StopTrack(src)
        end)
    end
end

local function initStates()
    for i = 1, #(Config.Sites or {}) do
        if not SiteState[i] then
            SiteState[i] = {
                status = 'idle',
                raider = nil,
                raiderCid = nil,
                guardsLeft = 0,
                cooldownUntil = 0,
                startedAt = 0,
            }
        end
    end
end

local function publicSnapshot()
    initStates()
    local now = os.time()
    local out = {}
    for i, st in pairs(SiteState) do
        if st.status == 'cooldown' and now >= (st.cooldownUntil or 0) then
            st.status = 'idle'
            st.raider = nil
            st.raiderCid = nil
            st.guardsLeft = 0
        end
        out[i] = {
            status = st.status,
            raider = st.raider,
            guardsLeft = st.guardsLeft,
            cooldownLeft = st.status == 'cooldown' and math.max(0, (st.cooldownUntil or 0) - now) or 0,
        }
    end
    return out
end

local function broadcastStates(target)
    TriggerClientEvent('bnd_pve:client:syncStates', target or -1, publicSnapshot())
end

local function resetSite(siteId, cooldownSec, reasonMsg)
    local st = SiteState[siteId]
    if not st then return end
    local site = Config.Sites[siteId]
    local prevRaider = st.raider
    if prevRaider and GetPlayerName(prevRaider) then
        TriggerClientEvent('bnd_pve:client:cleanupGuards', prevRaider, siteId)
        if reasonMsg then
            notify(prevRaider, reasonMsg, 'error')
            TriggerClientEvent('bnd_pve:client:heistOutcome', prevRaider, {
                passed = false,
                siteName = site and site.name or 'PVE 거점',
                reason = reasonMsg,
                repDelta = -(Config.RepLoss or 10),
            })
        end
    end
    TriggerClientEvent('bnd_pve:client:siteEnded', -1, siteId)
    if cooldownSec and cooldownSec > 0 then
        st.status = 'cooldown'
        st.cooldownUntil = os.time() + cooldownSec
    else
        st.status = 'idle'
        st.cooldownUntil = 0
    end
    st.raider = nil
    st.raiderCid = nil
    st.guardsLeft = 0
    st.startedAt = 0
    broadcastStates()
end

--------------------------------------------------------------------------------
-- 초기 동기화
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_pve:server:requestSync', function()
    broadcastStates(source)
end)

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    initStates()
    SetTimeout(1000, function() broadcastStates() end)
end)

--------------------------------------------------------------------------------
-- 0단계: 소굴 작전관 브리핑 수락 (GTA5 스토리모드 습격 개시)
--------------------------------------------------------------------------------
local function assignContractToPlayer(src, siteId)
    initStates()
    siteId = tonumber(siteId)
    local site = siteId and Config.Sites[siteId]
    local st = siteId and SiteState[siteId]
    local P = QBCore.Functions.GetPlayer(src)
    if not site or not st or not P then
        return false, '거점 정보를 찾을 수 없어요.'
    end

    if not Config.AllowPoliceHeist and isPolice(P) then
        return false, '경찰 직업은 습격 작전에 참여할 수 없어요.'
    end

    if Config.GangOnly and not hasGang(P) then
        return false, '갱단 소속만 습격 작전에 참여할 수 있어요.'
    end

    local now = os.time()
    if st.status == 'cooldown' and now < (st.cooldownUntil or 0) then
        local mins = math.ceil((st.cooldownUntil - now) / 60)
        return false, ('해당 거점은 현재 보안 복구 중이에요. (약 %d분 남음)'):format(mins)
    end

    if st.status ~= 'idle' and st.status ~= 'cooldown' then
        return false, '이미 다른 팀이 해당 거점에서 작전을 수행하고 있어요.'
    end

    AssignedContracts[src] = siteId
    TriggerClientEvent('bnd_pve:client:assignHeist', src, {
        siteId = siteId,
        name = site.name,
        difficulty = site.difficulty or '중',
        briefing = site.briefing or '',
        terminal = { x = site.terminal.x, y = site.terminal.y, z = site.terminal.z },
        cashMin = site.cashMin or 0,
        cashMax = site.cashMax or 0,
    })
    return true
end

exports('AssignHeistContract', function(src, siteId)
    return assignContractToPlayer(src, siteId)
end)

RegisterNetEvent('bnd_pve:server:acceptContract', function(siteId)
    local src = source
    local ok, err = assignContractToPlayer(src, siteId)
    if not ok and err then
        notify(src, err, 'error')
    end
end)

--------------------------------------------------------------------------------
-- 1단계: 보안 단말기 해킹 시작 가능 여부 검증
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_pve:server:canStart', function(src, cb, siteId)
    initStates()
    siteId = tonumber(siteId)
    local site = siteId and Config.Sites[siteId]
    local st = siteId and SiteState[siteId]
    local P = QBCore.Functions.GetPlayer(src)
    if not site or not st or not P then
        return cb(false, '거점 정보를 찾을 수 없어요.')
    end

    if isDeadOrCuffed(P) then
        return cb(false, '지금 상태에서는 습격을 시작할 수 없어요.')
    end

    if not Config.AllowPoliceHeist and isPolice(P) then
        return cb(false, '경찰 직업은 PVE 습격에 참여할 수 없어요.')
    end

    if Config.GangOnly and not hasGang(P) then
        return cb(false, '갱단 소속만 PVE 습격에 참여할 수 있어요.')
    end

    if Config.RequireBriefing and AssignedContracts[src] ~= siteId then
        return cb(false, '먼저 언더그라운드 강실장에게 작전 브리핑을 받아야 해요.')
    end

    if not near(src, site.terminal, 4.5) then
        return cb(false, '보안 단말기 가까이에서 시도해 주세요.')
    end

    local now = os.time()
    if st.status == 'cooldown' then
        if now >= st.cooldownUntil then
            st.status = 'idle'
        else
            local mins = math.ceil((st.cooldownUntil - now) / 60)
            return cb(false, ('이 거점은 아직 경계가 삼엄해요. 약 %d분 뒤에 다시 시도해 주세요.'):format(mins))
        end
    end

    if st.status ~= 'idle' then
        return cb(false, '이미 다른 팀이 이 거점을 습격하고 있어요.')
    end

    for id, other in pairs(SiteState) do
        if id ~= siteId and other.raider == src and (other.status == 'hacking' or other.status == 'combat' or other.status == 'lootable') then
            return cb(false, '이미 진행 중인 습격이 있어요.')
        end
    end

    if ActivePursuits[src] and now < ActivePursuits[src].endsAt then
        return cb(false, '경찰 추적을 따돌린 뒤에 다시 시도해 주세요.')
    end

    local cid = P.PlayerData.citizenid
    local pcd = PlayerCooldowns[cid] or 0
    if now < pcd then
        local mins = math.ceil((pcd - now) / 60)
        return cb(false, ('개인 습격 대기시간이 %d분 남았어요.'):format(mins))
    end

    local cops = countDutyPolice()
    if cops < (Config.MinPolice or 0) then
        return cb(false, ('출근한 경찰이 최소 %d명 이상 있어야 시작할 수 있어요. (현재 %d명)'):format(Config.MinPolice, cops))
    end

    local reqItem = Config.RequireItem
    if reqItem and reqItem ~= '' then
        if not hasReqItem(src, reqItem) then
            local info = getItemInfo(reqItem)
            local label = info and info.label or reqItem
            return cb(false, ('보안 해킹을 하려면 [%s] 아이템이 필요해요.'):format(label))
        end
        if Config.ConsumeItem and GetResourceState('qb-inventory') == 'started' then
            pcall(function()
                exports['qb-inventory']:RemoveItem(src, reqItem, 1, false, 'bnd_pve:start')
            end)
        end
    end

    st.status = 'hacking'
    st.raider = src
    st.raiderCid = cid
    st.startedAt = now
    broadcastStates()

    cb(true, {
        nodes = Config.HackNodes or 5,
        duration = Config.HackDuration or 25,
        siteName = site.name,
    })
end)

--------------------------------------------------------------------------------
-- 해킹 결과 처리
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_pve:server:hackResult', function(siteId, success)
    local src = source
    siteId = tonumber(siteId)
    local site = siteId and Config.Sites[siteId]
    local st = siteId and SiteState[siteId]
    if not site or not st or st.status ~= 'hacking' or st.raider ~= src then return end

    if not success then
        addRep(src, -(Config.RepLoss or 10))
        if Config.AlertOnStart then
            alertPolice(src, '🚨 보안 단말기 침입 시도 · ' .. site.name, '보안 해킹 시도가 감지되었어요!', 90)
        end
        resetSite(siteId, Config.FailCooldown or 300, '보안 해킹에 실패해 경보가 울렸어요!')
        return
    end

    local guardCount = #(site.guards or {})
    st.status = guardCount > 0 and 'combat' or 'lootable'
    st.guardsLeft = guardCount
    st.startedAt = os.time()

    if Config.AlertOnStart then
        alertPolice(src, '🚨 PVE 거점 습격 경보 · ' .. site.name, '무장 괴한이 보안 단말기를 돌파했어요!', 180)
    end

    broadcastStates()
    TriggerClientEvent('bnd_pve:client:startCombat', src, siteId)
    notify(src, ('보안 해킹 성공! 무장 경비 %d명을 모두 제압하고 보급 상자를 확보하세요.'):format(guardCount), 'success')
end)

--------------------------------------------------------------------------------
-- 2단계: 무장 경비 처치 보고
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_pve:server:guardKilled', function(siteId, remaining)
    local src = source
    siteId = tonumber(siteId)
    local site = siteId and Config.Sites[siteId]
    local st = siteId and SiteState[siteId]
    if not site or not st or st.status ~= 'combat' or st.raider ~= src then return end

    remaining = math.max(0, math.min(#(site.guards or {}), tonumber(remaining) or 0))
    if remaining < st.guardsLeft then
        st.guardsLeft = remaining
    end

    if st.guardsLeft <= 0 then
        st.guardsLeft = 0
        st.status = 'lootable'
        notify(src, '무장 경비를 모두 제압했어요! 이제 보급 상자에서 전리품을 회수하세요.', 'success')
    end
    broadcastStates()
end)

--------------------------------------------------------------------------------
-- 3단계: 보급 상자 전리품 회수 → 보상 지급 + 10분 경찰 추격전 시작
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_pve:server:claimLoot', function(siteId)
    local src = source
    siteId = tonumber(siteId)
    local site = siteId and Config.Sites[siteId]
    local st = siteId and SiteState[siteId]
    local P = QBCore.Functions.GetPlayer(src)
    if not site or not st or not P then return end
    if st.status ~= 'lootable' then
        return notify(src, '아직 보급 상자를 열 수 없어요. 남은 경비를 먼저 제압해 주세요.', 'error')
    end
    if not near(src, site.loot, 5.0) then
        return notify(src, '보급 상자 가까이에서 회수해 주세요.', 'error')
    end
    if isDeadOrCuffed(P) then
        return notify(src, '지금 상태에서는 회수할 수 없어요.', 'error')
    end

    local cash = math.random(site.cashMin or 200000, site.cashMax or 300000)
    local itemLogs = {}

    for _, it in ipairs(site.items or {}) do
        local qty = math.random(it.min or 1, it.max or 1)
        if qty > 0 then
            local info = getItemInfo(it.name)
            if info and GetResourceState('qb-inventory') == 'started' then
                local ok = pcall(function()
                    exports['qb-inventory']:AddItem(src, it.name, qty, false, nil, 'bnd_pve:loot')
                end)
                if ok then
                    itemLogs[#itemLogs + 1] = ('%s x%d'):format(info.label or it.name, qty)
                    pcall(function()
                        TriggerClientEvent('qb-inventory:client:ItemBox', src, info, 'add', qty)
                    end)
                else
                    cash = cash + (it.fallbackCash or 0) * qty
                end
            else
                cash = cash + (it.fallbackCash or 0) * qty
            end
        end
    end

    local paidAsDirty = false
    if Config.GiveDirtyMoney then
        if GetResourceState('bnd_dirtymoney') == 'started' then
            local ok, added = pcall(function()
                return exports['bnd_dirtymoney']:AddDirtyMoney(src, cash, 'bnd_pve:loot_dirty')
            end)
            if ok and added then
                paidAsDirty = true
            end
        end
        if not paidAsDirty and Config.DirtyMoneyItem and Config.DirtyMoneyItem ~= '' then
            local dInfo = getItemInfo(Config.DirtyMoneyItem)
            if dInfo and GetResourceState('qb-inventory') == 'started' then
                local ok = pcall(function()
                    exports['qb-inventory']:AddItem(src, Config.DirtyMoneyItem, cash, false, nil, 'bnd_pve:loot_dirty')
                end)
                if ok then
                    paidAsDirty = true
                    pcall(function()
                        TriggerClientEvent('qb-inventory:client:ItemBox', src, dInfo, 'add', cash)
                    end)
                end
            end
        end
    end
    if not paidAsDirty then
        P.Functions.AddMoney('cash', cash, 'bnd_pve:loot')
    end

    AssignedContracts[src] = nil
    local cid = P.PlayerData.citizenid
    PlayerCooldowns[cid] = os.time() + (Config.PlayerCooldown or 3600)
    resetSite(siteId, Config.GlobalCooldown or 1800)

    local pursuitSec = Config.PursuitSeconds or 600
    ActivePursuits[src] = {
        siteId = siteId,
        siteName = site.name,
        endsAt = os.time() + pursuitSec,
        cid = cid,
        dirtyCash = cash,
        paidAsDirty = paidAsDirty,
        items = itemLogs,
    }

    alertPolice(
        src,
        '🚨 PVE 습격 도주범 · ' .. site.name,
        ('전리품을 탈취해 도주 중이에요! (%d분 동안 실시간 위치 추적)'):format(math.floor(pursuitSec / 60)),
        pursuitSec
    )

    TriggerClientEvent('bnd_pve:client:startPursuit', src, site.name, pursuitSec)

    local rewardLabel = paidAsDirty and '검은돈' or '현금'
    local rewardText = ('전리품 회수 완료! %s %s원'):format(rewardLabel, tostring(cash):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', ''))
    if #itemLogs > 0 then
        rewardText = rewardText .. ' · ' .. table.concat(itemLogs, ', ')
    end
    notify(src, rewardText, 'success')
    notify(src, ('⚠️ 지금부터 %d분 동안 경찰에게 실시간 위치가 추적돼요! 끝까지 따돌리세요!'):format(math.floor(pursuitSec / 60)), 'error')
end)

--------------------------------------------------------------------------------
-- 감시 루프: 거점 이탈/사망 감시 + 10분 경찰 추격전 판정
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        Wait(2000)
        local now = os.time()

        for siteId, st in pairs(SiteState) do
            if st.status == 'hacking' or st.status == 'combat' or st.status == 'lootable' then
                local src = st.raider
                local P = src and QBCore.Functions.GetPlayer(src)
                local site = Config.Sites[siteId]
                if not P or not site then
                    resetSite(siteId, Config.FailCooldown or 300)
                elseif isDeadOrCuffed(P) then
                    addRep(src, -(Config.RepLoss or 10))
                    resetSite(siteId, Config.FailCooldown or 300, '작전 중 제압당해 습격에 실패했어요.')
                elseif not near(src, site.terminal, Config.MaxDistanceFromSite or 120.0) then
                    resetSite(siteId, Config.FailCooldown or 300, '거점에서 너무 멀어져 습격이 취소됐어요.')
                elseif now - (st.startedAt or now) > 900 then
                    resetSite(siteId, Config.FailCooldown or 300, '작전 제한 시간이 지나 습격이 종료됐어요.')
                end
            elseif st.status == 'cooldown' and now >= (st.cooldownUntil or 0) then
                st.status = 'idle'
                broadcastStates()
            end
        end

        for src, pinfo in pairs(ActivePursuits) do
            local P = QBCore.Functions.GetPlayer(src)
            if not P then
                ActivePursuits[src] = nil
                stopPoliceTrack(src)
            elseif isDeadOrCuffed(P) then
                ActivePursuits[src] = nil
                stopPoliceTrack(src)
                addRep(src, -(Config.RepLoss or 10))
                TriggerClientEvent('bnd_pve:client:endPursuit', src, false)
                TriggerClientEvent('bnd_pve:client:heistOutcome', src, {
                    passed = false,
                    siteName = pinfo.siteName,
                    reason = '도주 중 체포되거나 기절해 추적 돌파에 실패했어요.',
                    repDelta = -(Config.RepLoss or 10),
                })
                notify(src, '도주 중 체포되거나 기절해 추격전에서 실패했어요.', 'error')
            elseif now >= pinfo.endsAt then
                ActivePursuits[src] = nil
                stopPoliceTrack(src)
                local bonus = Config.PursuitSurviveBonus or 0
                if bonus > 0 then
                    P.Functions.AddMoney('cash', bonus, 'bnd_pve:pursuit_win')
                end
                local repGain = Config.RepGain or 15
                addRep(src, repGain)
                TriggerClientEvent('bnd_pve:client:endPursuit', src, true)
                TriggerClientEvent('bnd_pve:client:heistOutcome', src, {
                    passed = true,
                    siteName = pinfo.siteName,
                    dirtyCash = pinfo.dirtyCash or 0,
                    paidAsDirty = pinfo.paidAsDirty == true,
                    items = pinfo.items or {},
                    escapeBonus = bonus,
                    repDelta = repGain,
                })
                notify(src, ('경찰 추적을 완전히 따돌렸어요! 도주 보너스 %s원과 평판을 얻었어요.'):format(
                    tostring(bonus):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
                ), 'success')
            end
        end
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    AssignedContracts[src] = nil
    if ActivePursuits[src] then
        ActivePursuits[src] = nil
        stopPoliceTrack(src)
    end
    for siteId, st in pairs(SiteState) do
        if st.raider == src and (st.status == 'hacking' or st.status == 'combat' or st.status == 'lootable') then
            resetSite(siteId, Config.FailCooldown or 300)
        end
    end
end)

--------------------------------------------------------------------------------
-- 관리자 명령어: /pvepoint [거점번호] [terminal|loot|guard] [경비번호]
--------------------------------------------------------------------------------
QBCore.Commands.Add('pvepoint', 'PVE 습격 거점 좌표를 내 위치로 저장 (관리자)', {
    { name = '거점번호', help = '1~4 (번호 없이 입력하면 목록 표시)' },
    { name = '종류', help = 'terminal (해킹단말기) · loot (보급상자) · guard (경비)' },
    { name = '경비번호', help = 'guard 일 때 1~6 번호' },
}, false, function(src, args)
    local sid = tonumber(args[1])
    local kind = args[2]
    local site = sid and Config.Sites[sid]
    if not site or (kind ~= 'terminal' and kind ~= 'loot' and kind ~= 'guard') then
        for i, s in ipairs(Config.Sites) do
            notify(src, ('%d · %s (난이도 %s · 경비 %d명)'):format(i, s.name, s.difficulty or '-', #(s.guards or {})))
        end
        return notify(src, '예: /pvepoint 1 terminal · /pvepoint 1 loot · /pvepoint 1 guard 2', 'primary')
    end

    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local val = { x = c.x, y = c.y, z = c.z, w = h }
    local path

    if kind == 'guard' then
        local gid = tonumber(args[3])
        if not gid or gid < 1 or gid > 12 then
            return notify(src, '경비 번호를 1~12 사이로 입력해 주세요. 예: /pvepoint 1 guard 1', 'error')
        end
        path = ('Sites.%d.guards.%d'):format(sid, gid)
        site.guards[gid] = vector4(val.x, val.y, val.z, val.w)
    else
        path = ('Sites.%d.%s'):format(sid, kind)
        site[kind] = vector4(val.x, val.y, val.z, val.w)
    end

    local ok = GetResourceState('bnd_dev') == 'started' and pcall(function()
        return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), path, val)
    end)

    TriggerClientEvent('bnd_pve:client:updatePoint', -1, sid, kind, tonumber(args[3]), val)

    if ok then
        notify(src, ('%s · %s 위치를 지금 자리로 저장했어요.'):format(site.name, path), 'success')
    else
        notify(src, ('%s · %s 위치를 이번 서버 가동 동안 적용했어요. (영구 저장은 bnd_dev 필요)'):format(site.name, path), 'primary')
    end
end, 'admin')

QBCore.Commands.Add('pvereset', '특정 PVE 거점 쿨타임 초기화 (관리자)', {
    { name = '거점번호', help = '1~4' },
}, false, function(src, args)
    local sid = tonumber(args[1])
    if not sid or not Config.Sites[sid] then
        return notify(src, '초기화할 거점 번호(1~4)를 입력해 주세요.', 'error')
    end
    resetSite(sid, 0)
    notify(src, ('%s 거점을 대기 상태로 초기화했어요.'):format(Config.Sites[sid].name), 'success')
end, 'admin')

-- 경찰 추격전 중인지 (언더그라운드 출입 막기 · bnd_hideout)
exports('InPursuit', function(src)
    local p = ActivePursuits[tonumber(src)]
    return p ~= nil and os.time() < p.endsAt
end)
exports('GetSitesStatus', function()
    local snap = publicSnapshot()
    local list = {}
    for i, site in ipairs(Config.Sites or {}) do
        local st = snap[i] or { status = 'idle', guardsLeft = 0, cooldownLeft = 0 }
        local lootPreview = {}
        for _, it in ipairs(site.items or {}) do
            local info = getItemInfo(it.name)
            lootPreview[#lootPreview + 1] = {
                name = it.name,
                label = (info and info.label) or it.name,
                min = it.min or 1,
                max = it.max or 1,
            }
        end
        list[#list + 1] = {
            id = i,
            name = site.name,
            difficulty = site.difficulty or '중',
            briefing = site.briefing or '',
            status = st.status,
            guardsLeft = st.guardsLeft or 0,
            totalGuards = #(site.guards or {}),
            cooldownLeft = st.cooldownLeft or 0,
            cashMin = site.cashMin or 0,
            cashMax = site.cashMax or 0,
            lootPreview = lootPreview,
            terminal = { x = site.terminal.x, y = site.terminal.y, z = site.terminal.z },
        }
    end
    return {
        sites = list,
        dutyPolice = countDutyPolice(),
        minPolice = Config.MinPolice or 0,
    }
end)
