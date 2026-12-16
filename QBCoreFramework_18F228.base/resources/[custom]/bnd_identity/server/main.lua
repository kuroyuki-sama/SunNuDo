local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local Known = {}     -- [citizenid] = { [아는 사람 citizenid] = 이름 }
local LastShow = {}  -- [플레이어] = 마지막으로 보여준 시각 (연타 막기)

--------------------------------------------------------------------------------
-- 도우미
--------------------------------------------------------------------------------
local function notify(src, msg, nType, length)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', length or 5000)
end

local function nameOf(P)
    local ci = P.PlayerData.charinfo or {}
    return (ci.lastname or '') .. (ci.firstname or '')
end

local function knownOf(cid)
    if Known[cid] then return Known[cid] end
    local ok, data = pcall(json.decode, GetResourceKvpString('k:' .. cid) or '')
    Known[cid] = (ok and type(data) == 'table') and data or {}
    return Known[cid]
end

local function save(cid)
    SetResourceKvp('k:' .. cid, json.encode(Known[cid] or {}))
end

local function distance(a, b)
    local pa, pb = GetEntityCoords(GetPlayerPed(a)), GetEntityCoords(GetPlayerPed(b))
    local dx, dy, dz = pa.x - pb.x, pa.y - pb.y, pa.z - pb.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- 이름 위 배지 (직업별 색 · 글자: config.lua 의 Config.Tags)
local function badgeOf(P)
    local b = Config.TagFor(P.PlayerData.job, P.PlayerData.gang)
    -- 그룹(갱단 · 사업체)이 정한 이름표 이모지 (bnd_group MDT › 관리자)
    -- 갱단이면 '갱단 이름 · 계급' (계급 이름은 bnd_group MDT 계급표 기준)
    local gang = P.PlayerData.gang or {}
    if gang.name and gang.name ~= 'none' and GetResourceState('bnd_group') == 'started' then
        local ok, tag = pcall(function() return exports.bnd_group:TagOf(P.PlayerData.source) end)
        if ok and type(tag) == 'table' and tag.label then
            b.t = (tag.rank and tag.rank ~= '') and (tag.label .. ' · ' .. tag.rank) or tag.label
            if tag.emoji then b.t = tag.emoji .. ' ' .. b.t end
        end
    end
    -- 사업체 직원이면 시민 이름표 대신 '사업체 이름 · 직급' (색은 시민 색 그대로 · 갱단 · 근무 중 직업이 먼저)
    if b.t == Config.CivilianTag.text and GetResourceState('bnd_group') == 'started' then
        local ok, tag = pcall(function() return exports.bnd_group:BusinessTag(P.PlayerData.source) end)
        if ok and type(tag) == 'table' and tag.label then
            b.t = (tag.rank and tag.rank ~= '') and (tag.label .. ' · ' .. tag.rank) or tag.label
            if tag.emoji then b.t = tag.emoji .. ' ' .. b.t end
        end
    end
    return b
end

-- 소속 (갱단이 있으면 갱단, 아니면 직업) - 신분증에 써요
local function belongOf(P)
    local gang = P.PlayerData.gang or {}
    if gang.name and gang.name ~= 'none' and gang.label then return gang.label end
    local job = P.PlayerData.job or {}
    -- 퇴근 중이면 신분증 소속도 '시민' (출근하면 다시 직업)
    if job.name and job.name ~= 'unemployed' and job.label and job.onduty ~= false then return job.label end
    return Config.CivilianLabel
end

-- 신분제 등급 (1등급이 가장 높음): bnd_underground 설정을 따르고, 꺼져 있으면 기본 규칙
local PUBLIC = { police = true, ambulance = true, reporter = true, cityhall = true }
local function classOf(rep, jobName)
    if GetResourceState('bnd_underground') == 'started' then
        local ok, c = pcall(function() return exports['bnd_underground']:ClassOf(rep, jobName) end)
        if ok and tonumber(c) then return tonumber(c) end
    end
    if jobName and PUBLIC[jobName] then return 1 end
    rep = tonumber(rep) or 0
    if rep >= 200 then return 1 elseif rep <= -200 then return 3 end
    return 2
end

local function rankOf(P)
    return classOf((P.PlayerData.metadata or {}).bnd_rep, P.PlayerData.job and P.PlayerData.job.name)
end

local function cardOf(P)
    local ci = P.PlayerData.charinfo or {}
    local meta = P.PlayerData.metadata or {}
    local lic = meta.licences or {}
    local driver = nil
    if lic.driver == true then driver = (meta.bnd_lic_date ~= nil and meta.bnd_lic_date ~= '') and meta.bnd_lic_date or '보유' end
    return {
        title = Config.CardTitle, mayor = Config.Mayor,
        citizenid = P.PlayerData.citizenid,
        name = nameOf(P),
        cls = rankOf(P),
        rank = rankOf(P) .. '등급 시민',
        belong = belongOf(P),
        birthdate = ci.birthdate,
        gender = ci.gender,
        driver = driver,
        issued = meta.bnd_issued or os.date('%Y.%m.%d'),
    }
end

-- viewer 가 subject 를 알게 됨
local function learn(viewer, subject)
    local vcid, scid = viewer.PlayerData.citizenid, subject.PlayerData.citizenid
    local list = knownOf(vcid)
    list[scid] = nameOf(subject)
    save(vcid)
    TriggerClientEvent('bnd_id:client:known', viewer.PlayerData.source, subject.PlayerData.source, nameOf(subject), badgeOf(subject))
end

-- 접속 중인 사람 가운데 내가 아는 사람 목록을 보내요
local function sendKnownList(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local mine = knownOf(P.PlayerData.citizenid)
    local list = {}
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if osrc ~= src and mine[OP.PlayerData.citizenid] then list[tostring(osrc)] = { name = nameOf(OP), badge = badgeOf(OP) } end
    end
    TriggerClientEvent('bnd_id:client:knownList', src, list)
    TriggerClientEvent('bnd_id:client:myBadge', src, badgeOf(P))
end

--------------------------------------------------------------------------------
-- 접속 / 나감
--------------------------------------------------------------------------------
AddEventHandler('QBCore:Server:PlayerLoaded', function(P)
    local src = P.PlayerData.source
    -- 신분증 발급일 (처음 들어온 날)
    if not (P.PlayerData.metadata or {}).bnd_issued then
        if P.Functions and P.Functions.SetMetaData then pcall(P.Functions.SetMetaData, 'bnd_issued', os.date('%Y.%m.%d')) end
    end
    sendKnownList(src)
    -- 이 사람을 아는 다른 사람들에게도 알려 줘요
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if osrc ~= src and knownOf(OP.PlayerData.citizenid)[P.PlayerData.citizenid] then
            TriggerClientEvent('bnd_id:client:known', osrc, src, nameOf(P), badgeOf(P))
        end
    end
end)

RegisterNetEvent('bnd_id:server:requestKnown', function()
    sendKnownList(source)
end)

local function gone(src)
    LastShow[src] = nil
    TriggerClientEvent('bnd_id:client:forget', -1, src)
end

AddEventHandler('QBCore:Server:OnPlayerUnload', gone)
AddEventHandler('playerDropped', function()
    local src = source
    if src then gone(src) end
end)

QBCore.Functions.CreateCallback('bnd_id:server:isAdmin', function(source, cb)
    cb(IsPlayerAceAllowed(source, 'command'))
end)

--------------------------------------------------------------------------------
-- 신분증 꺼내기: 내 화면 + 가까이 있는 사람 모두에게 보여요
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_id:server:show', function()
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    if os.time() - (LastShow[src] or 0) < 3 then return end
    LastShow[src] = os.time()
    local card = cardOf(P)
    TriggerClientEvent('bnd_id:client:card', src, card, src)       -- 내 화면에도 팝업
    local count = 0
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if osrc ~= src and distance(src, osrc) <= Config.ShowDistance + 1.0 then
            TriggerClientEvent('bnd_id:client:card', osrc, card, src)
            learn(OP, P)
            count = count + 1
        end
    end
    if count == 0 then
        notify(src, ('신분증을 꺼냈어요. %dm 안에 있는 사람에게 보여요.'):format(math.floor(Config.ShowDistance)), 'primary', 3500)
    else
        notify(src, ('%d명에게 신분증을 보여줬어요.'):format(count), 'success', 3500)
    end
end)

QBCore.Commands.Add('idcheck', '신원 조회 (경찰)', { { name = 'ID', help = '플레이어 번호' } }, true, function(source, args)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local job = P and P.PlayerData.job
    if not job or job.type ~= 'leo' or not job.onduty then
        return notify(src, '근무 중인 경찰만 신원 조회를 할 수 있어요.', 'error')
    end
    local target = tonumber(args[1])
    local T = target and QBCore.Functions.GetPlayer(target)
    if not T or target == src then return notify(src, '그 번호의 플레이어가 없어요.', 'error') end
    if distance(src, target) > 5.0 then return notify(src, '5m 안에 있는 사람만 조회할 수 있어요.', 'error') end
    TriggerClientEvent('bnd_id:client:card', src, cardOf(T), target)
    learn(P, T)
    notify(target, '경찰이 당신의 신원을 조회했어요.', 'primary', 5000)
end, 'user')

QBCore.Commands.Add('forgetid', '내가 아는 사람 목록에서 한 사람 지우기', { { name = 'ID', help = '플레이어 번호' } }, true, function(source, args)
    local P = QBCore.Functions.GetPlayer(source)
    local T = QBCore.Functions.GetPlayer(tonumber(args[1]) or -1)
    if not P or not T then return notify(source, '그 번호의 플레이어가 없어요.', 'error') end
    local list = knownOf(P.PlayerData.citizenid)
    list[T.PlayerData.citizenid] = nil
    save(P.PlayerData.citizenid)
    TriggerClientEvent('bnd_id:client:unknown', source, T.PlayerData.source)
    notify(source, '그 사람을 잊었어요. 다시 신분증을 봐야 이름이 보여요.', 'primary')
end, 'user')

-- 직업이 바뀌면 배지도 바꿔 줘요
local function onBadgeChange(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    TriggerClientEvent('bnd_id:client:myBadge', src, badgeOf(P))   -- 내 머리 위 이름표도
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if osrc ~= src and knownOf(OP.PlayerData.citizenid)[P.PlayerData.citizenid] then
            TriggerClientEvent('bnd_id:client:known', osrc, src, nameOf(P), badgeOf(P))
        end
    end
end
AddEventHandler('QBCore:Server:OnJobUpdate', function(src) onBadgeChange(src) end)
AddEventHandler('QBCore:Server:OnGangUpdate', function(src) onBadgeChange(src) end)
-- 그룹 이모지가 바뀌면 모든 갱단원 배지를 다시 보내요 (bnd_group)
AddEventHandler('bnd_id:server:refreshBadges', function(only)
    if only then return onBadgeChange(only) end
    for osrc in pairs(QBCore.Functions.GetQBPlayers()) do onBadgeChange(osrc) end
end)

-- 생년월일 고치기 (관리자): /setbirth 번호 1998-03-04
QBCore.Commands.Add('setbirth', '생년월일 고치기 (관리자)', {
    { name = 'ID', help = '플레이어 번호' }, { name = '생년월일', help = '예: 1998-03-04' } }, true, function(source, args)
    local P = QBCore.Functions.GetPlayer(tonumber(args[1]) or -1)
    if not P then return notify(source, '그 번호의 플레이어가 없어요.', 'error') end
    local b = tostring(args[2] or '')
    local y, m, d = b:match('^(%d%d%d%d)%-(%d%d)%-(%d%d)$')
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if not y or y < 1900 or m < 1 or m > 12 or d < 1 or d > 31 then return notify(source, '생년월일은 1998-03-04 처럼 적어 주세요.', 'error') end
    local ci = P.PlayerData.charinfo or {}
    ci.birthdate = b
    P.Functions.SetPlayerData('charinfo', ci)
    if P.Functions.Save then pcall(P.Functions.Save) end
    notify(source, ('%s 님 생년월일을 %s 로 바꿨어요.'):format(nameOf(P), b), 'success')
end, 'admin')
