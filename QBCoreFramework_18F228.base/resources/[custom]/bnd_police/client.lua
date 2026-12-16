local QBCore = exports['qb-core']:GetCoreObject()

local PD = {}
local myCar = nil         -- 내 경찰차 네트워크 번호
local shown = nil         -- 지금 띄운 안내 글
local busy = false
local garageBlips = {}

local function notify(m, t) QBCore.Functions.Notify(m, t or 'primary', 5000) end
local function v3(p) return vector3(p.x, p.y, p.z) end

local function refresh() PD = QBCore.Functions.GetPlayerData() or {} end
local function isCop() return PD.job and PD.job.name == Config.Job end
local function onDuty() return PD.job and PD.job.onduty end

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', refresh)
RegisterNetEvent('QBCore:Client:OnJobUpdate', function(j) PD.job = j end)
RegisterNetEvent('QBCore:Client:SetDuty', function(d) if PD.job then PD.job.onduty = d end end)
RegisterNetEvent('QBCore:Player:SetPlayerData', function(d) PD = d end)
RegisterNetEvent('bnd_police:client:myCar', function(net) myCar = net end)
RegisterNetEvent('bnd_police:client:point', function(hid, kind, v)
    local h = Config.Stations[hid]
    if not h then return end
    h[kind] = v.w and vector4(v.x, v.y, v.z, v.w) or vector3(v.x, v.y, v.z)
end)
CreateThread(function() Wait(500) refresh() end)

local function prompt(text)
    if shown == text then return end
    exports['qb-core']:DrawText(text, 'left')
    shown = text
end
local function hidePrompt()
    if not shown then return end
    exports['qb-core']:HideText()
    shown = nil
end

local function groundAt(p)
    RequestCollisionAtCoord(p.x, p.y, p.z)
    local t = GetGameTimer() + 3000
    while GetGameTimer() < t do
        for _, h in ipairs({ p.z + 2.0, p.z + 10.0 }) do
            local ok, gz = GetGroundZFor_3dCoord(p.x, p.y, h, false)
            if ok and gz > -200.0 and math.abs(gz - p.z) < 6.0 then return gz end
        end
        Wait(50)
    end
    return p.z - 1.0
end

--------------------------------------------------------------------------------
-- 다른 경찰서로 이동
--------------------------------------------------------------------------------
local function teleport(from, to)
    QBCore.Functions.TriggerCallback('bnd_police:server:teleport', function(ok, err)
        if not ok then return notify(err or '이동할 수 없어요.', 'error') end
        local h = Config.Stations[to]
        local ped = PlayerPedId()
        busy = true
        DoScreenFadeOut(400)
        while not IsScreenFadedOut() do Wait(10) end
        FreezeEntityPosition(ped, true)
        SetEntityCoordsNoOffset(ped, h.desk.x, h.desk.y, h.desk.z, false, false, false)
        local t = GetGameTimer() + 5000
        while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < t do
            RequestCollisionAtCoord(h.desk.x, h.desk.y, h.desk.z)
            Wait(20)
        end
        local gz = groundAt(h.desk)
        SetEntityCoords(ped, h.desk.x, h.desk.y, gz, false, false, false, false)
        SetEntityHeading(ped, h.desk.w or 0.0)
        FreezeEntityPosition(ped, false)
        Wait(300)
        DoScreenFadeIn(500)
        busy = false
        notify(('%s 에 도착했어요.'):format(h.name), 'success')
    end, from, to)
end

-- 압수품 판매: 가방에 있는 압수품과 값을 보여 주고 한꺼번에 팔아요
local function seizedMenu(hid)
    QBCore.Functions.TriggerCallback('bnd_police:server:seizedList', function(ok, list, total)
        if not ok then return notify(list or '지금은 팔 수 없어요.', 'error') end
        if not list or #list == 0 then return notify('가방에 팔 수 있는 압수품이 없어요. (출근 장비는 못 팔아요)', 'error') end
        local won = function(n) return (tostring(math.floor(n)):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')) end
        local lines = {}
        for _, it in ipairs(list) do lines[#lines + 1] = ('%s ×%d · %s원'):format(it.label, it.amount, won(it.price * it.amount)) end
        exports.bnd_npc:Talk({ name = Config.Stations[hid].name .. ' · 압수품 판매',
            text = table.concat(lines, '\n') .. ('\n\n모두 팔면 %s원 (내 계좌로)'):format(won(total)),
            options = { { id = 'sell', label = '모두 팔기', icon = 'store' }, { id = 'exit', label = '닫기', icon = 'exit' } } }, function(id)
            if id == 'sell' then TriggerServerEvent('bnd_police:server:seizedSell', hid) end
        end)
    end, hid)
end

local function deskMenu(hid)
    local opts = {}
    for i, h in ipairs(Config.Stations) do
        if i ~= hid then opts[#opts + 1] = { id = 'tp' .. i, label = h.name .. '로 이동', icon = 'car' } end
    end
    if onDuty() then opts[#opts + 1] = { id = 'ammo', label = '탄약 · 장비 보급받기', icon = 'store' } end
    if onDuty() then opts[#opts + 1] = { id = 'seized', label = '압수품 판매', icon = 'store' } end
    opts[#opts + 1] = { id = 'duty', label = onDuty() and '퇴근하기' or '출근하기', icon = 'job' }
    opts[#opts + 1] = { id = 'exit', label = '닫기', icon = 'exit' }
    local text = onDuty() and '근무 중이에요. 어느 경찰서로 갈까요?' or '아직 출근 전이에요. 출근하면 호출을 받고 경찰차를 받을 수 있어요.'
    exports.bnd_npc:Talk({ name = Config.Stations[hid].name .. ' · 경찰 데스크', text = text, options = opts }, function(id)
        if not id then return end
        if id == 'duty' then return TriggerServerEvent('bnd_police:server:duty', hid) end
        if id == 'ammo' then return TriggerServerEvent('bnd_police:server:resupply', hid) end
        if id == 'seized' then return seizedMenu(hid) end
        local to = tonumber(id:match('^tp(%d+)$') or '')
        if to then teleport(hid, to) end
    end)
end

-- 보급: 손에 든 총에도 바로 탄을 채워요
RegisterNetEvent('bnd_police:client:refill', function(list)
    local ped = PlayerPedId()
    for name, ammo in pairs(list or {}) do
        local hash = GetHashKey(name)
        if HasPedGotWeapon(ped, hash, false) then SetPedAmmo(ped, hash, ammo) end
    end
    PlaySoundFrontend(-1, 'PICK_UP', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
end)

--------------------------------------------------------------------------------
-- 경찰차
--------------------------------------------------------------------------------
local function carEntity()
    if not myCar or not NetworkDoesNetworkIdExist(myCar) then return nil end
    local e = NetToVeh(myCar)
    if e ~= 0 and DoesEntityExist(e) then return e end
end

local function takeCar(hid, mi)
    local h = Config.Stations[hid]
    local s = h.spawn
    local old = carEntity()
    if not (old and #(GetEntityCoords(old) - v3(s)) < 4.0) and IsAnyVehicleNearPoint(s.x, s.y, s.z, 3.0) then
        return notify('경찰차 자리에 다른 차가 있어요. 치운 다음 다시 해 주세요.', 'error')
    end
    QBCore.Functions.TriggerCallback('bnd_police:server:take', function(ok, plate, model)
        if not ok then return notify(plate or '지금은 꺼낼 수 없어요.', 'error') end
        busy = true
        local gz = groundAt(s)
        QBCore.Functions.SpawnVehicle(model, function(veh)
            SetEntityHeading(veh, s.w or 0.0)
            SetVehicleNumberPlateText(veh, plate)
            SetVehicleOnGroundProperly(veh)
            SetVehicleDoorsLocked(veh, 1)
            SetVehicleNeedsToBeHotwired(veh, false)
            SetVehicleDirtLevel(veh, 0.0)
            if Config.CarBoost and Config.CarBoost.Upgrades then
                SetVehicleModKit(veh, 0)
                for _, m in ipairs({ 11, 12, 13 }) do   -- 엔진 · 브레이크 · 변속기
                    local n = GetNumVehicleMods(veh, m)
                    if n > 0 then SetVehicleMod(veh, m, n - 1, false) end
                end
                ToggleVehicleMod(veh, 18, true)          -- 터보
            end
            SetVehicleEngineOn(veh, false, true, false)
            if GetResourceState('bnd_fuel') == 'started' then pcall(function() exports['bnd_fuel']:SetFuel(veh, 100) end) end
            local pl = QBCore.Functions.GetPlate(veh)
            TriggerEvent('vehiclekeys:client:SetOwner', pl)
            SetEntityAsMissionEntity(veh, true, true)
            TriggerServerEvent('bnd_police:server:spawned', VehToNet(veh))
            busy = false
            notify(('경찰차(%s)를 받았어요. 근무할 때만 쓸 수 있어요.'):format(plate), 'success')
        end, vector4(s.x, s.y, gz + 0.5, s.w or 0.0), true)
        SetTimeout(8000, function() busy = false end)
    end, hid, mi)
end

local function garageMenu(hid)
    local has = carEntity() ~= nil
    local opts = {}
    for i, m in ipairs(Config.VehicleModels) do
        opts[#opts + 1] = { id = 'take' .. i, label = m.label .. (has and ' (지금 차는 반납)' or ''), icon = 'car' }
    end
    if has then opts[#opts + 1] = { id = 'return', label = '경찰차 반납하기', icon = 'back' } end
    opts[#opts + 1] = { id = 'exit', label = '닫기', icon = 'exit' }
    local text = onDuty() and '내 이름으로 된 경찰차예요. 근무할 때만 쓸 수 있어요.' or '출근한 다음 경찰차를 꺼낼 수 있어요. (경찰서 안 경찰 데스크)'
    exports.bnd_npc:Talk({ name = Config.Stations[hid].name .. ' · 경찰차 주차장', text = text, options = opts }, function(id)
        local mi = id and tonumber(id:match('^take(%d+)$') or '')
        if mi then takeCar(hid, mi)
        elseif id == 'return' then TriggerServerEvent('bnd_police:server:return') end
    end)
end


-- 바닥 표시 (색은 config.lua 의 Config.MarkerColor)
local function col() local c = Config.MarkerColor or { 230, 60, 60 } return c[1], c[2], c[3] end
function markerDesk(p)
    local r, g, b = col()
    DrawMarker(27, p.x, p.y, p.z - 0.97, 0, 0, 0, 0, 0, 0, 1.3, 1.3, 1.0, r, g, b, 150, false, false, 2, true, nil, nil, false)   -- 바닥 동그라미
    DrawMarker(20, p.x, p.y, p.z + 0.25, 0, 0, 0, 0, 180.0, 0, 0.55, 0.55, 0.4, r, g, b, 210, true, true, 2, false, nil, nil, false) -- 떠 있는 화살표
end
function markerGarage(p)
    local r, g, b = col()
    DrawMarker(27, p.x, p.y, p.z - 0.97, 0, 0, 0, 0, 0, 0, 2.4, 2.4, 1.0, r, g, b, 140, false, false, 2, true, nil, nil, false)
    DrawMarker(36, p.x, p.y, p.z + 0.35, 0, 0, 0, 0, 0, 0, 1.1, 1.1, 1.1, r, g, b, 220, true, true, 2, false, nil, nil, false)    -- 떠 있는 차 아이콘
end

--------------------------------------------------------------------------------
-- 데스크 · 주차장 표시
--------------------------------------------------------------------------------
local function blips()
    for _, b in ipairs(garageBlips) do RemoveBlip(b) end
    garageBlips = {}
    if not (Config.ShowGarageBlip and isCop()) then return end
    for _, h in ipairs(Config.Stations) do
        local b = AddBlipForCoord(h.garage.x, h.garage.y, h.garage.z)
        SetBlipSprite(b, 357)
        SetBlipColour(b, 3)
        SetBlipScale(b, 0.6)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('경찰 경찰차 주차장')
        EndTextCommandSetBlipName(b)
        garageBlips[#garageBlips + 1] = b
    end
end

CreateThread(function()
    local wasEms = nil
    while true do
        local sleep = 700
        local ems = isCop()
        if ems ~= wasEms then wasEms = ems blips() end
        local want = nil
        if ems and not busy and not exports.bnd_npc:IsTalking() then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)
            local inVeh = IsPedInAnyVehicle(ped, false)
            for i, h in ipairs(Config.Stations) do
                local dd = #(pos - v3(h.desk))
                local dg = #(pos - v3(h.garage))
                if dd < 25.0 or dg < 30.0 then
                    sleep = 0
                    if dd < 25.0 then markerDesk(h.desk) end
                    if dg < 30.0 then markerGarage(h.garage) end
                    if not inVeh and dd < 1.6 then
                        want = { '[E] 경찰 데스크 (출근 · 다른 경찰서로 이동)', function() deskMenu(i) end }
                    elseif dg < (inVeh and 8.0 or 2.0) then
                        local veh = GetVehiclePedIsIn(ped, false)
                        if inVeh and veh == carEntity() then
                            want = { '[E] 경찰차 반납하기', function()
                                TaskLeaveVehicle(ped, veh, 0)
                                SetTimeout(1500, function() TriggerServerEvent('bnd_police:server:return') end)
                            end }
                        elseif not inVeh then
                            want = { '[E] 경찰차 주차장', function() garageMenu(i) end }
                        end
                    end
                end
            end
        end
        if want then
            -- 다른 모드의 안내가 떠 있으면 양보해요
            local okc, cur = pcall(function() return exports['qb-core']:CurrentText() end)
            if not okc then cur = nil end
            if type(cur) == 'string' and cur and cur ~= '' and cur ~= shown then
                hidePrompt()
            else
                prompt(want[1])
                if IsControlJustPressed(0, 38) then hidePrompt() want[2]() end
            end
        else
            hidePrompt()
        end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- 내 경찰차가 아니면 운전석에 못 타요 (근무 안 할 때는 주인도 못 타요)
--------------------------------------------------------------------------------
local lastWarn = 0
local function warn(m)
    if GetGameTimer() - lastWarn < 3000 then return end
    lastWarn = GetGameTimer()
    notify(m, 'error')
end

local function blocked(veh)
    local owner = Entity(veh).state.policeOwner
    if not owner then return nil end
    if Config.OwnerOnlyDrive and owner ~= PD.citizenid then return '다른 경찰관에게 지급된 경찰차예요. 운전석에는 탈 수 없어요.' end
    if owner == PD.citizenid and Config.VehicleNeedDuty and not (isCop() and onDuty()) then return '근무할 때만 쓸 수 있는 경찰차예요.' end
    return nil
end

CreateThread(function()
    while true do
        local sleep = 400
        local ped = PlayerPedId()
        local trying = GetVehiclePedIsTryingToEnter(ped)
        if trying ~= 0 and GetSeatPedIsTryingToEnter(ped) == -1 then
            sleep = 0
            local why = blocked(trying)
            if why then ClearPedTasks(ped) warn(why) end
        end
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
            local why = blocked(veh)
            if why then
                SetVehicleEngineOn(veh, false, true, true)
                TaskLeaveVehicle(ped, veh, 0)
                warn(why)
                sleep = 1500
            end
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    hidePrompt()
    for _, b in ipairs(garageBlips) do RemoveBlip(b) end
end)

--------------------------------------------------------------------------------
-- 신고 추적: 아이콘이 용의자를 따라다녀요 (차 = 차 아이콘 · 걸어가면 사람 아이콘)
--------------------------------------------------------------------------------
local TrackBlips, lastTrack = {}, 0

local function blipName(b, txt)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(txt)
    EndTextCommandSetBlipName(b)
end

RegisterNetEvent('bnd_police:client:alert', function(d)
    PlaySoundFrontend(-1, 'Event_Start_Text', 'GTAO_FM_Events_Soundset', false)
    local s1, s2 = GetStreetNameAtCoord(d.x, d.y, d.z)
    local street = GetStreetNameFromHashKey(s1) .. (s2 ~= 0 and (' / ' .. GetStreetNameFromHashKey(s2)) or '')
    QBCore.Functions.Notify(('🚨 %s · %s%s'):format(d.title, street, d.msg ~= '' and ('\n' .. d.msg) or ''), 'error', 10000)
end)

RegisterNetEvent('bnd_police:client:tracks', function(list)
    lastTrack = GetGameTimer()
    local seen = {}
    for _, t in ipairs(list) do
        seen[t.id] = true
        local b = TrackBlips[t.id]
        local sprite = t.car and 225 or 280
        if not b or not DoesBlipExist(b.blip) then
            local blip = AddBlipForCoord(t.x, t.y, t.z)
            SetBlipColour(blip, 1)
            SetBlipScale(blip, 1.0)
            SetBlipFlashes(blip, true)
            SetBlipAsShortRange(blip, false)
            SetBlipSprite(blip, sprite)
            SetBlipColour(blip, 1)
            b = { blip = blip, sprite = sprite }
            TrackBlips[t.id] = b
        else
            SetBlipCoords(b.blip, t.x, t.y, t.z)
            if b.sprite ~= sprite then SetBlipSprite(b.blip, sprite) SetBlipColour(b.blip, 1) b.sprite = sprite end
        end
        blipName(b.blip, ('%s (%d:%02d)'):format(t.title, math.floor(t.left / 60), t.left % 60))
    end
    for id, b in pairs(TrackBlips) do
        if not seen[id] then RemoveBlip(b.blip) TrackBlips[id] = nil end
    end
end)

-- 갱신이 끊기면 (퇴근 · 추적 끝) 아이콘 지우기
CreateThread(function()
    while true do
        Wait(2000)
        if next(TrackBlips) and GetGameTimer() - lastTrack > 6000 then
            for id, b in pairs(TrackBlips) do RemoveBlip(b.blip) TrackBlips[id] = nil end
        end
    end
end)

-- 경찰차 힘 보너스: 출근한 경찰이 경찰차 운전석에 있을 때만 (매 프레임 걸어야 하는 네이티브)
CreateThread(function()
    local models = {}
    for _, v in ipairs(Config.VehicleModels or {}) do models[joaat(v.model)] = true end
    while true do
        local sleep = 1000
        local pct = Config.CarBoost and tonumber(Config.CarBoost.PowerPercent) or 0
        if pct > 0 and PD.job and PD.job.name == Config.Job and onDuty() then
            local ped = PlayerPedId()
            local veh = GetVehiclePedIsIn(ped, false)
            if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped and models[GetEntityModel(veh)] then
                sleep = 0
                SetVehicleCheatPowerIncrease(veh, 1.0 + pct / 100.0)
            end
        end
        Wait(sleep)
    end
end)
