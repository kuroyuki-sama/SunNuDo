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

local function hasGroup()
    local pd = QBCore.Functions.GetPlayerData()
    local g = pd and pd.gang or {}
    return g.name ~= nil and g.name ~= 'none'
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

local function openMdt(roleHint, silent)
    -- 직업 MDT는 현재 QBCore 직업으로만 결정하고, property만 시민 공용 모드로 허용해요.
    -- 휴대폰의 오래된 화면 상태나 잘못된 앱 요청 때문에 다른 직업 MDT가 뜨지 않게 합니다.
    local hint = tostring(roleHint or '')
    local currentRole = hint == 'property' and 'property' or myRole()
    -- 그룹 MDT (갱단 · 사업체): 소속 그룹이 있으면 열려요. 직업 MDT 가 없는 사람은 /mdt 로도 그룹 MDT 가 열려요
    if hint == 'group' or (not currentRole and hint == '') then
        if hasGroup() then currentRole = 'group' elseif hint == 'group' then
            if not silent then QBCore.Functions.Notify('소속된 그룹(갱단 · 사업체)이 없어요.', 'error') end
            return
        end
    end
    if currentRole ~= 'property' and currentRole ~= 'group' and (not currentRole or not Config.Apps[currentRole]) then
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

RegisterNetEvent('bnd_mdt:client:open', function(app)
    closeMdt()
    Wait(50)
    openMdt(app, false)
end)

RegisterNetEvent('bnd_mdt:client:openProperty', function(propertyId)
    closeMdt()
    Wait(50)
    openMdt('property', false)
    if propertyId then SendNUIMessage({ action = 'propertySelect', id = propertyId }) end
end)

RegisterNetEvent('bnd_mdt:client:close', function()
    closeMdt()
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

RegisterNetEvent('bnd_mdt:client:trafficMsg', function(data)
    if isOpen then SendNUIMessage({ action = 'trafficMsg', data = data }) end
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
    if not isOpen or role == 'property' or role == 'group' then return end
    local currentRole = myRole()
    if currentRole ~= role then
        closeMdt()
        QBCore.Functions.Notify('직업이 변경되어 MDT를 닫았어요.', 'primary')
        return
    end
    SendNUIMessage({ action = 'jobUpdate' })
end)

RegisterNetEvent('QBCore:Player:SetPlayerData', function()
    if not isOpen or role == 'property' then return end
    if role == 'group' then
        if not hasGroup() then closeMdt() QBCore.Functions.Notify('그룹에서 나와서 MDT를 닫았어요.', 'primary') end
        return
    end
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
    local pd = QBCore.Functions.GetPlayerData()
    local job = pd and pd.job or {}
    local r = (role == 'property' or role == 'group') and role or myRole()
    if r == 'group' then
        local g = pd and pd.gang or {}
        return cb({
            ok = true, role = 'group',
            name = (pd and pd.charinfo and ((pd.charinfo.lastname or '') .. (pd.charinfo.firstname or ''))) or GetPlayerName(PlayerId()),
            grade = g.grade and g.grade.name or '', onduty = false, groupLabel = g.label or '',
            app = Config.Apps.group,
        })
    end
    cb({
        ok = true,
        role = r,
        name = (pd and pd.charinfo and ((pd.charinfo.lastname or '') .. (pd.charinfo.firstname or ''))) or GetPlayerName(PlayerId()),
        grade = r == 'property' and '부동산' or (job.grade and (job.grade.name or '') or ''),
        onduty = r == 'property' and false or job.onduty == true,
        app = r and Config.Apps[r] or nil,
    })
end)

local mdtSeq, mdtWait = 0, {}
RegisterNUICallback('phoneRpc', function(data, cb)
    if GetResourceState('bnd_phone') ~= 'started' then return cb({ ok = false, error = '휴대폰 서버가 꺼져 있어요.' }) end
    local name = tostring(data and data.name or '')
    local payload = type(data and data.data) == 'table' and data.data or {}
    mdtSeq = mdtSeq + 1
    local id = 'mdt:' .. mdtSeq
    mdtWait[id] = cb
    TriggerServerEvent('bnd_phone:server:rpcReq', id, name, payload)
    SetTimeout(15000, function()
        local f = mdtWait[id]
        if f then mdtWait[id] = nil f({ ok = false, error = '서버 응답이 없어요.' }) end
    end)
end)

-- 휴대폰 서버 답 (번호로 내 요청만 받아요)
RegisterNetEvent('bnd_phone:client:rpcRes', function(id, res)
    local f = mdtWait[id]
    if f then mdtWait[id] = nil f(res or { ok = false, error = '서버 응답이 없어요.' }) end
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

RegisterNUICallback('propertyRpc', function(data, cb)
    if GetResourceState('bnd_property') ~= 'started' then return cb({ ok = false, error = '부동산 모드가 꺼져 있어요.' }) end
    local name = tostring(data and data.name or '')
    local payload = type(data and data.data) == 'table' and data.data or {}
    QBCore.Functions.TriggerCallback('bnd_property:server:mdt', function(res)
        cb(res or { ok = false, error = '부동산 서버 응답이 없어요.' })
    end, name, payload)
end)

-- 그룹 MDT (bnd_group)
RegisterNUICallback('groupRpc', function(data, cb)
    if GetResourceState('bnd_group') ~= 'started' then return cb({ ok = false, error = '그룹 모드(bnd_group)가 꺼져 있어요.' }) end
    QBCore.Functions.TriggerCallback('bnd_group:server:rpc', function(res)
        cb(res or { ok = false, error = '서버 응답이 없어요.' })
    end, tostring(data and data.name or ''), type(data and data.data) == 'table' and data.data or {})
end)
AddEventHandler('bnd_mdt:client:groupUpdate', function(kind, data)
    if isOpen and role == 'group' then SendNUIMessage({ action = 'groupUpdate', kind = kind, data = data }) end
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
