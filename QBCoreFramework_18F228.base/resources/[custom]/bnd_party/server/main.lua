local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local Parties = {}      -- [파티 번호] = { id, leader, members = { 플레이어 번호, ... } }
local PlayerParty = {}  -- [플레이어 번호] = 파티 번호
local Invites = {}      -- [초대받은 사람] = { from, expires }
local NameCache = {}    -- 접속이 끊긴 순간에도 이름을 보여 주려고 기억해 둠
local Seq = 0

--------------------------------------------------------------------------------
-- 도우미
--------------------------------------------------------------------------------
local function notify(src, msg, nType, length)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', length or 5000)
end

local function charName(src)
    local Player = QBCore.Functions.GetPlayer(src)
    if Player then
        local ci = Player.PlayerData.charinfo or {}
        local name = (ci.lastname or '') .. (ci.firstname or '')
        if name ~= '' then
            NameCache[src] = name
            return name
        end
    end
    return NameCache[src] or GetPlayerName(src) or ('#' .. tostring(src))
end

local function indexOf(list, value)
    for i, v in ipairs(list) do
        if v == value then return i end
    end
    return nil
end

local function snapshot(p)
    local members = {}
    for _, m in ipairs(p.members) do
        members[#members + 1] = { id = m, name = charName(m), leader = (m == p.leader) }
    end
    return { id = p.id, leader = p.leader, members = members, max = Config.MaxSize }
end

local function sync(p)
    local data = snapshot(p)
    for _, m in ipairs(p.members) do
        TriggerClientEvent('bnd_party:client:update', m, data)
    end
    TriggerEvent('bnd_party:server:changed', p.id, data)
end

local function disband(p, msg)
    for _, m in ipairs(p.members) do
        PlayerParty[m] = nil
        TriggerClientEvent('bnd_party:client:update', m, nil)
        if msg then notify(m, msg, 'primary') end
    end
    Parties[p.id] = nil
    TriggerEvent('bnd_party:server:changed', p.id, nil)
end

local function removeMember(src, msg)
    local id = PlayerParty[src]
    if not id then return end
    PlayerParty[src] = nil
    TriggerClientEvent('bnd_party:client:update', src, nil)

    local p = Parties[id]
    if not p then return end
    local i = indexOf(p.members, src)
    if i then table.remove(p.members, i) end

    if #p.members <= 1 then
        disband(p, '파티원이 모두 나가서 파티가 해산됐어요.')
        return
    end
    if p.leader == src then
        p.leader = p.members[1]
        notify(p.leader, '당신이 새 파티장이 됐어요.', 'primary')
    end
    for _, m in ipairs(p.members) do
        notify(m, msg, 'primary')
    end
    sync(p)
end

local function partyOf(src)
    local id = PlayerParty[src]
    return id and Parties[id] or nil
end

--------------------------------------------------------------------------------
-- 초대 / 수락
--------------------------------------------------------------------------------
local function invite(src, target)
    target = tonumber(target)
    if not target or target == src then
        return notify(src, '초대할 플레이어 번호를 확인해 주세요.', 'error')
    end
    if not QBCore.Functions.GetPlayer(target) then
        return notify(src, '그 번호의 플레이어가 없어요.', 'error')
    end

    local p = partyOf(src)
    if p then
        if p.leader ~= src then return notify(src, '파티장만 초대할 수 있어요.', 'error') end
        if #p.members >= Config.MaxSize then
            return notify(src, ('파티는 최대 %d명이에요.'):format(Config.MaxSize), 'error')
        end
    end
    if PlayerParty[target] then
        if PlayerParty[target] == PlayerParty[src] then
            return notify(src, '이미 같은 파티예요.', 'error')
        end
        return notify(src, '상대가 이미 다른 파티에 있어요.', 'error')
    end
    local pending = Invites[target]
    if pending and pending.expires > os.time() and pending.from ~= src then
        return notify(src, '상대가 다른 초대를 확인하고 있어요. 잠시 뒤에 다시 해 주세요.', 'error')
    end
    if Config.InviteDistance > 0 then
        local a = GetEntityCoords(GetPlayerPed(src))
        local b = GetEntityCoords(GetPlayerPed(target))
        if #(a - b) > Config.InviteDistance then
            return notify(src, ('초대할 사람이 %dm 안에 있어야 해요.'):format(math.floor(Config.InviteDistance)), 'error')
        end
    end

    Invites[target] = { from = src, expires = os.time() + Config.InviteTimeout }
    TriggerClientEvent('bnd_party:client:invite', target, src, charName(src), Config.InviteTimeout)
    notify(src, ('%s님에게 파티 초대를 보냈어요.'):format(charName(target)), 'success')
end

local function respond(src, accept)
    local inv = Invites[src]
    Invites[src] = nil
    TriggerClientEvent('bnd_party:client:inviteClear', src)
    if not inv or inv.expires < os.time() then
        return notify(src, '초대 시간이 지났어요.', 'error')
    end

    local from = inv.from
    if not accept then
        notify(from, ('%s님이 파티 초대를 거절했어요.'):format(charName(src)), 'error')
        return
    end
    if not QBCore.Functions.GetPlayer(from) then
        return notify(src, '초대한 사람이 나갔어요.', 'error')
    end
    if PlayerParty[src] then
        return notify(src, '이미 파티에 들어가 있어요.', 'error')
    end

    local p = partyOf(from)
    if p then
        if p.leader ~= from then return notify(src, '초대한 사람이 이제 파티장이 아니에요.', 'error') end
        if #p.members >= Config.MaxSize then return notify(src, '파티 인원이 가득 찼어요.', 'error') end
    else
        Seq = Seq + 1
        p = { id = Seq, leader = from, members = { from } }
        Parties[Seq] = p
        PlayerParty[from] = Seq
    end

    p.members[#p.members + 1] = src
    PlayerParty[src] = p.id
    local name = charName(src)
    for _, m in ipairs(p.members) do
        notify(m, ('%s님이 파티에 들어왔어요.'):format(name), 'success')
    end
    sync(p)
end

--------------------------------------------------------------------------------
-- 파티장 기능 / 나가기
--------------------------------------------------------------------------------
local function leave(src)
    if not PlayerParty[src] then
        return notify(src, '파티에 들어가 있지 않아요.', 'error')
    end
    local name = charName(src)
    notify(src, '파티에서 나왔어요.', 'primary')
    removeMember(src, ('%s님이 파티에서 나갔어요.'):format(name))
end

local function kick(src, target)
    target = tonumber(target)
    local p = partyOf(src)
    if not p or p.leader ~= src then return notify(src, '파티장만 내보낼 수 있어요.', 'error') end
    if not target or target == src or PlayerParty[target] ~= p.id then
        return notify(src, '우리 파티원이 아니에요.', 'error')
    end
    local name = charName(target)
    notify(target, '파티에서 내보내졌어요.', 'error')
    removeMember(target, ('%s님이 파티에서 내보내졌어요.'):format(name))
end

local function promote(src, target)
    target = tonumber(target)
    local p = partyOf(src)
    if not p or p.leader ~= src then return notify(src, '파티장만 넘길 수 있어요.', 'error') end
    if not target or target == src or PlayerParty[target] ~= p.id then
        return notify(src, '우리 파티원이 아니에요.', 'error')
    end
    p.leader = target
    local name = charName(target)
    for _, m in ipairs(p.members) do
        notify(m, ('%s님이 새 파티장이 됐어요.'):format(name), 'primary')
    end
    sync(p)
end

RegisterNetEvent('bnd_party:server:invite', function(target) invite(source, target) end)
RegisterNetEvent('bnd_party:server:respond', function(accept) respond(source, accept == true) end)
RegisterNetEvent('bnd_party:server:leave', function() leave(source) end)
RegisterNetEvent('bnd_party:server:kick', function(target) kick(source, target) end)
RegisterNetEvent('bnd_party:server:promote', function(target) promote(source, target) end)

RegisterNetEvent('bnd_party:server:requestSync', function()
    local src = source
    local p = partyOf(src)
    TriggerClientEvent('bnd_party:client:update', src, p and snapshot(p) or nil)
end)

--------------------------------------------------------------------------------
-- 명령어
--------------------------------------------------------------------------------
QBCore.Commands.Add('pleave', '파티에서 나가기', {}, false, function(source) leave(source) end, 'user')

QBCore.Commands.Add('pkick', '파티원 내보내기 (파티장)', {
    { name = 'ID', help = '내보낼 플레이어 번호' },
}, true, function(source, args) kick(source, args[1]) end, 'user')

QBCore.Commands.Add('pleader', '파티장 넘기기 (파티장)', {
    { name = 'ID', help = '새 파티장 플레이어 번호' },
}, true, function(source, args) promote(source, args[1]) end, 'user')

if Config.PartyChat then
    QBCore.Commands.Add('p', '파티 채팅', {
        { name = '내용', help = '파티원에게 보낼 말' },
    }, true, function(source, args)
        local src = source
        local p = partyOf(src)
        if not p then return notify(src, '파티에 들어가 있지 않아요.', 'error') end
        local msg = table.concat(args, ' ')
        if msg == '' then return end
        local name = charName(src)
        for _, m in ipairs(p.members) do
            TriggerClientEvent('chat:addMessage', m, {
                color = { 46, 204, 113 },
                multiline = true,
                args = { ('[파티] %s'):format(name), msg },
            })
        end
    end, 'user')
end

--------------------------------------------------------------------------------
-- 파티원 위치 (지도 표시용)
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        Wait(Config.BlipInterval * 1000)
        if Config.ShowMemberBlips then
            for _, p in pairs(Parties) do
                if #p.members >= 2 then
                    local list = {}
                    for _, m in ipairs(p.members) do
                        local ped = GetPlayerPed(m)
                        if ped and ped ~= 0 then
                            local c = GetEntityCoords(ped)
                            list[#list + 1] = { id = m, x = c.x, y = c.y, z = c.z, name = charName(m) }
                        end
                    end
                    for _, m in ipairs(p.members) do
                        TriggerClientEvent('bnd_party:client:positions', m, list)
                    end
                end
            end
        end
    end
end)

--------------------------------------------------------------------------------
-- 접속 종료 / 캐릭터 로그아웃
--------------------------------------------------------------------------------
local function cleanupInvites(src)
    Invites[src] = nil
    for target, inv in pairs(Invites) do
        if inv.from == src then
            Invites[target] = nil
            TriggerClientEvent('bnd_party:client:inviteClear', target)
        end
    end
end

AddEventHandler('playerDropped', function()
    local src = source
    cleanupInvites(src)
    if PlayerParty[src] then
        removeMember(src, ('%s님의 연결이 끊겨 파티에서 나갔어요.'):format(charName(src)))
    end
    NameCache[src] = nil
end)

AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
    cleanupInvites(src)
    if PlayerParty[src] then
        removeMember(src, ('%s님이 파티에서 나갔어요.'):format(charName(src)))
    end
end)

--------------------------------------------------------------------------------
-- 다른 모드에서 쓰는 기능
--   exports.bnd_party:GetParty(source)        -> { id, leader, members = { 번호... } } 또는 nil
--   exports.bnd_party:GetPartyMembers(source) -> 파티원 번호 목록 (파티가 없으면 { source })
--   exports.bnd_party:IsPartyLeader(source)   -> true / false
--------------------------------------------------------------------------------
local function copy(list)
    local out = {}
    for i, v in ipairs(list) do out[i] = v end
    return out
end

exports('GetParty', function(src)
    local p = partyOf(src)
    if not p then return nil end
    return { id = p.id, leader = p.leader, members = copy(p.members) }
end)

exports('GetPartyMembers', function(src)
    local p = partyOf(src)
    if not p then return { src } end
    return copy(p.members)
end)

exports('IsPartyLeader', function(src)
    local p = partyOf(src)
    return p ~= nil and p.leader == src
end)

-- 근처 목록에 쓸 이름을 서버 번호 → 이름으로 돌려줘요 (최대 20명)
QBCore.Functions.CreateCallback('bnd_party:server:names', function(src, cb, ids)
    local out = {}
    if type(ids) == 'table' then
        for i, id in ipairs(ids) do
            if i > 20 then break end
            id = tonumber(id)
            if id and GetPlayerName(id) then out[tostring(id)] = charName(id) end
        end
    end
    cb(out)
end)