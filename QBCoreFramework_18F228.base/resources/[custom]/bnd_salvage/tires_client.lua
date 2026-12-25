-- 아무 차나 타이어 빼기 · 끼우기 (게임 쪽): 안전말목 아이템 사용 → 차 띄우기 → 바퀴 옆 [E]
local QBCore = exports['qb-core']:GetCoreObject()
local F = Config.FreeTire
local NO = { ['0'] = 0, ['1'] = 1, ['4'] = 2, ['5'] = 3 }
local NAME = { [0] = '운전석 앞', [1] = '조수석 앞', [4] = '운전석 뒤', [5] = '조수석 뒤' }
local Cars = {}      -- [차] = { sig, off, lift, up, stands } 내 화면에 입혀 둔 상태
local Busy = false
local Prompt

local function prompt(t)
    if Prompt == t then return end
    if t then exports['qb-core']:DrawText(t, 'left') elseif Prompt then exports['qb-core']:HideText() end
    Prompt = t
end

--------------------------------------------------------------------------------
-- 바퀴 모습: 게임에 바퀴 하나만 다시 다는 기능이 없어서, 차를 고친 뒤 원래 망가진 곳을 되돌려요
--------------------------------------------------------------------------------
local function rebuild(veh)
    local eng, body, tank, dirt = GetVehicleEngineHealth(veh), GetVehicleBodyHealth(veh), GetVehiclePetrolTankHealth(veh), GetVehicleDirtLevel(veh)
    local doors, glass, burst = {}, {}, {}
    for i = 0, 5 do if IsVehicleDoorDamaged(veh, i) then doors[#doors + 1] = i end end
    for i = 0, 7 do if not IsVehicleWindowIntact(veh, i) then glass[#glass + 1] = i end end
    for _, i in ipairs({ 0, 1, 4, 5 }) do if IsVehicleTyreBurst(veh, i, false) then burst[i] = IsVehicleTyreBurst(veh, i, true) and 'rim' or 'flat' end end
    SetVehicleFixed(veh)
    for _, i in ipairs(doors) do SetVehicleDoorBroken(veh, i, true) end
    for _, i in ipairs(glass) do SmashVehicleWindow(veh, i) end
    SetVehicleEngineHealth(veh, eng) SetVehicleBodyHealth(veh, body) SetVehiclePetrolTankHealth(veh, tank) SetVehicleDirtLevel(veh, dirt)
    return burst
end
local function wear(veh, c, off)
    local back = false   -- 다시 끼운 바퀴가 있는지
    for k in pairs(c.off) do if off[k] ~= 'off' then back = true end end
    if back then
        local burst = rebuild(veh)
        for i, how in pairs(burst) do
            if not c.off[tostring(i)] then SetVehicleTyreBurst(veh, i, how == 'rim', 1000.0) end   -- 새로 끼운 바퀴는 멀쩡해요
        end
    end
    c.off = {}
    for k, v in pairs(off) do
        if v == 'off' and NO[k] then
            BreakOffVehicleWheel(veh, NO[k], false, true, false, false)
            c.off[k] = 'off'
        end
    end
end

local function dropStands(c)
    for _, o in ipairs(c.stands or {}) do if DoesEntityExist(o) then DeleteEntity(o) end end
    c.stands = nil
end
local function makeStands(veh, c, at)   -- 말목은 각자 화면에만 있어요
    local h = BndLoadModel(Config.StandModel)
    if not h or c.stands or not DoesEntityExist(veh) then return end
    local lo, hi = GetModelDimensions(GetEntityModel(veh))
    c.stands = {}
    for _, s in ipairs({ { lo.x * 0.62, hi.y * 0.36 }, { hi.x * 0.62, hi.y * 0.36 }, { lo.x * 0.62, lo.y * 0.36 }, { hi.x * 0.62, lo.y * 0.36 } }) do
        local p = GetOffsetFromEntityInWorldCoords(veh, s[1], s[2], 0.0)
        local ok, gz = GetGroundZFor_3dCoord(p.x, p.y, at.z + 0.5, false)
        local o = CreateObject(h, p.x, p.y, ok and gz or at.z + lo.z, false, false, false)
        SetEntityHeading(o, at.h)
        FreezeEntityPosition(o, true)
        SetEntityCollision(o, false, false)
        c.stands[#c.stands + 1] = o
    end
    SetModelAsNoLongerNeeded(h)
end

-- 차를 가진 사람(네트워크 주인) 게임이 천천히 올리고 내려요
local function move(veh, c, at, to)
    CreateThread(function()
        c.moving = true
        while DoesEntityExist(veh) and NetworkHasControlOfEntity(veh) and math.abs(c.up - to) > 0.005 do
            c.up = c.up + math.max(-0.006, math.min(0.006, to - c.up))
            SetEntityCoordsNoOffset(veh, at.x, at.y, at.z + c.up, false, false, false)
            Wait(0)
        end
        c.up, c.moving = to, false
        if to == 0.0 and DoesEntityExist(veh) and NetworkHasControlOfEntity(veh) then FreezeEntityPosition(veh, false) end
    end)
end

CreateThread(function()
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        for veh, c in pairs(Cars) do if not DoesEntityExist(veh) then dropStands(c) Cars[veh] = nil end end
        for _, veh in ipairs(GetGamePool('CVehicle')) do
            local near = NetworkGetEntityIsNetworked(veh) and #(pos - GetEntityCoords(veh)) < 90.0
            local st = near and Entity(veh).state
            local off, at = st and st.tiresOff, st and st.tireLift
            local c = Cars[veh]
            if near and (off or at or c) then
                if not c then c = { off = {}, up = at and GetEntityCoords(veh).z - at.z > 0.1 and Config.LiftHeight or 0.0 } Cars[veh] = c end
                local sig = ''
                for _, k in ipairs({ '0', '1', '4', '5' }) do sig = sig .. ((off or {})[k] == 'off' and 'x' or 'o') end
                if c.sig ~= sig then
                    if c.sig or sig ~= 'oooo' then wear(veh, c, off or {}) end
                    c.sig = sig
                end
                if at then
                    c.at = at
                    if NetworkHasControlOfEntity(veh) and not c.moving then
                        FreezeEntityPosition(veh, true)
                        if math.abs(GetEntityCoords(veh).z - (at.z + Config.LiftHeight)) > 0.04 then c.up = math.max(0.0, math.min(Config.LiftHeight, GetEntityCoords(veh).z - at.z)) move(veh, c, at, Config.LiftHeight) end
                    end
                    if not c.stands then makeStands(veh, c, at) end
                elseif c.at then
                    dropStands(c)
                    if NetworkHasControlOfEntity(veh) then move(veh, c, c.at, 0.0) end
                    c.at = nil
                end
                if not off and not at and not c.moving then Cars[veh] = nil end
            end
        end
        Wait(600)
    end
end)

--------------------------------------------------------------------------------
-- 안전말목 아이템 사용: 가까운 차에 설치 · 설치된 차면 치우기
--------------------------------------------------------------------------------
local function usable(veh)
    return F.Classes[GetVehicleClass(veh)] == true and GetEntityBoneIndexByName(veh, 'wheel_lf') ~= -1 and GetEntityBoneIndexByName(veh, 'wheel_rr') ~= -1
end
local function work(label, event, veh)
    Busy, BndTireBusy = true, true
    local net = NetworkGetNetworkIdFromEntity(veh)
    TaskTurnPedToFaceEntity(PlayerPedId(), veh, 600)
    Wait(500)
    local function done(ok)
        Busy, BndTireBusy = false, false
        ClearPedTasks(PlayerPedId())
        if ok then TriggerServerEvent(event, net) end
    end
    QBCore.Functions.Progressbar('bnd_tire_stand', label, Config.StandSeconds * 1000, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
    }, { animDict = 'amb@medic@standing@kneel@base', anim = 'base', flags = 1 }, {}, {}, function() done(true) end, function() done(false) end)
end
RegisterNetEvent('bnd_salvage:client:useStand', function()
    local ped = PlayerPedId()
    if Busy or IsPedInAnyVehicle(ped, false) then return end
    local veh, d = QBCore.Functions.GetClosestVehicle(GetEntityCoords(ped))
    if not veh or veh == -1 or veh == 0 or d > 4.5 then return QBCore.Functions.Notify('가까이에 차가 없어요.', 'error') end
    if Entity(veh).state.salvageOwner then return QBCore.Functions.Notify('폐차 수리 차는 바퀴 옆에서 [E] 로 해 주세요.', 'error') end
    if not NetworkGetEntityIsNetworked(veh) or not usable(veh) then return QBCore.Functions.Notify('이 차에는 쓸 수 없어요. (바퀴 4개인 차만)', 'error') end
    if Entity(veh).state.tireLift then return work('안전말목 치우는 중...', 'bnd_salvage:server:lower', veh) end
    work('안전말목 설치하는 중...', 'bnd_salvage:server:lift', veh)
end)

--------------------------------------------------------------------------------
-- 띄운 차의 바퀴 옆 [E]
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_salvage:client:wheel', function(net, idx, mount)
    local veh = NetworkDoesNetworkIdExist(net) and NetworkGetEntityFromNetworkId(net) or 0
    if veh == 0 or not DoesEntityExist(veh) then return TriggerServerEvent('bnd_salvage:server:wheelDone', false) end
    if mount then Wait(900) end   -- 끼운 바퀴가 보일 때까지
    if not BndWheelGame(veh, idx, NAME[idx] .. (mount and ' 타이어 끼우기' or ' 타이어 빼기'), mount, function(full) TriggerServerEvent('bnd_salvage:server:wheelDone', full) end) then
        TriggerServerEvent('bnd_salvage:server:wheelDone', false)
    end
end)

CreateThread(function()
    while true do
        local sleep = 500
        local ped = PlayerPedId()
        local best, bd, bi, bs, lifted, ld
        if next(Cars) and not Busy and not BndTireBusy and not IsPedInAnyVehicle(ped, false) and not IsEntityDead(ped) then
            local pos = GetEntityCoords(ped)
            for veh, c in pairs(Cars) do
                if c.at and DoesEntityExist(veh) and #(pos - GetEntityCoords(veh)) < 8.0 then
                    sleep = 0
                    local cd = #(pos - GetEntityCoords(veh))
                    if cd < 5.0 and (not ld or cd < ld) then lifted, ld = veh, cd end
                    local off = Entity(veh).state.tiresOff or {}
                    for _, i in ipairs({ 0, 1, 4, 5 }) do
                        local p = BndWheelSpot(veh, i)
                        local d = #(vector3(pos.x, pos.y, 0.0) - vector3(p.x, p.y, 0.0))
                        DrawMarker(28, p.x, p.y, p.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.07, 0.07, 0.07, 255, off[tostring(i)] and 120 or 211, 77, 200, false, false, 2, false, nil, nil, false)
                        if d < Config.TaskRange and (not bd or d < bd) then best, bd, bi, bs = veh, d, i, off[tostring(i)] end
                    end
                end
            end
        end
        if (best or lifted) and not IsNuiFocused() then
            local wheel = best and ('[E] %s%s'):format(NAME[bi], bs == 'off' and ' 타이어 끼우기' or bs == 'loose' and ' 나사 조이기' or ' 타이어 빼기')
            prompt(wheel and lifted and wheel .. '  ·  [H] 안전말목 치우기' or wheel or '[H] 안전말목 치우기')
            if lifted and IsControlJustReleased(0, 74) then
                prompt(nil)
                work('안전말목 치우는 중...', 'bnd_salvage:server:lower', lifted)
            elseif best and IsControlJustReleased(0, 38) then
                prompt(nil)
                TriggerServerEvent('bnd_salvage:server:wheel', NetworkGetNetworkIdFromEntity(best), bi)
                Wait(1000)
            end
        else
            prompt(nil)
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    for _, c in pairs(Cars) do dropStands(c) end
    prompt(nil)
end)
