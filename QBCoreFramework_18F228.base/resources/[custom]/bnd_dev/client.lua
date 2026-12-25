local QBCore = exports['qb-core']:GetCoreObject()

-- 관리자만 써요. 서버에 한 번 물어보고 기억해요
local allowed, asked = false, false
local function checkAdmin(cb)
    if asked then return cb(allowed) end
    QBCore.Functions.TriggerCallback('bnd_dev:server:allowed', function(ok)
        allowed, asked = ok == true, true
        cb(allowed)
    end)
end
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() asked = false end)

local S = {
    menu = false,
    noclip = false, ncSpeed = 1.0,
    coords = false,       -- 화면에 좌표 계속 보이기
    inspect = false,      -- 물체 살펴보기 (레이저)
    god = false, invis = false,
    pools = false,        -- 개체 수 보기
}
local Look = nil        -- 살펴보는 중인 물체 정보

local function notify(m, t) QBCore.Functions.Notify(m, t or 'primary') end
local function f2(n) return ('%.2f'):format(n) end

-- 화면 글자: GTA 글꼴은 한글이 깨져서 bnd_label(HTML)로 그려요
local function txt(str, x, y, scale, r, g, b, right)
    exports.bnd_label:Text2D(str, x, y, scale, r, g, b, right)
end

local function copy(text, label)
    SendNUIMessage({ action = 'copy', text = text })
    notify((label or '복사했어요') .. ': ' .. text, 'success')
    print('[bnd_dev] ' .. text)
end

local function myPos()
    local ped = PlayerPedId()
    local ent = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or ped
    return GetEntityCoords(ent), GetEntityHeading(ent)
end

local function state()
    return { noclip = S.noclip, coords = S.coords, inspect = S.inspect, god = S.god, invis = S.invis, pools = S.pools, speed = S.ncSpeed }
end
local function pushState() if S.menu then SendNUIMessage({ action = 'state', state = state() }) end end

--------------------------------------------------------------------------------
-- 노클립
--------------------------------------------------------------------------------
local function setNoclip(on)
    S.noclip = on
    local ped = PlayerPedId()
    local ent = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or ped
    if not on then
        SetEntityCollision(ent, true, true)
        FreezeEntityPosition(ent, false)
        SetEntityInvincible(ped, S.god)
        if not S.invis then ResetEntityAlpha(ent) SetEntityVisible(ent, true, false) end
        -- 땅에 내려놓기
        local p = GetEntityCoords(ent)
        local ok, gz = GetGroundZFor_3dCoord(p.x, p.y, p.z + 1.0, false)
        if ok and p.z - gz < 3.0 then SetEntityCoordsNoOffset(ent, p.x, p.y, gz + (ent == ped and 1.0 or 0.5), false, false, false) end
    end
    notify(on and '노클립 켜짐 · WASD 이동 · Q/E 위아래 · SHIFT 빠르게 · CTRL 느리게 · 휠 속도' or '노클립 꺼짐', on and 'success' or 'primary')
    pushState()
end

CreateThread(function()
    while true do
        if S.noclip then
            local ped = PlayerPedId()
            local ent = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or ped
            SetEntityCollision(ent, false, false)
            FreezeEntityPosition(ent, true)
            SetEntityInvincible(ped, true)
            SetEntityAlpha(ent, 120, false)
            for _, c in ipairs({ 30, 31, 32, 33, 34, 35, 44, 38, 21, 36, 22, 14, 15, 16, 17, 24, 25, 37 }) do DisableControlAction(0, c, true) end
            local rot = GetGameplayCamRot(2)
            local rx, rz = math.rad(rot.x), math.rad(rot.z)
            local fwd = vector3(-math.sin(rz) * math.abs(math.cos(rx)), math.cos(rz) * math.abs(math.cos(rx)), math.sin(rx))
            local right = vector3(math.cos(rz), math.sin(rz), 0.0)
            local mv = vector3(0.0, 0.0, 0.0)
            if IsDisabledControlPressed(0, 32) then mv = mv + fwd end
            if IsDisabledControlPressed(0, 33) then mv = mv - fwd end
            if IsDisabledControlPressed(0, 35) then mv = mv + right end
            if IsDisabledControlPressed(0, 34) then mv = mv - right end
            if IsDisabledControlPressed(0, 38) then mv = mv + vector3(0.0, 0.0, 1.0) end   -- E 위
            if IsDisabledControlPressed(0, 44) then mv = mv - vector3(0.0, 0.0, 1.0) end   -- Q 아래
            if IsDisabledControlJustPressed(0, 15) or IsDisabledControlJustPressed(0, 17) then S.ncSpeed = math.min(20.0, S.ncSpeed * 1.5) pushState() end
            if IsDisabledControlJustPressed(0, 14) or IsDisabledControlJustPressed(0, 16) then S.ncSpeed = math.max(0.1, S.ncSpeed / 1.5) pushState() end
            local sp = S.ncSpeed * (IsDisabledControlPressed(0, 21) and 4.0 or 1.0) * (IsDisabledControlPressed(0, 36) and 0.25 or 1.0)
            local p = GetEntityCoords(ent)
            if #mv > 0.0 then
                local n = mv / #mv
                p = p + n * sp * GetFrameTime() * 25.0
                SetEntityCoordsNoOffset(ent, p.x, p.y, p.z, false, false, false)
            end
            SetEntityHeading(ent, rot.z)
            txt(('노클립 속도 x%.1f'):format(S.ncSpeed), 0.5, 0.94, 0.36, 160, 220, 255)
            Wait(0)
        else
            Wait(300)
        end
    end
end)

--------------------------------------------------------------------------------
-- 좌표 표시 · 개체 수 · 살펴보기 (화면 표시)
--------------------------------------------------------------------------------
local function camRay(dist)
    local cc = GetFinalRenderedCamCoord()
    local r = GetFinalRenderedCamRot(2)
    local rx, rz = math.rad(r.x), math.rad(r.z)
    local dir = vector3(-math.sin(rz) * math.abs(math.cos(rx)), math.cos(rz) * math.abs(math.cos(rx)), math.sin(rx))
    local to = cc + dir * dist
    local h = StartExpensiveSynchronousShapeTestLosProbe(cc.x, cc.y, cc.z, to.x, to.y, to.z, -1, PlayerPedId(), 0)
    local _, hit, endC, _, ent = GetShapeTestResult(h)
    return hit == 1, endC, ent
end

local KIND = { [1] = '사람', [2] = '차량', [3] = '물체' }

CreateThread(function()
    while true do
        local sleep = 400
        if S.coords then
            sleep = 0
            local p, h = myPos()
            local s1 = GetStreetNameAtCoord(p.x, p.y, p.z)
            txt(('X %s   Y %s   Z %s   H %s'):format(f2(p.x), f2(p.y), f2(p.z), f2(h)), 0.012, 0.30, 0.38, 255, 255, 255)
            txt(('%s · %s'):format(GetStreetNameFromHashKey(s1), GetLabelText(GetNameOfZone(p.x, p.y, p.z))), 0.012, 0.325, 0.32, 200, 200, 200)
        end
        if S.pools then
            sleep = 0
            local nP, nV, nO = #GetGamePool('CPed'), #GetGamePool('CVehicle'), #GetGamePool('CObject')
            txt(('사람 %d · 차량 %d · 물체 %d · 픽업 %d'):format(nP, nV, nO, #GetGamePool('CPickup')), 0.012, 0.36, 0.34, 255, 220, 120)
        end
        if S.inspect then
            sleep = 0
            DisableControlAction(0, 24, true) DisableControlAction(0, 25, true) DisableControlAction(0, 140, true)
            local hit, at, ent = camRay(60.0)
            local pp = GetEntityCoords(PlayerPedId())
            if hit then
                DrawLine(pp.x, pp.y, pp.z + 0.5, at.x, at.y, at.z, 255, 60, 60, 200)
                DrawMarker(28, at.x, at.y, at.z, 0, 0, 0, 0, 0, 0, 0.08, 0.08, 0.08, 255, 60, 60, 220, false, false, 2, false, nil, nil, false)
            end
            local kind = (ent and ent ~= 0) and GetEntityType(ent) or 0
            if kind > 0 then
                local c, h = GetEntityCoords(ent), GetEntityHeading(ent)
                local model = GetEntityModel(ent)
                local name = GetEntityArchetypeName(ent)
                local net = NetworkGetEntityIsNetworked(ent) and NetworkGetNetworkIdFromEntity(ent) or nil
                Look = { ent = ent, model = model, name = name, c = c, h = h, net = net, kind = kind }
                local lines = {
                    ('%s · %s'):format(KIND[kind] or '?', (name ~= '' and name) or tostring(model)),
                    ('해시 %d (0x%X)'):format(model, model & 0xFFFFFFFF),
                    ('vector4(%s, %s, %s, %s)'):format(f2(c.x), f2(c.y), f2(c.z), f2(h)),
                    ('엔티티 %d%s%s'):format(ent, net and (' · 넷 ' .. net) or ' · 로컬', IsEntityAMissionEntity(ent) and ' · 스크립트' or ''),
                    '왼쪽 클릭 복사 · DELETE 지우기',
                }
                for i, l in ipairs(lines) do txt(l, 0.52, 0.42 + (i - 1) * 0.024, 0.34, i == 1 and 255 or 220, i == 1 and 220 or 220, i == 1 and 120 or 220) end
                if IsDisabledControlJustPressed(0, 24) then
                    copy(('{ model = \'%s\', coords = vector4(%s, %s, %s, %s) }'):format((name ~= '' and name) or tostring(model), f2(c.x), f2(c.y), f2(c.z), f2(h)), '물체 정보 복사')
                end
                if IsControlJustPressed(0, 178) then   -- DELETE
                    if kind == 1 and IsPedAPlayer(ent) then notify('플레이어는 지울 수 없어요.', 'error')
                    else
                        if net then TriggerServerEvent('bnd_dev:server:delete', net) end
                        SetEntityAsMissionEntity(ent, true, true)
                        DeleteEntity(ent)
                        notify('지웠어요.', 'success')
                    end
                end
            else
                Look = nil
                txt('살펴보기: 물체를 가리키세요', 0.52, 0.42, 0.34, 200, 200, 200)
                if hit and IsDisabledControlJustPressed(0, 24) then
                    copy(('vector3(%s, %s, %s)'):format(f2(at.x), f2(at.y), f2(at.z)), '가리킨 곳 좌표 복사')
                end
            end
        end
        Wait(sleep)
    end
end)

-- 무적 · 투명
CreateThread(function()
    while true do
        if S.god or S.invis then
            local ped = PlayerPedId()
            if S.god then SetEntityInvincible(ped, true) SetPlayerInvincible(PlayerId(), true) end
            if S.invis then SetEntityVisible(ped, false, false) end
            Wait(500)
        else
            Wait(1000)
        end
    end
end)

--------------------------------------------------------------------------------
-- 메뉴 동작
--------------------------------------------------------------------------------
local function teleport(x, y, z, h)
    local ped = PlayerPedId()
    local ent = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or ped
    DoScreenFadeOut(250)
    while not IsScreenFadedOut() do Wait(10) end
    FreezeEntityPosition(ent, true)
    SetEntityCoordsNoOffset(ent, x, y, (z or 0.0) + 1.0, false, false, false)
    local t = GetGameTimer() + 4000
    while not HasCollisionLoadedAroundEntity(ent) and GetGameTimer() < t do RequestCollisionAtCoord(x, y, z or 0.0) Wait(20) end
    if not z then
        -- 높이를 모르면 위에서부터 땅을 찾아요
        for zz = 1000.0, 0.0, -25.0 do
            SetEntityCoordsNoOffset(ent, x, y, zz, false, false, false)
            Wait(10)
            local ok, gz = GetGroundZFor_3dCoord(x, y, zz, false)
            if ok then z = gz break end
        end
        z = z or 0.0
        SetEntityCoordsNoOffset(ent, x, y, z + 1.0, false, false, false)
    end
    if h then SetEntityHeading(ent, h) end
    FreezeEntityPosition(ent, S.noclip)
    DoScreenFadeIn(250)
end

local A = {}
A.noclip = function() setNoclip(not S.noclip) end
A.coords = function() S.coords = not S.coords end
A.pools = function() S.pools = not S.pools end
A.inspect = function() S.inspect = not S.inspect if not S.inspect then Look = nil end end
A.god = function()
    S.god = not S.god
    if not S.god then SetEntityInvincible(PlayerPedId(), false) SetPlayerInvincible(PlayerId(), false) end
end
A.invis = function()
    S.invis = not S.invis
    if not S.invis then SetEntityVisible(PlayerPedId(), true, false) ResetEntityAlpha(PlayerPedId()) end
end
A.copy3 = function() local p = myPos() copy(('vector3(%s, %s, %s)'):format(f2(p.x), f2(p.y), f2(p.z)), 'vector3 복사') end
A.copy4 = function() local p, h = myPos() copy(('vector4(%s, %s, %s, %s)'):format(f2(p.x), f2(p.y), f2(p.z), f2(h)), 'vector4 복사') end
A.copyh = function() local _, h = myPos() copy(f2(h), '방향 복사') end
A.tpwp = function()
    local b = GetFirstBlipInfoId(8)
    if not DoesBlipExist(b) then return notify('지도에 웨이포인트를 먼저 찍어 주세요.', 'error') end
    local c = GetBlipInfoIdCoord(b)
    CreateThread(function() teleport(c.x, c.y, nil) end)
end
A.tp = function(d)
    local nums = {}
    for n in tostring(d.value or ''):gmatch('-?%d+%.?%d*') do nums[#nums + 1] = tonumber(n) end
    if #nums < 2 then return notify('좌표를 "x, y, z" 처럼 적어 주세요.', 'error') end
    CreateThread(function() teleport(nums[1], nums[2], nums[3], nums[4]) end)
end
A.heal = function()
    local ped = PlayerPedId()
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    SetPedArmour(ped, 100)
    ClearPedBloodDamage(ped)
    TriggerServerEvent('bnd_dev:server:self', 'feed')
    notify('체력 · 방어 · 배고픔 · 목마름을 채웠어요.', 'success')
end
A.revive = function() TriggerServerEvent('bnd_dev:server:self', 'revive') end
A.car = function(d)
    local model = tostring(d.value or ''):gsub('%s', '')
    if model == '' then return notify('차 이름을 적어 주세요. (예: sultan)', 'error') end
    local hash = GetHashKey(model)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then return notify('그런 차가 없어요: ' .. model, 'error') end
    CreateThread(function()
        RequestModel(hash)
        local t = GetGameTimer() + 5000
        while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(10) end
        local ped = PlayerPedId()
        local old = GetVehiclePedIsIn(ped, false)
        if old ~= 0 then SetEntityAsMissionEntity(old, true, true) DeleteVehicle(old) end
        local p = GetEntityCoords(ped)
        local veh = CreateVehicle(hash, p.x, p.y, p.z, GetEntityHeading(ped), true, false)
        SetPedIntoVehicle(ped, veh, -1)
        SetVehicleNumberPlateText(veh, 'DEV' .. math.random(100, 999))
        SetVehicleEngineOn(veh, true, true, false)
        SetVehicleFuelLevel(veh, 100.0)
        if GetResourceState('LegacyFuel') == 'started' then pcall(function() exports['LegacyFuel']:SetFuel(veh, 100.0) end) end
        TriggerEvent('vehiclekeys:client:SetOwner', QBCore.Functions.GetPlate(veh))
        SetModelAsNoLongerNeeded(hash)
        notify(model .. ' 을(를) 꺼냈어요.', 'success')
    end)
end
A.fix = function()
    local veh = GetVehiclePedIsIn(PlayerPedId(), false)
    if veh == 0 then return notify('차에 타 주세요.', 'error') end
    SetVehicleFixed(veh) SetVehicleDeformationFixed(veh) SetVehicleDirtLevel(veh, 0.0)
    if Entity(veh).state.tiresOff then Entity(veh).state:set('tiresOff', nil, true) end   -- 빠진 바퀴 (bnd_salvage)
    SetVehicleEngineHealth(veh, 1000.0) SetVehicleBodyHealth(veh, 1000.0) SetVehiclePetrolTankHealth(veh, 1000.0)
    SetVehicleFuelLevel(veh, 100.0)
    if GetResourceState('LegacyFuel') == 'started' then pcall(function() exports['LegacyFuel']:SetFuel(veh, 100.0) end) end
    notify('차를 고쳤어요.', 'success')
end
A.flip = function()
    local veh = GetVehiclePedIsIn(PlayerPedId(), false)
    if veh == 0 then return notify('차에 타 주세요.', 'error') end
    SetVehicleOnGroundProperly(veh)
end
A.dv = function()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 then
        local hit, _, ent = camRay(15.0)
        if hit and ent ~= 0 and GetEntityType(ent) == 2 then veh = ent end
    end
    if veh == 0 then return notify('타고 있거나 바라보는 차가 없어요.', 'error') end
    if NetworkGetEntityIsNetworked(veh) then TriggerServerEvent('bnd_dev:server:delete', NetworkGetNetworkIdFromEntity(veh)) end
    SetEntityAsMissionEntity(veh, true, true)
    DeleteVehicle(veh)
    notify('차를 지웠어요.', 'success')
end
A.carinfo = function()
    local veh = GetVehiclePedIsIn(PlayerPedId(), false)
    if veh == 0 then return notify('차에 타 주세요.', 'error') end
    local name = GetDisplayNameFromVehicleModel(GetEntityModel(veh)):lower()
    copy(('%s · 번호판 %s · 엔진 %d · 차체 %d'):format(name, QBCore.Functions.GetPlate(veh), math.floor(GetVehicleEngineHealth(veh)), math.floor(GetVehicleBodyHealth(veh))), '차 정보 복사')
end
A.time = function(d)
    local h, m = tostring(d.value or ''):match('(%d+)%D*(%d*)')
    if not h then return notify('시간을 "21:30" 처럼 적어 주세요.', 'error') end
    TriggerServerEvent('bnd_dev:server:world', 'time', tonumber(h), tonumber(m) or 0)
end
A.weather = function(d) TriggerServerEvent('bnd_dev:server:world', 'weather', d.value or 'CLEAR') end
A.freeze = function() TriggerServerEvent('bnd_dev:server:world', 'freeze') end
A.metroreset = function() ExecuteCommand('metroreset') end   -- bnd_metro 자동 열차를 처음 역들에 다시 놓아요 (관리자 명령)
A.cleararea = function()
    local p = GetEntityCoords(PlayerPedId())
    ClearAreaOfVehicles(p.x, p.y, p.z, 50.0, false, false, false, false, false)
    ClearAreaOfPeds(p.x, p.y, p.z, 50.0, 1)
    ClearAreaOfObjects(p.x, p.y, p.z, 50.0, 0)
    notify('주변 50m 를 정리했어요. (내 것이 아닌 차 · 사람 · 물체)', 'success')
end

RegisterNetEvent('bnd_dev:client:worldLocal', function(kind, a, b)
    if kind == 'time' then NetworkOverrideClockTime(tonumber(a) or 12, tonumber(b) or 0, 0)
    elseif kind == 'weather' then SetWeatherTypeNowPersist(tostring(a or 'CLEAR'):upper()) end
    notify('qb-weathersync 가 없어서 나한테만 바뀌었어요.', 'primary')
end)

RegisterNUICallback('act', function(d, cb)
    cb('ok')
    local f = A[d.act]
    if f then f(d) end
    pushState()
end)

-- 설정 탭
RegisterNUICallback('cfgMods', function(_, cb)
    QBCore.Functions.TriggerCallback('bnd_dev:server:cfgMods', function(r) cb(r or {}) end)
end)
RegisterNUICallback('cfgFields', function(d, cb)
    QBCore.Functions.TriggerCallback('bnd_dev:server:cfgFields', function(r) cb(r or {}) end, d.res)
end)
RegisterNUICallback('cfgSet', function(d, cb) cb('ok') TriggerServerEvent('bnd_dev:server:cfgSet', d.res, d.path, d.value) end)
RegisterNUICallback('cfgReset', function(d, cb) cb('ok') TriggerServerEvent('bnd_dev:server:cfgReset', d.res, d.path) end)
RegisterNUICallback('cfgRestart', function(d, cb) cb('ok') TriggerServerEvent('bnd_dev:server:cfgRestart', d.res) end)

-- 플레이어 탭
RegisterNUICallback('players', function(_, cb)
    QBCore.Functions.TriggerCallback('bnd_dev:server:players', function(r) cb(r or {}) end)
end)
RegisterNUICallback('setJob', function(d, cb) cb('ok') TriggerServerEvent('bnd_dev:server:setJob', d.id, d.kind, d.name, d.grade) end)

RegisterNUICallback('close', function(_, cb)
    cb('ok')
    S.menu = false
    SetNuiFocus(false, false)
end)

local function openMenu()
    checkAdmin(function(ok)
        if not ok then return notify('관리자만 쓸 수 있어요.', 'error') end
        S.menu = not S.menu
        SetNuiFocus(S.menu, S.menu)
        SendNUIMessage({ action = S.menu and 'open' or 'close', state = state() })
    end)
end

RegisterCommand('dev', openMenu, false)
RegisterKeyMapping('dev', '관리자 개발 도구 열기 (선누도)', 'keyboard', 'F9')
RegisterCommand('noclip', function() checkAdmin(function(ok) if ok then setNoclip(not S.noclip) else notify('관리자만 쓸 수 있어요.', 'error') end end) end, false)
RegisterKeyMapping('noclip', '노클립 켜기/끄기 (선누도 관리자)', 'keyboard', 'F10')
RegisterCommand('coords', function() checkAdmin(function(ok) if ok then A.copy4() end end) end, false)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if S.menu then SetNuiFocus(false, false) end
    if S.noclip then setNoclip(false) end
    if S.invis then SetEntityVisible(PlayerPedId(), true, false) end
    if S.god then SetEntityInvincible(PlayerPedId(), false) end
end)
