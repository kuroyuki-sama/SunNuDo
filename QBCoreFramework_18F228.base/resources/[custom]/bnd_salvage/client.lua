-- 선누도 폐차 수리 (게임 쪽)
local QBCore = exports['qb-core']:GetCoreObject()

local J = nil                       -- 지금 의뢰 (서버가 보내 준 상태)
local Applied, Blip, Gaming = nil, nil, false
local OnDone = nil                  -- 폐차 수리가 아닌 나사 게임이 끝나면 부를 함수
local Dressing = false              -- 차 모습을 바꾸는 중
local Cam = nil                     -- 바퀴를 크게 보는 카메라
local function stopCam()
    if not Cam then return end
    RenderScriptCams(false, true, 400, true, true)
    DestroyCam(Cam, false)
    Cam = nil
end
local Prompt = nil

local function prompt(text)
    if Prompt == text then return end
    if text then exports['qb-core']:DrawText(text, 'left') elseif Prompt then exports['qb-core']:HideText() end
    Prompt = text
end
exports('Active', function() return J ~= nil end)   -- F5 업무 종료 (bnd_quickslot)

local function car()
    if not J or not NetworkDoesNetworkIdExist(J.net) then return nil end
    local v = NetworkGetEntityFromNetworkId(J.net)
    return v and v ~= 0 and DoesEntityExist(v) and v or nil
end
local function control(veh)
    local t = GetGameTimer() + 2500
    while DoesEntityExist(veh) and not NetworkHasControlOfEntity(veh) and GetGameTimer() < t do NetworkRequestControlOfEntity(veh) Wait(20) end
    return DoesEntityExist(veh) and NetworkHasControlOfEntity(veh)
end

--------------------------------------------------------------------------------
-- 차 모습: 싹 고친 다음, 아직 안 고친 곳만 다시 망가뜨려요
--------------------------------------------------------------------------------
-- 엔진이 있는 쪽 덮개 (앞 = 보닛 4 · 뒤 = 트렁크 5)
local function engineLid(veh)
    local e = GetEntityBoneIndexByName(veh, 'engine')
    return e ~= -1 and GetOffsetFromEntityGivenWorldCoords(veh, GetWorldPositionOfEntityBone(veh, e)).y < -0.2 and 5 or 4
end
local WHEEL_NO = { [0] = 0, [1] = 1, [4] = 2, [5] = 3 }   -- 타이어 번호 → 바퀴 번호
local function dress(veh, job)
    if not control(veh) then return false end
    local todo, metal = {}, false
    for _, t in ipairs(job.tasks) do
        if not t.done then
            todo[t.kind] = true
            if t.kind ~= 'paint' and t.kind ~= 'tire' and t.kind ~= 'rust' then metal = true end
        end
    end
    SetVehicleFixed(veh)
    SetVehicleDeformationFixed(veh)
    SetVehicleModKit(veh, 0)
    if metal then
        for _, h in ipairs(job.hits) do SetVehicleDamage(veh, h.x + 0.0, h.y + 0.0, h.z + 0.0, 260.0, 90.0, true) end
    end
    local paint
    for _, t in ipairs(job.tasks) do
        if not t.done then
            if t.kind == 'tire' then
                if t.step == 'off' then BreakOffVehicleWheel(veh, WHEEL_NO[t.idx], false, true, false, false)   -- 바퀴를 뺀 모습
                elseif t.step ~= 'mount' then SetVehicleTyreBurst(veh, t.idx, false, 600.0) end
            elseif t.kind == 'door_attach' then SetVehicleDoorBroken(veh, t.idx, true)
            elseif t.kind == 'door_swap' then SetVehicleDoorOpen(veh, t.idx, true, false)
            elseif t.kind == 'glass' then SmashVehicleWindow(veh, t.idx)
            elseif t.kind == 'engine_swap' and t.step then SetVehicleDoorOpen(veh, engineLid(veh), false, true) end   -- 엔진을 들어낸 동안 보닛을 열어 둬요
        elseif t.kind == 'paint' then paint = t.color.id end
    end
    if todo.rust then
        if not job.rusty then   -- 녹슨 모델이 없는 차: 녹 색 무광 칠 + 녹슨 휠
            SetVehicleModColor_1(veh, 3, 0, 0)
            SetVehicleModColor_2(veh, 3, 0)
            SetVehicleCustomPrimaryColour(veh, job.rust[1], job.rust[2], job.rust[3])
            SetVehicleCustomSecondaryColour(veh, math.floor(job.rust[1] * 0.75), math.floor(job.rust[2] * 0.75), math.floor(job.rust[3] * 0.75))
            SetVehicleExtraColours(veh, 0, 108)
            SetVehicleEnveffScale(veh, 1.0)   -- 칠이 바랜 효과 (되는 차만)
        end
    else
        ClearVehicleCustomPrimaryColour(veh)
        ClearVehicleCustomSecondaryColour(veh)
        SetVehicleColours(veh, paint or job.clean, paint or job.clean)
        SetVehicleExtraColours(veh, 0, 156)
        SetVehicleEnveffScale(veh, 0.0)
    end
    SetVehicleDirtLevel(veh, todo.rust and 15.0 or 0.0)
    local engine = (todo.engine_fix or todo.engine_swap) and Config.StartEngine or 1000.0
    SetVehicleEngineHealth(veh, engine + 0.0)
    SetVehicleBodyHealth(veh, metal and 350.0 or 1000.0)
    SetVehiclePetrolTankHealth(veh, 1000.0)
    if job.stage == 1 then SetVehicleMaxSpeed(veh, job.place == 'paint' and 0.0 or Config.MaxSpeed + 0.0) end   -- 다 고친 차는 제 속도로 (0 = 원래대로)
    return true
end

--------------------------------------------------------------------------------
-- 안전말목으로 띄우기 · 내리기
--------------------------------------------------------------------------------
local Base, LiftNow, Stands = nil, 0.0, {}   -- Base = 바닥에 세웠을 때 자리 { x, y, z, h }
local function dropStands()
    for _, o in ipairs(Stands) do if DoesEntityExist(o) then DeleteEntity(o) end end
    Stands = {}
end
local function place(veh, up, at)
    at = at or Base
    if not at then return end
    SetEntityCoordsNoOffset(veh, at.x, at.y, at.z + up, false, false, false)
    SetEntityHeading(veh, at.h)
end
local function lift(veh, on)
    local at, up = Base, LiftNow   -- 도중에 의뢰가 끝나도 안전하게 따로 들고 있어요
    if not at or not control(veh) then return end
    FreezeEntityPosition(veh, true)
    local to = on and Config.LiftHeight or 0.0
    if not on then dropStands() end
    while math.abs(up - to) > 0.005 and DoesEntityExist(veh) do   -- 천천히 올리고 내려요
        up = up + math.max(-0.006, math.min(0.006, to - up))
        place(veh, up, at)
        Wait(0)
    end
    if DoesEntityExist(veh) then place(veh, to, at) end
    if Base ~= at then return end
    LiftNow = to
    if on and #Stands == 0 then
        local h = BndLoadModel(Config.StandModel)
        if not h then return end
        local lo, hi = GetModelDimensions(GetEntityModel(veh))
        local nets = {}
        for _, s in ipairs({ { lo.x * 0.62, hi.y * 0.36 }, { hi.x * 0.62, hi.y * 0.36 }, { lo.x * 0.62, lo.y * 0.36 }, { hi.x * 0.62, lo.y * 0.36 } }) do
            local p = GetOffsetFromEntityInWorldCoords(veh, s[1], s[2], 0.0)
            local ok, gz = GetGroundZFor_3dCoord(p.x, p.y, at.z + 0.5, false)
            local o = CreateObject(h, p.x, p.y, ok and gz or at.z + lo.z, true, true, false)
            SetEntityHeading(o, at.h)
            FreezeEntityPosition(o, true)
            SetEntityCollision(o, false, false)
            Stands[#Stands + 1] = o
            nets[#nets + 1] = ObjToNet(o)
        end
        SetModelAsNoLongerNeeded(h)
        TriggerServerEvent('bnd_salvage:server:stands', nets)
    end
end

--------------------------------------------------------------------------------
-- 지도 표시
--------------------------------------------------------------------------------
local BlipKey
local function setBlip(key, x, y, z, name, route)
    if BlipKey == key then return end
    if Blip then RemoveBlip(Blip) Blip = nil end
    BlipKey = key
    if not key then return end
    Blip = AddBlipForCoord(x, y, z)
    SetBlipSprite(Blip, 326) SetBlipColour(Blip, 5) SetBlipScale(Blip, 0.95)
    if route then SetBlipRoute(Blip, true) SetBlipRouteColour(Blip, 5) end
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(name) EndTextCommandSetBlipName(Blip)
end
local function nearestZone(pos)
    local best, bd
    for _, z in ipairs(J.zones) do
        local d = #(pos - vector3(z.x, z.y, z.z))
        if not bd or d < bd then best, bd = z, d end
    end
    return best, bd or 99999.0
end
-- 지금 있는 구역에서 할 수 있는 일인지
local function canHere(t)
    return J.place == 'all' or J.place == ((t.kind == 'rust' or t.kind == 'paint') and 'paint' or 'repair')
end

--------------------------------------------------------------------------------
-- 진행표
--------------------------------------------------------------------------------
-- 새 문을 가져와야 하는 일인지
function BndNeedDoor(t)
    return Config.Door.Item and (t.kind == 'door_attach' or t.kind == 'door_swap') and not t.done and not t.step
end

-- 새 엔진 부품 중 아직 없는 것
local function engineMissing()
    local n = 0
    for _, p in ipairs(Config.Engine.Parts) do if BndCount(p.item) == 0 then n = n + 1 end end
    return n
end
-- 지금 의뢰에 더 필요한 물건 수 (상점 창의 '의뢰에 필요')
function BndNeeds()
    local need = {}
    if not J or J.stage ~= 2 then return need end
    local function add(item) if item then need[item] = (need[item] or 0) + 1 end end
    local tire = false
    for _, t in ipairs(J.tasks) do
        if not t.done then
            if t.kind == 'tire' then tire = true if t.step ~= 'mount' then add(Config.Tire.NewItem) end
            elseif BndNeedDoor(t) then add(Config.Door.Item)
            elseif t.kind == 'engine_swap' and t.step ~= 'in' then for _, p in ipairs(Config.Engine.Parts) do add(p.item) end end
        end
    end
    if tire and not J.raised then add(Config.StandItem) end
    for item, n in pairs(need) do need[item] = math.max(0, n - BndCount(item)) end
    return need
end

local function panel(driving)
    if not J then return SendNUIMessage({ action = 'hide' }) end
    local steps, done = {}, 0
    if J.stage == 1 and J.place == 'paint' then
        steps = { { label = '수리 구역에서 수리', done = true }, { label = '도색 구역으로 몰고 가기', now = true }, { label = '녹 제거 · 도색' } }
    elseif J.stage == 1 then
        steps = { { label = J.spot.name .. '에서 폐차 타기', done = driving, now = not driving }, { label = '수리 구역으로 몰고 가기', now = driving } }
    else
        for i, t in ipairs(J.tasks) do
            local sub = t.done and (t.score .. '점') or nil
            if t.kind == 'tire' and not t.done then sub = not J.raised and '말목 설치' or t.step == 'off' and '새 타이어' or t.step == 'mount' and '나사 조이기' or '빼기' end
            if BndNeedDoor(t) then sub = '새 문' end
            if t.kind == 'engine_swap' and not t.done then sub = t.step == 'out' and '새 부품' or t.step == 'in' and '조립' or '분해' end
            steps[i] = { label = t.label, done = t.done, sub = canHere(t) and sub or t.done and sub or '도색 구역', now = not t.done and canHere(t) }
            if t.done then done = done + 1 end
        end
    end
    SendNUIMessage({ action = 'panel', title = '폐차 수리 · ' .. J.grade, name = J.name, steps = steps,
        progress = J.stage == 1 and (J.place == 'paint' and '이동' or driving and '1/2' or '0/2') or ('%d/%d'):format(done, #J.tasks), left = math.max(0, math.floor((J.till - GetGameTimer()) / 1000)) })
end

-- 고정을 풀고 다시 몰 수 있게
local function release(v)
    if not control(v) then return end
    for i = 0, 5 do SetVehicleDoorShut(v, i, true) end
    FreezeEntityPosition(v, false)
    SetEntityInvincible(v, false)
    SetVehicleUndriveable(v, false)
    SetVehicleOnGroundProperly(v)
end

RegisterNetEvent('bnd_salvage:client:state', function(s)
    local before = J
    if not s then
        J, Applied = nil, nil
        dropStands()
        Base, LiftNow = nil, 0.0
        setBlip(nil) prompt(nil) panel()
        if Gaming and not BndWheelBusy() then Gaming, BndTireBusy = false, false SetNuiFocus(false, false) stopCam() SendNUIMessage({ action = 'stopGame' }) ClearPedTasks(PlayerPedId()) end
        -- 마지막으로 고친 모습까지 보여 주고 차는 서버가 치워요
        if before and before.stage == 2 then
            local v = NetworkDoesNetworkIdExist(before.net) and NetworkGetEntityFromNetworkId(before.net) or 0
            if v ~= 0 and DoesEntityExist(v) and NetworkHasControlOfEntity(v) then FreezeEntityPosition(v, true) end
        end
        return
    end
    s.till = GetGameTimer() + (s.left or 0) * 1000
    J = s
    if before and before.id ~= s.id then Applied = nil end
    panel(J.stage == 1 and car() ~= nil and GetPedInVehicleSeat(car(), -1) == PlayerPedId())
    if J.stage == 1 and before and before.id == s.id and before.stage == 2 then   -- 수리 끝: 말목에서 내리고 다시 몰 수 있게
        local v = car()
        local t = GetGameTimer() + 6000
        while Dressing and GetGameTimer() < t do Wait(50) end
        if v and J == s then
            Dressing = true
            dress(v, s)
            lift(v, false)
            Dressing = false
        end
        Base, LiftNow = nil, 0.0
        if v then release(v) end
        return
    end
    if J.stage == 2 then
        setBlip(nil)
        local v = car()
        if before and before.net ~= s.net then   -- 녹을 벗겨서 깨끗한 차로 바뀌었어요: 새 차가 보일 때까지 기다렸다가 고정
            local t = GetGameTimer() + 5000
            while J == s and not v and GetGameTimer() < t do Wait(50) v = car() end
            if v and control(v) then
                FreezeEntityPosition(v, true) SetEntityInvincible(v, true)
                if Base then place(v, LiftNow) end
            end
        end
        if v then
            local ped = PlayerPedId()
            if not before or before.stage == 1 then   -- 방금 도착: 내리고 차를 고정
                SetVehicleEngineOn(v, false, true, true)
                TaskLeaveVehicle(ped, v, 0)
                local t = GetGameTimer() + 4000
                while IsPedInVehicle(ped, v, false) and GetGameTimer() < t do Wait(100) end
                if J and control(v) then
                    SetVehicleOnGroundProperly(v)
                    FreezeEntityPosition(v, true)
                    SetEntityInvincible(v, true)
                    for i = 0, 5 do SetVehicleDoorShut(v, i, true) end
                    local c = GetEntityCoords(v)
                    Base, LiftNow = { x = c.x, y = c.y, z = c.z, h = GetEntityHeading(v) }, 0.0
                end
            end
            Dressing = true
            dress(v, s)   -- 마지막 수리 뒤에도 고친 모습이 보이게 받은 상태로 입혀요
            lift(v, s.raised == true)
            Dressing = false
        end
    end
end)

--------------------------------------------------------------------------------
-- 고칠 곳 자리 (차 크기에 맞춰서)
--------------------------------------------------------------------------------
local WHEEL = { [0] = 'wheel_lf', [1] = 'wheel_rf', [4] = 'wheel_lr', [5] = 'wheel_rr' }
function BndWheelBusy() return OnDone ~= nil end
local WheelAt = {}   -- 바퀴를 빼면 뼈대 자리를 못 읽을 수 있어서 처음 본 자리를 기억해요
local function wheelOffset(veh, t)
    local key = GetEntityModel(veh) .. ':' .. t.idx
    if not WheelAt[key] then
        local lo, hi = GetModelDimensions(GetEntityModel(veh))
        local b = GetEntityBoneIndexByName(veh, WHEEL[t.idx])
        local o = b ~= -1 and GetOffsetFromEntityGivenWorldCoords(veh, GetWorldPositionOfEntityBone(veh, b))
        if o and math.abs(o.x) < 0.25 then o = nil end   -- 이미 빠진 바퀴라 자리를 못 읽었어요 → 차 크기로 어림
        WheelAt[key] = o or vector3((t.idx % 2 == 0) and lo.x or hi.x, t.idx < 2 and hi.y * 0.6 or lo.y * 0.6, 0.0)
    end
    return WheelAt[key]
end
local function spotOf(veh, t)
    local lo, hi = GetModelDimensions(GetEntityModel(veh))
    local out = 0.45
    if t.kind == 'tire' then
        local o = wheelOffset(veh, t)
        return GetOffsetFromEntityInWorldCoords(veh, (o.x < 0 and lo.x - out or hi.x + out), o.y, 0.0)
    end
    local rear = false
    local e = GetEntityBoneIndexByName(veh, 'engine')
    if e ~= -1 then rear = GetOffsetFromEntityGivenWorldCoords(veh, GetWorldPositionOfEntityBone(veh, e)).y < -0.2 end
    if t.kind == 'engine_fix' or t.kind == 'engine_swap' then return GetOffsetFromEntityInWorldCoords(veh, 0.0, rear and lo.y - out or hi.y + out, 0.2) end
    if t.kind == 'paint' then return GetOffsetFromEntityInWorldCoords(veh, 0.0, rear and hi.y + out or lo.y - out, 0.2) end
    if t.kind == 'rust' then return GetOffsetFromEntityInWorldCoords(veh, rear and lo.x * 0.6 or hi.x * 0.6, rear and hi.y + out or lo.y - out, 0.2) end
    local x = t.idx == 0 and lo.x - out or hi.x + out
    return GetOffsetFromEntityInWorldCoords(veh, x, t.kind == 'glass' and -0.45 or 0.55, t.kind == 'glass' and 0.4 or 0.0)
end

local function text3D(p, text, big)
    SetDrawOrigin(p.x, p.y, p.z + 0.25, 0)
    SetTextScale(0.0, big and 0.36 or 0.29) SetTextFont(0) SetTextCentre(true) SetTextOutline()
    SetTextColour(255, 255, 255, big and 255 or 190)
    BeginTextCommandDisplayText('STRING') AddTextComponentSubstringPlayerName(text) EndTextCommandDisplayText(0.0, 0.0)
    ClearDrawOrigin()
end
BndText3D = text3D

--------------------------------------------------------------------------------
-- 미니게임 (화면은 html/games.js)
--------------------------------------------------------------------------------
-- 바퀴를 크게 비추고, 나사 5개가 화면 어디에 있는지 (0~1) 돌려줘요
local function wheelView(v, t)
    local o = wheelOffset(v, t)
    local side = o.x < 0 and -1.0 or 1.0
    local hub = GetOffsetFromEntityInWorldCoords(v, o.x + side * 0.12, o.y, o.z)
    local eye = GetOffsetFromEntityInWorldCoords(v, o.x + side * 1.35, o.y, o.z + 0.06)
    Cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', eye.x, eye.y, eye.z, 0.0, 0.0, 0.0, 38.0, false, 2)
    PointCamAtCoord(Cam, hub.x, hub.y, hub.z)
    SetCamActive(Cam, true)
    RenderScriptCams(true, true, 500, true, true)
    CreateThread(function() while Cam do SetEntityLocallyInvisible(PlayerPedId()) Wait(0) end end)   -- 내 몸이 바퀴를 안 가리게
    Wait(650)
    local pts = {}
    for i = 0, 4 do
        local a = -math.pi / 2 + i * 2 * math.pi / 5
        local p = GetOffsetFromEntityInWorldCoords(v, o.x + side * 0.12, o.y - side * math.cos(a) * 0.085, o.z - math.sin(a) * 0.085)
        local ok, x, y = GetScreenCoordFromWorldCoord(p.x, p.y, p.z)
        if not ok then return nil end   -- 못 구하면 화면 가운데에 그려요
        pts[i + 1] = { x = x, y = y }
    end
    return pts
end

RegisterNetEvent('bnd_salvage:client:game', function(t)
    if not J or Gaming then return end
    local v = car()
    if not v then return end
    Gaming, BndTireBusy = true, true
    prompt(nil)
    local limit = GetGameTimer() + 5000
    while Dressing and GetGameTimer() < limit do Wait(50) end   -- 새 바퀴가 끼워진 모습이 될 때까지
    local ped = PlayerPedId()
    TaskTurnPedToFaceEntity(ped, v, 600)
    if t.kind:find('engine') and control(v) then
        SetVehicleDoorOpen(v, engineLid(v), false, false)
    end
    Wait(600)
    if not J then Gaming, BndTireBusy = false, false return end
    local dict = 'mini@repair'
    RequestAnimDict(dict)
    local till = GetGameTimer() + 2000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < till do Wait(10) end
    if HasAnimDictLoaded(dict) then TaskPlayAnim(ped, dict, 'fixing_a_ped', 4.0, -4.0, -1, 1, 0.0, false, false, false) RemoveAnimDict(dict) end
    local pts = t.kind == 'tire' and DoesEntityExist(v) and wheelView(v, t) or nil
    if not J then stopCam() Gaming, BndTireBusy = false, false return end
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'game', kind = t.kind, label = t.label, id = t.id, color = t.color, pts = pts, mount = t.step == 'mount', phase = t.step, hold = Config.BoltSeconds })
end)

-- 다른 파일(tires_client.lua)에서 쓰는 나사 게임: 끝나면 cb(다 했는지) · 시작 못 하면 false
function BndWheelSpot(veh, idx) return spotOf(veh, { kind = 'tire', idx = idx }) end
function BndWheelGame(veh, idx, label, mount, cb)
    if Gaming then return false end
    Gaming, BndTireBusy, OnDone = true, true, cb
    local ped = PlayerPedId()
    TaskTurnPedToFaceEntity(ped, veh, 500)
    Wait(500)
    RequestAnimDict('mini@repair')
    local till = GetGameTimer() + 2000
    while not HasAnimDictLoaded('mini@repair') and GetGameTimer() < till do Wait(10) end
    if HasAnimDictLoaded('mini@repair') then TaskPlayAnim(ped, 'mini@repair', 'fixing_a_ped', 4.0, -4.0, -1, 1, 0.0, false, false, false) end
    local pts = DoesEntityExist(veh) and wheelView(veh, { kind = 'tire', idx = idx }) or nil
    if not Gaming then stopCam() return true end   -- 준비하는 사이에 쓰러졌어요 (취소는 이미 알렸어요)
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'game', kind = 'tire', label = label, id = 0, pts = pts, mount = mount == true, hold = Config.BoltSeconds })
    return true
end
function BndWheelCancel()
    if OnDone then local f = OnDone OnDone = nil f(false) end
end

RegisterNUICallback('done', function(d, cb)
    cb('ok')
    if not Gaming then return end
    Gaming, BndTireBusy = false, false
    stopCam()
    SetNuiFocus(false, false)
    ClearPedTasks(PlayerPedId())
    if OnDone then local f = OnDone OnDone = nil return f(d.full == true) end
    TriggerServerEvent('bnd_salvage:server:score', d.id, d.score)
end)

-- 쓰러지면 미니게임 닫기 (점수는 안 매기고 다시 할 수 있어요)
CreateThread(function()
    while true do
        Wait(500)
        if Gaming then
            local md = (QBCore.Functions.GetPlayerData() or {}).metadata or {}
            if IsEntityDead(PlayerPedId()) or md.isdead or md.inlaststand or md.ishandcuffed then
                Gaming, BndTireBusy = false, false
                stopCam()
                SetNuiFocus(false, false)
                SendNUIMessage({ action = 'stopGame' })
                BndWheelCancel()
            end
        end
    end
end)

-- 안전말목 놓기 (진행바)
local function setStands()
    if not BndHasStand() then return QBCore.Functions.Notify('안전말목 세트가 필요해요. 차량 부품 상점에서 사 오세요.', 'error', 7000) end
    BndTireBusy = true
    SetTimeout(Config.StandSeconds * 1000 + 3000, function() if not Gaming then BndTireBusy = false end end)
    QBCore.Functions.Progressbar('bnd_salvage_stand', '안전말목 설치하는 중...', Config.StandSeconds * 1000, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
    }, { animDict = 'amb@medic@standing@kneel@base', anim = 'base', flags = 1 }, {}, {}, function()
        BndTireBusy = false
        ClearPedTasks(PlayerPedId())
        TriggerServerEvent('bnd_salvage:server:raise')
    end, function()
        BndTireBusy = false
        ClearPedTasks(PlayerPedId())
    end)
end

-- 정비소 단계 지도 표시: 새 타이어가 필요하면 가까운 부품 상점, 들고 있으면 폐차
local function repairBlip(pos, v)
    local need, _, new = 0, BndTires()
    for _, t in ipairs(J.tasks) do if t.kind == 'tire' and t.step == 'off' and not t.done then need = need + 1 end end
    local stand = false   -- 말목이 없어서 타이어를 못 가는 중
    if not J.raised and not BndHasStand() then for _, t in ipairs(J.tasks) do if t.kind == 'tire' and not t.done then stand = true end end end
    local door = false
    if Config.Door.Item and BndDoors() == 0 then for _, t in ipairs(J.tasks) do door = door or BndNeedDoor(t) end end
    if engineMissing() > 0 then for _, t in ipairs(J.tasks) do door = door or (t.kind == 'engine_swap' and t.step == 'out' and not t.done) end end
    if stand or door or (need > 0 and new == 0) then
        local best, bd
        for i, s in ipairs(BndShops) do
            local d = #(pos - vector3(s.pos.x, s.pos.y, s.pos.z))
            if not bd or d < bd then best, bd = i, d end
        end
        local s = BndShops[best]
        if s then return setBlip('parts' .. best, s.pos.x, s.pos.y, s.pos.z, s.name, true) end   -- 상점이 하나도 없으면 폐차 쪽만 보여줘요
    end
    if Base and #(pos - vector3(Base.x, Base.y, Base.z)) > 25.0 then return setBlip('fix', Base.x, Base.y, Base.z, '폐차 수리 · ' .. J.name, true) end
    setBlip(nil)
end

--------------------------------------------------------------------------------
-- 의뢰 진행
--------------------------------------------------------------------------------
CreateThread(function()
    local wasDriving, blipAt = nil, 0
    while true do
        local sleep = 500
        if J then
            local ped = PlayerPedId()
            local pos, v = GetEntityCoords(ped), car()
            if J.stage == 2 and GetGameTimer() > blipAt then blipAt = GetGameTimer() + 1000 repairBlip(pos, v) end
            if J.stage == 1 then
                if v and Applied ~= J.id and #(pos - GetEntityCoords(v)) < 120.0 and HasCollisionLoadedAroundEntity(v) then
                    if control(v) then
                        SetVehicleOnGroundProperly(v)
                        SetVehicleDoorsLocked(v, 1)
                        local job = J
                        if job and dress(v, job) and J == job then Applied = job.id TriggerServerEvent('bnd_salvage:server:ready') end
                    end
                end
                if v and J and J.place == 'paint' and not Dressing and IsEntityPositionFrozen(v) then release(v) end   -- 혹시 고정이 안 풀렸으면
                if J then
                    local driving = v ~= nil and GetPedInVehicleSeat(v, -1) == ped
                    if driving ~= wasDriving then wasDriving = driving panel(driving) end
                    if driving then
                        local z, d = nearestZone(pos)
                        if z then setBlip(z.key, z.x, z.y, z.z, '폐차 수리 · ' .. z.name, true) end
                        local inside
                        if d < 70.0 then   -- 갈 구역을 네모로 보여줘요 (안에 들어오면 초록)
                            sleep = 0
                            local at, c = GetEntityCoords(v), BndZoneColor[J.place == 'paint' and 'paint' or 'repair']
                            for _, o in ipairs(J.zones) do
                                if #(pos - vector3(o.x, o.y, o.z)) < 70.0 then
                                    if BndInZone(o, at) then inside = o BndDrawZone(o, 61, 220, 132) else BndDrawZone(o, c[1], c[2], c[3]) end
                                end
                            end
                        end
                        if inside and GetEntitySpeed(v) < 1.5 then
                            prompt(J.place == 'paint' and '[E] 녹 제거 · 도색 시작' or '[E] 폐차 수리 시작')
                            if IsControlJustReleased(0, 38) and not IsNuiFocused() then prompt(nil) TriggerServerEvent('bnd_salvage:server:arrive') Wait(1000) end
                        else
                            prompt(nil)
                        end
                    else
                        prompt(nil)
                        if v then
                            local c = GetEntityCoords(v)
                            setBlip(('car%d_%d'):format(c.x // 5, c.y // 5), c.x, c.y, c.z, '폐차 · ' .. J.name, true)
                            if #(pos - c) < 25.0 then
                                sleep = 0
                                DrawMarker(2, c.x, c.y, c.z + 1.6, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.35, 0.35, 0.35, 255, 211, 77, 200, true, true, 2, false, nil, nil, false)
                            end
                        else
                            setBlip('spot', J.spot.x, J.spot.y, J.spot.z, '폐차 · ' .. J.spot.name, true)
                        end
                    end
                end
            elseif v and not Gaming and not BndTireBusy and not IsPedInAnyVehicle(ped, false) and #(pos - GetEntityCoords(v)) < 15.0 then
                sleep = 0
                local best, bd, others = nil, Config.TaskRange, 0
                for _, t in ipairs(J.tasks) do if not t.done and t.kind ~= 'paint' then others = others + 1 end end
                for _, t in ipairs(J.tasks) do
                    if not t.done and canHere(t) and (t.kind ~= 'paint' or others == 0) then
                        local p = spotOf(v, t)
                        local d = #(vector3(pos.x, pos.y, 0.0) - vector3(p.x, p.y, 0.0))
                        t.at = p
                        if d < bd then best, bd = t, d end
                    else t.at = nil end
                end
                local _, new = BndTires()
                for _, t in ipairs(J.tasks) do
                    t.text = t.label
                    if t.kind == 'tire' then
                        t.text = not J.raised and (BndHasStand() and '안전말목 설치' or '안전말목 필요 (부품 상점)') or t.step == 'off' and (new > 0 and '새 타이어 끼우기' or '새 타이어 필요 (부품 상점)') or t.step == 'mount' and '나사 조이기' or t.label
                    end
                    if BndNeedDoor(t) and BndDoors() == 0 then t.text = t.label .. ': 새 문 필요 (부품 상점)' end
                    if t.kind == 'engine_swap' and not t.done and t.step then
                        local m = t.step == 'out' and engineMissing() or 0
                        t.text = m > 0 and ('엔진 부품 %d가지 필요 (부품 상점)'):format(m) or '새 엔진 조립'
                    end
                    if t.at then
                        DrawMarker(28, t.at.x, t.at.y, t.at.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.09, 0.09, 0.09, t == best and 61 or 255, t == best and 220 or 211, t == best and 132 or 77, 210, false, false, 2, false, nil, nil, false)
                        text3D(t.at, t.text, t == best)
                    end
                end
                if best and not IsEntityDead(ped) then
                    prompt('[E] ' .. best.text)
                    if IsControlJustReleased(0, 38) and not IsNuiFocused() then 
                        prompt(nil)
                        if best.kind == 'tire' and not J.raised then setStands() else TriggerServerEvent('bnd_salvage:server:begin', best.id) end
                        Wait(900)
                    end
                else
                    prompt(nil)
                end
            else
                prompt(nil)
            end
        else
            wasDriving = nil
        end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- 다른 사람은 이 차를 못 몰아요 (락픽 · 배선 잇기로도)
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local ped, sleep = PlayerPedId(), 300
        local try = GetVehiclePedIsTryingToEnter(ped)
        local v = try ~= 0 and try or GetVehiclePedIsIn(ped, false)
        if v ~= 0 then
            local owner = Entity(v).state.salvageOwner
            if owner and owner ~= ((QBCore.Functions.GetPlayerData() or {}).citizenid) then
                sleep = 50
                if try ~= 0 and GetSeatPedIsTryingToEnter(ped) == -1 then
                    ClearPedTasks(ped)
                    QBCore.Functions.Notify('튜닝샵에서 수리를 맡은 폐차라 몰 수 없어요.', 'error')
                    sleep = 800
                elseif GetPedInVehicleSeat(v, -1) == ped then
                    SetVehicleEngineOn(v, false, true, true)
                    TaskLeaveVehicle(ped, v, 16)
                    QBCore.Functions.Notify('튜닝샵에서 수리를 맡은 폐차라 몰 수 없어요.', 'error')
                    sleep = 800
                end
            end
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    if Blip then RemoveBlip(Blip) end
    prompt(nil)
    stopCam()
    dropStands()
    if Gaming then SetNuiFocus(false, false) end
end)
