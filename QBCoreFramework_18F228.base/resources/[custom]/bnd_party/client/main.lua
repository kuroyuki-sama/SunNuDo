local QBCore = exports['qb-core']:GetCoreObject()
local Party = nil       -- 서버에서 받은 파티 정보
local Pending = nil     -- 받은 초대 { from, name, expires }
local UiOpen = false
local Portraits = {}    -- [플레이어 번호] = { handle, url }
local Loading = {}      -- 얼굴 사진을 만드는 중인 번호 (같은 사진을 두 번 만들지 않게)
local Blips = {}        -- [플레이어 번호] = 지도 표시

local function selfId()
    return GetPlayerServerId(PlayerId())
end

--------------------------------------------------------------------------------
-- 얼굴 사진 (가까이 있는 사람만 만들 수 있어요. 멀면 이름 첫 글자로 표시)
--------------------------------------------------------------------------------
local function makePortrait(serverId)
    if Portraits[serverId] then return Portraits[serverId].url end
    if Loading[serverId] then return nil end
    local player = GetPlayerFromServerId(serverId)
    if player == -1 then return nil end
    local ped = GetPlayerPed(player)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return nil end

    Loading[serverId] = true
    local handle = RegisterPedheadshot(ped)
    local timeout = GetGameTimer() + 3000
    while not (IsPedheadshotReady(handle) and IsPedheadshotValid(handle)) do
        if GetGameTimer() > timeout then
            UnregisterPedheadshot(handle)
            Loading[serverId] = nil
            return nil
        end
        Wait(50)
    end
    local txd = GetPedheadshotTxdString(handle)
    local url = ('https://nui-img/%s/%s'):format(txd, txd)
    Portraits[serverId] = { handle = handle, url = url }
    Loading[serverId] = nil
    return url
end

local function dropPortrait(serverId)
    local p = Portraits[serverId]
    if p then
        UnregisterPedheadshot(p.handle)
        Portraits[serverId] = nil
    end
end

--------------------------------------------------------------------------------
-- 화면(NUI)에 파티 정보 보내기
--------------------------------------------------------------------------------
local function pushParty()
    local data = nil
    if Party then
        data = { id = Party.id, leader = Party.leader, max = Party.max, members = {} }
        for _, m in ipairs(Party.members) do
            data.members[#data.members + 1] = {
                id = m.id,
                name = m.name,
                leader = m.leader,
                portrait = Portraits[m.id] and Portraits[m.id].url or nil,
            }
        end
    end
    SendNUIMessage({ action = 'update', party = data, self = selfId(), maxSize = Config.MaxSize })
end

local function refreshPortraits()
    if Party then
        local keep = {}
        for _, m in ipairs(Party.members) do
            keep[m.id] = true
            if not Portraits[m.id] then makePortrait(m.id) end
        end
        for id in pairs(Portraits) do
            if not keep[id] and not (Pending and Pending.from == id) then dropPortrait(id) end
        end
    end
    pushParty()
end

--------------------------------------------------------------------------------
-- 지도 표시
--------------------------------------------------------------------------------
local function clearBlips()
    for _, blip in pairs(Blips) do
        RemoveBlip(blip)
    end
    Blips = {}
end

RegisterNetEvent('bnd_party:client:positions', function(list)
    if not Party then return clearBlips() end
    local me = selfId()
    local seen = {}
    for _, m in ipairs(list) do
        if m.id ~= me then
            seen[m.id] = true
            local blip = Blips[m.id]
            if not blip or not DoesBlipExist(blip) then
                blip = AddBlipForCoord(m.x, m.y, m.z)
                SetBlipSprite(blip, 1)
                SetBlipColour(blip, 2)
                SetBlipScale(blip, 0.85)
                SetBlipAsShortRange(blip, false)
                BeginTextCommandSetBlipName('STRING')
                AddTextComponentSubstringPlayerName('파티원 ' .. (m.name or ''))
                EndTextCommandSetBlipName(blip)
                Blips[m.id] = blip
            else
                SetBlipCoords(blip, m.x, m.y, m.z)
            end
        end
    end
    for id, blip in pairs(Blips) do
        if not seen[id] then
            RemoveBlip(blip)
            Blips[id] = nil
        end
    end
end)

--------------------------------------------------------------------------------
-- 서버 이벤트
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_party:client:update', function(data)
    Party = data
    if not data then
        for id in pairs(Portraits) do
            if not (Pending and Pending.from == id) then dropPortrait(id) end
        end
        clearBlips()
    end
    pushParty()
    CreateThread(refreshPortraits)
end)

local function clearInvite()
    if not Pending then return end
    local from = Pending.from
    Pending = nil
    SendNUIMessage({ action = 'inviteClear' })
    local isMember = false
    if Party then
        for _, m in ipairs(Party.members) do
            if m.id == from then isMember = true end
        end
    end
    if not isMember then dropPortrait(from) end
end

RegisterNetEvent('bnd_party:client:invite', function(fromId, fromName, timeout)
    Pending = { from = fromId, name = fromName, expires = GetGameTimer() + timeout * 1000 }
    PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true)
    SendNUIMessage({ action = 'invite', name = fromName, timeout = timeout })
    CreateThread(function()
        local url = makePortrait(fromId)
        if url and Pending and Pending.from == fromId then
            SendNUIMessage({ action = 'invitePortrait', portrait = url })
        end
    end)
    SetTimeout(timeout * 1000, function()
        if Pending and Pending.from == fromId and GetGameTimer() >= Pending.expires - 200 then
            clearInvite()
        end
    end)
end)

RegisterNetEvent('bnd_party:client:inviteClear', clearInvite)

local function answerInvite(accept)
    if not Pending then return end
    TriggerServerEvent('bnd_party:server:respond', accept)
    clearInvite()
end

--------------------------------------------------------------------------------
-- 근처 플레이어 (파티 창이 열려 있을 때만: 목록 + 머리 위 번호)
--------------------------------------------------------------------------------
local NearbyRunning = false

local function nearbyPlayers()
    local list = {}
    local me = PlayerId()
    local myPos = GetEntityCoords(PlayerPedId())
    for _, player in ipairs(GetActivePlayers()) do
        if player ~= me then
            local ped = GetPlayerPed(player)
            if ped ~= 0 and DoesEntityExist(ped) then
                local dist = #(GetEntityCoords(ped) - myPos)
                if dist <= Config.NearbyDistance then
                    list[#list + 1] = { id = GetPlayerServerId(player), dist = dist, ped = ped }
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.dist < b.dist end)
    return list
end

local NameCache = {}          -- [서버 번호] = { name, t }
local NAME_TTL = 30000        -- 30초마다 이름을 새로 받아요

local function nameOf(id)
    local c = NameCache[id]
    return c and c.name or nil
end

local function fetchNames(ids)
    local need, now = {}, GetGameTimer()
    for _, id in ipairs(ids) do
        local c = NameCache[id]
        if not c or now - c.t > NAME_TTL then
            need[#need + 1] = id
            NameCache[id] = { name = c and c.name or nil, t = now }   -- 같은 요청 중복 방지
        end
    end
    if #need == 0 then return end
    QBCore.Functions.TriggerCallback('bnd_party:server:names', function(names)
        local t = GetGameTimer()
        for _, id in ipairs(need) do
            NameCache[id] = { name = names[tostring(id)] or '알 수 없음', t = t }
        end
    end, need)
end

local function drawId(ped, id)
    local pos = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0) -- 머리
    local onScreen, sx, sy = GetScreenCoordFromWorldCoord(pos.x, pos.y, pos.z + 0.35)
    if not onScreen then return end
    SetTextScale(0.0, 0.42)
    SetTextFont(4)
    SetTextColour(120, 255, 170, 230)
    SetTextOutline()
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(nameOf(id) or '')   -- 번호 대신 이름
    EndTextCommandDisplayText(sx, sy)
end

local function nearbyLoop()
    if NearbyRunning then return end
    NearbyRunning = true
    local nextSend = 0
    while UiOpen do
        local list = nearbyPlayers()
        if Config.ShowIdsWhenOpen then
            for _, n in ipairs(list) do drawId(n.ped, n.id) end
        end
        if GetGameTimer() >= nextSend then
            nextSend = GetGameTimer() + 1000
            local ids, send = {}, {}
            for _, n in ipairs(list) do ids[#ids + 1] = n.id end
            fetchNames(ids)
            for _, n in ipairs(list) do
                send[#send + 1] = { id = n.id, name = nameOf(n.id) or '불러오는 중', dist = math.floor(n.dist + 0.5) }
            end
            SendNUIMessage({ action = 'nearby', list = send, range = math.floor(Config.NearbyDistance) })
        end
        Wait(0)
    end
    NearbyRunning = false
end
--------------------------------------------------------------------------------
-- 파티 창 열고 닫기
--------------------------------------------------------------------------------
local function setUi(open)
    UiOpen = open
    SetNuiFocus(open, open)
    SendNUIMessage({ action = open and 'open' or 'close' })
    if open then
        CreateThread(refreshPortraits)
        CreateThread(nearbyLoop)
    end
end

RegisterCommand('party', function() setUi(not UiOpen) end, false)
RegisterCommand('+bnd_party_menu', function() setUi(not UiOpen) end, false)
RegisterCommand('-bnd_party_menu', function() end, false)
RegisterKeyMapping('+bnd_party_menu', '파티 창 열기', 'keyboard', Config.MenuKey)

RegisterCommand('+bnd_party_accept', function() answerInvite(true) end, false)
RegisterCommand('-bnd_party_accept', function() end, false)
RegisterKeyMapping('+bnd_party_accept', '파티 초대 수락', 'keyboard', Config.AcceptKey)

RegisterCommand('+bnd_party_decline_x', function() answerInvite(false) end, false)
RegisterCommand('-bnd_party_decline_x', function() end, false)
RegisterKeyMapping('+bnd_party_decline_x', '파티 초대 거절', 'keyboard', Config.DeclineKey)

RegisterNUICallback('close', function(_, cb) setUi(false) cb('ok') end)
RegisterNUICallback('leave', function(_, cb) TriggerServerEvent('bnd_party:server:leave') cb('ok') end)
RegisterNUICallback('kick', function(data, cb) TriggerServerEvent('bnd_party:server:kick', tonumber(data.id)) cb('ok') end)
RegisterNUICallback('promote', function(data, cb) TriggerServerEvent('bnd_party:server:promote', tonumber(data.id)) cb('ok') end)
RegisterNUICallback('invite', function(data, cb) TriggerServerEvent('bnd_party:server:invite', tonumber(data.id)) cb('ok') end)
RegisterNUICallback('accept', function(_, cb) answerInvite(true) cb('ok') end)
RegisterNUICallback('decline', function(_, cb) answerInvite(false) cb('ok') end)

--------------------------------------------------------------------------------
-- 시작 / 정리
--------------------------------------------------------------------------------
CreateThread(function()
    TriggerEvent('chat:addSuggestion', '/party', ('파티 창 열기 (%s)'):format(Config.MenuKey))
    Wait(2000)
    TriggerServerEvent('bnd_party:server:requestSync')
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    TriggerServerEvent('bnd_party:server:requestSync')
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    Party = nil
    clearInvite()
    clearBlips()
    pushParty()
    if UiOpen then setUi(false) end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    for id in pairs(Portraits) do dropPortrait(id) end
    clearBlips()
    if UiOpen then SetNuiFocus(false, false) end
end)
