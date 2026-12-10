local QBCore = exports['qb-core']:GetCoreObject()

local channel = 0
local members = {}
local talking = {}     -- [서버 번호] = true
local me = GetPlayerServerId(PlayerId())
local panelOpen = false

local function chName(ch) return Config.ChannelNames[ch] or ('무전 CH ' .. tostring(ch)) end

local function push()
    if not Config.ShowList or channel <= 0 then
        SendNUIMessage({ action = 'list', show = false })
        return
    end
    local list = {}
    for i, m in ipairs(members) do
        if i > (Config.MaxNames or 12) then break end
        list[#list + 1] = { id = m.id, name = m.name, grade = m.grade, me = m.id == me, talk = talking[m.id] == true }
    end
    SendNUIMessage({ action = 'list', show = true, title = chName(channel), ch = channel, list = list, count = #members })
end

local function squelch(on)
    if not Config.Squelch then return end
    PlaySoundFrontend(-1, on and 'Start_Squelch' or 'End_Squelch', 'CB_RADIO_SFX', true)
end

RegisterNetEvent('bnd_radio:client:members', function(ch, list)
    me = GetPlayerServerId(PlayerId())
    if ch ~= channel then talking = {} end
    channel = tonumber(ch) or 0
    members = list or {}
    push()
end)

-- 내가 무전으로 말할 때 (pma-voice: 왼쪽 Alt)
AddEventHandler('pma-voice:radioActive', function(on)
    talking[me] = on and true or nil
    squelch(on)
    push()
end)

-- 다른 사람이 무전으로 말할 때
RegisterNetEvent('pma-voice:setTalkingOnRadio', function(src, on)
    talking[src] = on and true or nil
    if Config.SquelchOthers then squelch(on) end
    push()
end)

--------------------------------------------------------------------------------
-- 작은 채널 창 (무전기 아이템을 쓰거나 /radio)
--------------------------------------------------------------------------------
local function openPanel()
    if not QBCore.Functions.HasItem('radio') then
        return QBCore.Functions.Notify('무전기가 없어요.', 'error')
    end
    panelOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'panel', show = true, ch = channel, title = channel > 0 and chName(channel) or '' })
end

local function closePanel()
    panelOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'panel', show = false })
end

RegisterNetEvent('bnd_radio:client:panel', function()
    if panelOpen then closePanel() else openPanel() end
end)

RegisterNUICallback('join', function(d, cb)
    cb('ok')
    local ch = tonumber(d.ch)
    if not ch or ch < 1 then return QBCore.Functions.Notify('채널 번호를 넣어 주세요.', 'error') end
    closePanel()
    TriggerEvent('qb-radio:client:join', math.floor(ch))
end)
RegisterNUICallback('leave', function(_, cb)
    cb('ok')
    closePanel()
    TriggerEvent('qb-radio:client:leave')
end)
RegisterNUICallback('close', function(_, cb) cb('ok') closePanel() end)

RegisterCommand('radio', function(_, args)
    local ch = tonumber(args[1] or '')
    if ch then
        if not QBCore.Functions.HasItem('radio') then return QBCore.Functions.Notify('무전기가 없어요.', 'error') end
        TriggerEvent('qb-radio:client:join', math.floor(ch))
    else
        openPanel()
    end
end, false)
RegisterCommand('radiooff', function() TriggerEvent('qb-radio:client:leave') end, false)
TriggerEvent('chat:addSuggestion', '/radio', '무전 채널 들어가기', { { name = '채널', help = '번호 (비우면 채널 창)' } })
TriggerEvent('chat:addSuggestion', '/radiooff', '무전 끄기')

AddEventHandler('onResourceStop', function(r)
    if r == GetCurrentResourceName() and panelOpen then SetNuiFocus(false, false) end
end)
