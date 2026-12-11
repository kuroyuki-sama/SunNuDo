local QBCore = exports['qb-core']:GetCoreObject()
local isOpen = false

RegisterNetEvent('QBCore:Client:UpdateObject', function()
    QBCore = exports['qb-core']:GetCoreObject()
end)

--------------------------------------------------------------------------------
-- 신문 창 열고 닫기
--------------------------------------------------------------------------------
local function closePaper()
    isOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function openPaper()
    if GetResourceState('bnd_mdt') == 'started' then
        TriggerEvent('bnd_mdt:client:open', 'press')
        return
    end
    if isOpen then return end
    QBCore.Functions.TriggerCallback('bnd_press:server:open', function(data)
        if not data then return end
        if data.error then
            QBCore.Functions.Notify(data.error, 'error')
            return
        end
        isOpen = true
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', data = data })
    end)
end

RegisterCommand(Config.Command, openPaper, false)
AddEventHandler('bnd_press:client:open', openPaper)   -- 휴대폰 방송국 앱에서 열어요

CreateThread(function()
    TriggerEvent('chat:addSuggestion', '/' .. Config.Command, ('%s 열기 (기자: 기사 쓰기 · 편집국장: 데스크)'):format(Config.PaperName))
end)

RegisterNUICallback('close', function(_, cb)
    closePaper()
    cb({ ok = true })
end)

--------------------------------------------------------------------------------
-- 화면 버튼 -> 서버 (결과를 그대로 화면에 돌려줌)
--------------------------------------------------------------------------------
local relays = {
    list = 'bnd_press:server:list',
    article = 'bnd_press:server:article',
    submit = 'bnd_press:server:submit',
    mine = 'bnd_press:server:mine',
    withdraw = 'bnd_press:server:withdraw',
    gangApps = 'bnd_press:server:gangApps',
    pending = 'bnd_press:server:pending',
    decide = 'bnd_press:server:decide',
    takedown = 'bnd_press:server:takedown',
    gallery = 'bnd_press:server:gallery',
}

for nuiName, serverName in pairs(relays) do
    RegisterNUICallback(nuiName, function(data, cb)
        QBCore.Functions.TriggerCallback(serverName, function(res)
            cb(res or { ok = false, error = '서버 응답이 없어요.' })
        end, data)
    end)
end

--------------------------------------------------------------------------------
-- 발행 속보 배너 (창을 안 열어도 모두에게 보여요)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_press:client:breaking', function(info)
    -- 휴대폰이 있으면 휴대폰 알림(오른쪽 아래 팝업)으로, 없으면 화면 위 배너로
    if GetResourceState('bnd_phone') == 'started' then
        local tag = (info.kind == 'gang' and '속보') or (info.scale == 'scoop' and '특종') or '새 기사'
        local ok = pcall(function() exports.bnd_phone:AppNotify('news', ('%s · %s'):format(info.paper or '신문', tag), info.title or '') end)
        if ok then return end
    end
    PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true)
    SendNUIMessage({ action = 'breaking', info = info, seconds = Config.BannerSeconds, command = Config.Command })
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    if isOpen then SetNuiFocus(false, false) end
end)

--------------------------------------------------------------------------------
-- 방송국 출퇴근 · 취재 차량
--------------------------------------------------------------------------------
local Work = Config.Workplace or {}
local WorkStation = Work.Station or {}
local myWorkCar = nil
local workShown = nil
local workBusy = false
local workBlips = {}

local function workCfg()
    return Work
end

local function isReporterJob()
    local p = QBCore.Functions.GetPlayerData() or {}
    return p.job and p.job.name == (Work.Job or Config.Job)
end

local function reporterOnDuty()
    local p = QBCore.Functions.GetPlayerData() or {}
    return p.job and p.job.name == (Work.Job or Config.Job) and p.job.onduty == true
end

local function workPrompt(text)
    if workShown == text then return end
    exports['qb-core']:DrawText(text, 'left')
    workShown = text
end

local function hideWorkPrompt()
    if not workShown then return end
    exports['qb-core']:HideText()
    workShown = nil
end

local function workV3(p)
    return vector3(p.x, p.y, p.z)
end

local function workGroundAt(p)
    RequestCollisionAtCoord(p.x, p.y, p.z)
    local limit = GetGameTimer() + 3000
    while GetGameTimer() < limit do
        for _, h in ipairs({ p.z + 2.0, p.z + 10.0 }) do
            local ok, gz = GetGroundZFor_3dCoord(p.x, p.y, h, false)
            if ok and gz > -200.0 and math.abs(gz - p.z) < 6.0 then return gz end
        end
        Wait(50)
    end
    return p.z - 1.0
end

local function workCarEntity()
    if not myWorkCar or not NetworkDoesNetworkIdExist(myWorkCar) then return nil end
    local e = NetToVeh(myWorkCar)
    if e ~= 0 and DoesEntityExist(e) then return e end
end

local function workCarModel(spec)
    local primary = GetHashKey(spec.model)
    if IsModelInCdimage(primary) and IsModelAVehicle(primary) then
        return spec.model
    end
    if spec.fallback then
        local fallback = GetHashKey(spec.fallback)
        if IsModelInCdimage(fallback) and IsModelAVehicle(fallback) then
            return spec.fallback
        end
    end
    return nil
end

local function workDeskMenu()
    local opts = {
        { id = 'duty', label = reporterOnDuty() and '퇴근하기' or '출근하기', icon = 'job' },
        { id = 'paper', label = '방송국 업무 화면 열기', icon = 'news' },
        { id = 'exit', label = '닫기', icon = 'exit' },
    }
    local text = reporterOnDuty()
        and '근무 중이에요. 출동 호출을 받고 취재 차량을 사용할 수 있어요.'
        or '아직 출근 전이에요. 출근하면 기자 호출을 받고 취재 차량을 받을 수 있어요.'
    exports.bnd_npc:Talk({
        name = (WorkStation.name or '선누도 방송국') .. ' · 기자 데스크',
        text = text,
        options = opts,
    }, function(id)
        if id == 'duty' then
            return TriggerServerEvent('bnd_press:server:duty')
        end
        if id == 'paper' then
            return openPaper()
        end
    end)
end

local function takeWorkCar(index)
    local spec = Work.VehicleModels and Work.VehicleModels[index]
    if not spec then return QBCore.Functions.Notify('고를 수 있는 취재 차량이 없어요.', 'error') end
    if not reporterOnDuty() then return QBCore.Functions.Notify('출근한 기자만 취재 차량을 받을 수 있어요.', 'error') end

    local s = WorkStation.spawn
    local old = workCarEntity()
    if not (old and #(GetEntityCoords(old) - workV3(s)) < 4.0) and IsAnyVehicleNearPoint(s.x, s.y, s.z, 3.0) then
        return QBCore.Functions.Notify('취재 차량 자리에 다른 차가 있어요. 치운 다음 다시 해 주세요.', 'error')
    end

    local model = workCarModel(spec)
    if not model then
        return QBCore.Functions.Notify('취재 차량 모델을 찾지 못했어요. config.lua의 VehicleModels를 확인해 주세요.', 'error')
    end

    QBCore.Functions.TriggerCallback('bnd_press:server:takeWorkCar', function(ok, plate)
        if not ok then return QBCore.Functions.Notify(plate or '지금은 취재 차량을 꺼낼 수 없어요.', 'error') end
        workBusy = true
        local gz = workGroundAt(s)
        QBCore.Functions.SpawnVehicle(model, function(veh)
            SetEntityHeading(veh, s.w or 0.0)
            SetVehicleNumberPlateText(veh, plate)
            SetVehicleOnGroundProperly(veh)
            SetVehicleDoorsLocked(veh, 1)
            SetVehicleNeedsToBeHotwired(veh, false)
            SetVehicleDirtLevel(veh, 0.0)
            SetVehicleEngineOn(veh, false, true, false)
            local livery = tonumber(spec.livery)
            if livery and livery >= 0 then
                local count = GetVehicleLiveryCount(veh)
                if count and count > livery then SetVehicleLivery(veh, livery) end
            end
            if GetResourceState('bnd_fuel') == 'started' then
                pcall(function() exports['bnd_fuel']:SetFuel(veh, 100) end)
            end
            local pl = QBCore.Functions.GetPlate(veh)
            TriggerEvent('vehiclekeys:client:SetOwner', pl)
            SetEntityAsMissionEntity(veh, true, true)
            TriggerServerEvent('bnd_press:server:workCarSpawned', VehToNet(veh))
            workBusy = false
            QBCore.Functions.Notify(('취재 차량(%s)을 받았어요.'):format(plate), 'success', 5000)
        end, vector4(s.x, s.y, gz + 0.5, s.w or 0.0), true)
        SetTimeout(8000, function() workBusy = false end)
    end, index)
end

local function workGarageMenu()
    local has = workCarEntity() ~= nil
    local opts = {}
    for i, spec in ipairs(Work.VehicleModels or {}) do
        opts[#opts + 1] = {
            id = 'take' .. i,
            label = spec.label .. (has and ' (지금 차는 반납)' or ''),
            icon = 'car',
        }
    end
    if has then opts[#opts + 1] = { id = 'return', label = '취재 차량 반납하기', icon = 'back' } end
    opts[#opts + 1] = { id = 'exit', label = '닫기', icon = 'exit' }

    local text = reporterOnDuty()
        and '내 이름으로 된 취재 차량이에요. 기자로 근무할 때만 운전할 수 있어요.'
        or '출근한 다음 취재 차량을 꺼낼 수 있어요.'
    exports.bnd_npc:Talk({
        name = (WorkStation.name or '선누도 방송국') .. ' · 취재 차량 주차장',
        text = text,
        options = opts,
    }, function(id)
        local mi = id and tonumber(id:match('^take(%d+)$') or '')
        if mi then
            takeWorkCar(mi)
        elseif id == 'return' then
            TriggerServerEvent('bnd_press:server:returnWorkCar')
        end
    end)
end

local function workMarkerColor()
    local c = Work.MarkerColor or { 255, 179, 107 }
    return c[1], c[2], c[3]
end

local function workMarkerDesk(p)
    local r, g, b = workMarkerColor()
    DrawMarker(27, p.x, p.y, p.z - 0.97, 0, 0, 0, 0, 0, 0, 1.3, 1.3, 1.0, r, g, b, 150, false, false, 2, true, nil, nil, false)
    DrawMarker(20, p.x, p.y, p.z + 0.25, 0, 0, 0, 0, 180.0, 0, 0.55, 0.55, 0.4, r, g, b, 210, true, true, 2, false, nil, nil, false)
end

local function workMarkerGarage(p)
    local r, g, b = workMarkerColor()
    DrawMarker(27, p.x, p.y, p.z - 0.97, 0, 0, 0, 0, 0, 0, 2.4, 2.4, 1.0, r, g, b, 140, false, false, 2, true, nil, nil, false)
    DrawMarker(36, p.x, p.y, p.z + 0.35, 0, 0, 0, 0, 0, 0, 1.1, 1.1, 1.1, r, g, b, 220, true, true, 2, false, nil, nil, false)
end

local function refreshWorkBlip()
    for _, b in ipairs(workBlips) do RemoveBlip(b) end
    workBlips = {}
    if not (Work.ShowGarageBlip and isReporterJob()) then return end
    local g = WorkStation.garage
    if not g then return end
    local b = AddBlipForCoord(g.x, g.y, g.z)
    SetBlipSprite(b, 357)
    SetBlipColour(b, 47)
    SetBlipScale(b, 0.6)
    SetBlipAsShortRange(b, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('방송국 취재 차량 주차장')
    EndTextCommandSetBlipName(b)
    workBlips[#workBlips + 1] = b
end

RegisterNetEvent('bnd_press:client:workCar', function(net)
    myWorkCar = net
end)

RegisterNetEvent('bnd_press:client:workPoint', function(kind, v)
    if not WorkStation or not v then return end
    WorkStation[kind] = v.w and vector4(v.x, v.y, v.z, v.w) or vector3(v.x, v.y, v.z)
    refreshWorkBlip()
end)

CreateThread(function()
    Wait(700)
    refreshWorkBlip()
    local lastJob = nil
    while true do
        local sleep = 700
        local isJob = isReporterJob()
        if isJob ~= lastJob then
            lastJob = isJob
            refreshWorkBlip()
        end
        local want = nil
        if isJob and not workBusy and not exports.bnd_npc:IsTalking() then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)
            local inVeh = IsPedInAnyVehicle(ped, false)
            local desk = WorkStation.desk
            local garage = WorkStation.garage
            local dd = desk and #(pos - workV3(desk)) or 9999.0
            local dg = garage and #(pos - workV3(garage)) or 9999.0
            if dd < 25.0 or dg < 30.0 then
                sleep = 0
                if desk and dd < 25.0 then workMarkerDesk(desk) end
                if garage and dg < 30.0 then workMarkerGarage(garage) end
                if desk and not inVeh and dd < 1.6 then
                    want = { '[E] 방송국 기자 데스크 (출근 · 퇴근 · 업무)', workDeskMenu }
                elseif garage and dg < (inVeh and 8.0 or 2.0) then
                    local veh = GetVehiclePedIsIn(ped, false)
                    if inVeh and veh == workCarEntity() then
                        want = { '[E] 취재 차량 반납하기', function()
                            TaskLeaveVehicle(ped, veh, 0)
                            SetTimeout(1500, function() TriggerServerEvent('bnd_press:server:returnWorkCar') end)
                        end }
                    elseif not inVeh then
                        want = { '[E] 취재 차량 주차장', workGarageMenu }
                    end
                end
            end
        end
        if want then
            local okc, cur = pcall(function() return exports['qb-core']:CurrentText() end)
            if not okc then cur = nil end
            if type(cur) == 'string' and cur ~= '' and cur ~= workShown then
                hideWorkPrompt()
            else
                workPrompt(want[1])
                if IsControlJustPressed(0, 38) then
                    hideWorkPrompt()
                    want[2]()
                end
            end
        else
            hideWorkPrompt()
        end
        Wait(sleep)
    end
end)

-- 내 취재 차량이 아니면 운전석에 못 타요. 퇴근하면 주인도 운전할 수 없어요.
local workLastWarn = 0
local function workWarn(m)
    if GetGameTimer() - workLastWarn < 3000 then return end
    workLastWarn = GetGameTimer()
    QBCore.Functions.Notify(m, 'error', 5000)
end

local function blockedWorkCar(veh)
    local owner = Entity(veh).state.pressOwner
    if not owner then return nil end
    local p = QBCore.Functions.GetPlayerData() or {}
    local cid = p.citizenid
    if Work.OwnerOnlyDrive and owner ~= cid then
        return '다른 기자에게 지급된 취재 차량이에요. 운전석에는 탈 수 없어요.'
    end
    if owner == cid and Work.VehicleNeedDuty and not reporterOnDuty() then
        return '근무할 때만 쓸 수 있는 취재 차량이에요.'
    end
    return nil
end

CreateThread(function()
    while true do
        local sleep = 400
        local ped = PlayerPedId()
        local trying = GetVehiclePedIsTryingToEnter(ped)
        if trying ~= 0 and GetSeatPedIsTryingToEnter(ped) == -1 then
            sleep = 0
            local why = blockedWorkCar(trying)
            if why then ClearPedTasks(ped) workWarn(why) end
        end
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
            local why = blockedWorkCar(veh)
            if why then
                SetVehicleEngineOn(veh, false, true, true)
                TaskLeaveVehicle(ped, veh, 0)
                workWarn(why)
                sleep = 1500
            end
        end
        Wait(sleep)
    end
end)

AddEventHandler('QBCore:Client:SetDuty', function()
    SetTimeout(250, function()
        if not reporterOnDuty() then
            local car = workCarEntity()
            if car then myWorkCar = nil end
        end
    end)
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    hideWorkPrompt()
    for _, b in ipairs(workBlips) do RemoveBlip(b) end
end)
