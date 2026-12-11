local QBCore = exports['qb-core']:GetCoreObject()
local isOpen = false
local role = nil

local function refreshQb()
    QBCore = exports['qb-core']:GetCoreObject()
end

RegisterNetEvent('QBCore:Client:UpdateObject', refreshQb)

local function myRole()
    local pd = QBCore.Functions.GetPlayerData()
    local job = pd and pd.job or {}
    for key, app in pairs(Config.Apps or {}) do
        if job.name == app.job then return key end
    end
    return nil
end

local function setFocus(on)
    SetNuiFocus(on, on)
    SetNuiFocusKeepInput(false)
end

local function closeMdt()
    if not isOpen then return end
    isOpen = false
    setFocus(false)
    SendNUIMessage({ action = 'close' })
end

local function openMdt(_, silent)
    -- MDT의 역할은 UI가 요청한 app 값이 아니라 현재 QBCore 직업으로만 결정해요.
    -- 휴대폰의 오래된 화면 상태나 잘못된 앱 요청 때문에 다른 직업 MDT가 뜨지 않게 합니다.
    local currentRole = myRole()
    if not currentRole or not Config.Apps[currentRole] then
        if not silent then QBCore.Functions.Notify('사용할 수 있는 직업용 MDT가 없어요.', 'error') end
        return
    end

    role = currentRole
    isOpen = true
    setFocus(true)
    SendNUIMessage({ action = 'open', role = role })
end

RegisterCommand(Config.Command, function(_, args)
    openMdt(args and args[1] or nil, false)
end, false)

if Config.OpenKey and Config.OpenKey ~= '' then
    RegisterKeyMapping(Config.Command, '선누도 MDT 열기', 'keyboard', Config.OpenKey)
end

RegisterNetEvent('bnd_mdt:client:open', function()
    closeMdt()
    Wait(50)
    openMdt(nil, false)
end)

RegisterNetEvent('bnd_mdt:client:serviceCall', function(data)
    local r = myRole()
    if not r then return end
    local service = tostring(data and data.service or '')
    local matches = (service == 'police' and r == 'police') or
        (service == 'press' and r == 'press') or
        (service == 'traffic' and r == 'traffic') or
        (service == 'ems' and r == 'ems') or
        (service == 'cityhall' and r == 'cityhall')
    if not matches then return end
    SendNUIMessage({ action = 'incoming', data = data })
    PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true)
end)

RegisterNetEvent('bnd_mdt:client:serviceUpdate', function(data)
    local r = myRole()
    if not r then return end
    SendNUIMessage({ action = 'serviceUpdate', data = data })
end)

RegisterNetEvent('bnd_mdt:client:policeInfo', function()
    if myRole() ~= 'police' then return end
    SendNUIMessage({ action = 'refresh', reason = 'police' })
end)

RegisterNetEvent('QBCore:Client:OnJobUpdate', function(job)
    if not isOpen then return end
    local currentRole = myRole()
    if currentRole ~= role then
        closeMdt()
        QBCore.Functions.Notify('직업이 변경되어 MDT를 닫았어요.', 'primary')
        return
    end
    SendNUIMessage({ action = 'jobUpdate' })
end)

RegisterNetEvent('QBCore:Player:SetPlayerData', function()
    if not isOpen then return end
    local currentRole = myRole()
    if currentRole ~= role then
        closeMdt()
        QBCore.Functions.Notify('직업이 변경되어 MDT를 닫았어요.', 'primary')
        return
    end
    SendNUIMessage({ action = 'jobUpdate' })
end)

RegisterNUICallback('close', function(_, cb)
    closeMdt()
    cb({ ok = true })
end)

RegisterNUICallback('openFromUi', function(data, cb)
    cb({ ok = true })
    openMdt(data and data.app or nil, false)
end)

RegisterNUICallback('getContext', function(_, cb)
    local r = myRole()
    local pd = QBCore.Functions.GetPlayerData()
    local job = pd and pd.job or {}
    cb({
        ok = true,
        role = r,
        name = (pd and pd.charinfo and ((pd.charinfo.lastname or '') .. (pd.charinfo.firstname or ''))) or GetPlayerName(PlayerId()),
        grade = job.grade and (job.grade.name or '') or '',
        onduty = job.onduty == true,
        app = r and Config.Apps[r] or nil,
    })
end)

RegisterNUICallback('phoneRpc', function(data, cb)
    if GetResourceState('bnd_phone') ~= 'started' then return cb({ ok = false, error = '휴대폰 서버가 꺼져 있어요.' }) end
    local name = tostring(data and data.name or '')
    local payload = type(data and data.data) == 'table' and data.data or {}
    QBCore.Functions.TriggerCallback('bnd_phone:server:rpc', function(res)
        cb(res or { ok = false, error = '서버 응답이 없어요.' })
    end, name, payload)
end)

RegisterNUICallback('pressRpc', function(data, cb)
    if GetResourceState('bnd_press') ~= 'started' then return cb({ ok = false, error = '방송국 모드가 꺼져 있어요.' }) end
    local map = {
        open = 'bnd_press:server:open', list = 'bnd_press:server:list', article = 'bnd_press:server:article',
        submit = 'bnd_press:server:submit', mine = 'bnd_press:server:mine', withdraw = 'bnd_press:server:withdraw',
        gangApps = 'bnd_press:server:gangApps', pending = 'bnd_press:server:pending', decide = 'bnd_press:server:decide',
        takedown = 'bnd_press:server:takedown', gallery = 'bnd_press:server:gallery',
    }
    local cbName = map[tostring(data and data.name or '')]
    if not cbName then return cb({ ok = false, error = '잘못된 방송국 요청이에요.' }) end
    QBCore.Functions.TriggerCallback(cbName, function(res)
        cb(res or { ok = false, error = '서버 응답이 없어요.' })
    end, type(data and data.data) == 'table' and data.data or {})
end)

RegisterNUICallback('waypoint', function(data, cb)
    local x, y = tonumber(data and data.x), tonumber(data and data.y)
    if x and y then
        SetNewWaypoint(x + 0.0, y + 0.0)
        cb({ ok = true })
    else
        cb({ ok = false })
    end
end)

RegisterNUICallback('focus', function(data, cb)
    setFocus(data and data.on == true)
    cb({ ok = true })
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if isOpen then setFocus(false) end
end)

AddEventHandler('playerSpawned', refreshQb)
