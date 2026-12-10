local QBCore = exports['qb-core']:GetCoreObject()

local Points = nil
local prompt = nil
local decor = {}
local decorDone = false
local blip = nil
local packing = nil     -- { product, stage = 'work' | 'carry', box }
local IN = nil          -- 지게차 입고: { slots, done = {}, stage, forklift, pallets = {}, carrying }

local function notify(m, t) QBCore.Functions.Notify(m, t or 'primary') end
local function showPrompt(t) if prompt ~= t then prompt = t exports['qb-core']:DrawText(t, 'left') end end
local function hidePrompt() if prompt then prompt = nil exports['qb-core']:HideText() end end
local function v3(p) return vector3(p.x, p.y, p.z) end
local function W(off) return Config.ToWorld(Points.anchor, off) end

local function loadModel(m)
    local h = GetHashKey(m)
    if not IsModelValid(h) then return nil end
    RequestModel(h)
    local t = GetGameTimer() + 4000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
    return HasModelLoaded(h) and h or nil
end

local function del(e) if e and DoesEntityExist(e) then SetEntityAsMissionEntity(e, true, true) DeleteEntity(e) end end

local function text3d(p, str, scale)
    local on, x, y = World3dToScreen2d(p.x, p.y, p.z)
    if not on then return end
    scale = scale or 0.42
    SetTextScale(scale, scale) SetTextFont(0) SetTextCentre(true) SetTextOutline() SetTextColour(255, 255, 255, 230)
    BeginTextCommandDisplayText('STRING') AddTextComponentSubstringPlayerName(str) EndTextCommandDisplayText(x, y)
end

local function ring(p, size, r, g, b, a)
    DrawMarker(1, p.x, p.y, p.z - 0.98, 0, 0, 0, 0, 0, 0, size, size, 0.35, r, g, b, a or 110, false, false, 2, false, nil, nil, false)
end

--------------------------------------------------------------------------------
-- 문
--------------------------------------------------------------------------------
-- 창고 내부 모양(스타일)이 하나도 안 켜져 있을 때만 기본 스타일을 켜요.
-- (이미 다른 스타일이 켜져 있는데 또 켜면 벽 · 선반이 겹쳐서 깜빡여요)
local STYLES = { 'basic_style_set', 'branded_style_set', 'urban_style_set' }
local function prepInterior(p)
    local interior = GetInteriorAtCoords(p.x, p.y, p.z)
    if interior == 0 then return end
    PinInteriorInMemory(interior)
    local any = false
    for _, set in ipairs(STYLES) do if IsInteriorEntitySetActive(interior, set) then any = true end end
    if not any then
        ActivateInteriorEntitySet(interior, 'branded_style_set')
        RefreshInterior(interior)
    end
end

local function teleport(p)
    local ped = PlayerPedId()
    DoScreenFadeOut(400)
    while not IsScreenFadedOut() do Wait(10) end
    RequestCollisionAtCoord(p.x, p.y, p.z)
    prepInterior(p)
    SetEntityCoords(ped, p.x, p.y, p.z, false, false, false, false)
    SetEntityHeading(ped, p.w or 0.0)
    local t = GetGameTimer() + 5000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < t do Wait(10) end
    Wait(300)
    DoScreenFadeIn(500)
end

--------------------------------------------------------------------------------
-- 창고 꾸미기 (내 화면에만 보이는 소품, 가까이 있을 때만)
--------------------------------------------------------------------------------
local function clearDecor() for _, o in ipairs(decor) do del(o) end decor = {} end

local function put(model, w, heading)
    local h = loadModel(model)
    if not h then return end
    local o = CreateObject(h, w.x, w.y, w.z, false, false, false)
    SetEntityHeading(o, heading or w.w or 0.0)
    PlaceObjectOnGroundProperly(o)
    FreezeEntityPosition(o, true)
    decor[#decor + 1] = o
end

local function placeDecor()
    clearDecor()
    local L, M = Config.Layout, Config.Models
    local a = Points.anchor
    -- 선반은 창고에 원래 있는 걸 써요 (따로 놓으면 겹쳐서 깜빡여요). 원하면 config 에서 Config.ExtraShelves = true
    if Config.ExtraShelves then
        for i, y in ipairs(L.shelfY) do
            put(M.shelf, W({ x = -L.shelfX, y = y }), a.w + 90.0)
            put(M.shelf, W({ x = L.shelfX, y = y }), a.w - 90.0)
        end
    end
    -- 포장 작업대 + 상자 더미
    for _, p in ipairs(L.packers) do
        put(M.table, W({ x = p.x, y = p.y + 0.9 }), a.w)
        put(M.boxes, W({ x = p.x + 1.2, y = p.y + 0.9 }), a.w + 20.0)
    end
    -- 출고대
    put(M.table, W({ x = L.dispatch.x - 0.9, y = L.dispatch.y - 0.8 }), a.w)
    put(M.table, W({ x = L.dispatch.x + 0.9, y = L.dispatch.y - 0.8 }), a.w)
    -- 출고장 · 지게차 길 콘
    for _, x in ipairs({ -3.0, 3.0 }) do
        for _, y in ipairs({ -6.0, 0.0, 6.0 }) do put(M.cone, W({ x = x, y = y }), a.w) end
    end
    put(M.light, W({ x = -7.0, y = -14.0 }), a.w + 45.0)
    put(M.light, W({ x = 7.0, y = 15.0 }), a.w - 135.0)
end

RegisterNetEvent('bnd_logi:client:points', function(p)
    Points = p
    if blip then RemoveBlip(blip) end
    local e = Points.entrance
    blip = AddBlipForCoord(e.x, e.y, e.z)
    SetBlipSprite(blip, Config.Blip.sprite) SetBlipColour(blip, Config.Blip.colour) SetBlipScale(blip, Config.Blip.scale) SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(Config.Blip.name) EndTextCommandSetBlipName(blip)
    clearDecor()
    decorDone = false
end)

CreateThread(function() Wait(1500) TriggerServerEvent('bnd_logi:server:points') end)

--------------------------------------------------------------------------------
-- 포장 작업
--------------------------------------------------------------------------------
local function carryAnim(ped)
    local dict = 'anim@heists@box_carry@'
    RequestAnimDict(dict)
    local t = GetGameTimer() + 2000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < t do Wait(10) end
    TaskPlayAnim(ped, dict, 'idle', 4.0, 4.0, -1, 49, 0, false, false, false)
end

local function endPacking(cancel)
    if packing and packing.box then del(packing.box) end
    if cancel and packing then TriggerServerEvent('bnd_logi:server:packCancel') end
    packing = nil
    ClearPedTasks(PlayerPedId())
end

local function runSteps(i, done)
    local s = Config.Pack.Steps[i]
    if not s then return done(true) end
    QBCore.Functions.Progressbar('bnd_pack_' .. i, s[1], s[2], false, true,
        { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true },
        { animDict = 'mini@repair', anim = 'fixing_a_ped', flags = 49 }, {}, {},
        function() runSteps(i + 1, done) end,
        function() done(false) end)
end

local function startPacking(station)
    QBCore.Functions.TriggerCallback('bnd_logi:server:packStart', function(product, why)
        if not product then return notify(why or '포장할 수 없어요.', 'error') end
        packing = { product = product, stage = 'work' }
        notify(product .. ' 포장을 시작해요.')
        runSteps(1, function(ok)
            if not ok then endPacking(true) return notify('포장을 그만뒀어요.', 'error') end
            local ped = PlayerPedId()
            local h = loadModel(Config.Pack.Box)
            local c = GetEntityCoords(ped)
            local o = h and CreateObject(h, c.x, c.y, c.z, true, true, false) or nil
            if o then AttachEntityToEntity(o, ped, GetPedBoneIndex(ped, 60309), 0.025, 0.08, 0.255, -145.0, 290.0, 0.0, true, true, false, true, 1, true) end
            carryAnim(ped)
            packing.stage, packing.box = 'carry', o
            notify('포장 끝! 상자를 출고대에 올려놓으세요.')
        end)
    end, station)
end

local function finishPacking()
    QBCore.Functions.TriggerCallback('bnd_logi:server:packDone', function(ok, msg)
        if ok then endPacking(false) notify(msg, 'success') else notify(msg or '출고할 수 없어요.', 'error') end
    end)
end

--------------------------------------------------------------------------------
-- 지게차 입고
--------------------------------------------------------------------------------
local function spawnVeh(model, p)
    local result
    QBCore.Functions.SpawnVehicle(model, function(veh)
        SetEntityHeading(veh, p.w or 0.0)
        SetVehicleNumberPlateText(veh, 'LOGI' .. math.random(100, 999))
        SetVehicleDoorsLocked(veh, 1)
        SetVehicleNeedsToBeHotwired(veh, false)
        SetVehicleEngineOn(veh, true, true, false)
        local plate = QBCore.Functions.GetPlate(veh)
        TriggerEvent('vehiclekeys:client:SetOwner', plate)
        TriggerServerEvent('qb-vehiclekeys:server:AcquireVehicleKeys', NetworkGetNetworkIdFromEntity(veh))   -- 새 qb-vehiclekeys 는 번호판이 아니라 차 번호(netId)를 받아요
        result = veh
    end, vector3(p.x, p.y, p.z), true)
    local t = GetGameTimer() + 8000
    while not result and GetGameTimer() < t do Wait(10) end
    return result
end

--------------------------------------------------------------------------------
-- 차량 출고 (지게차): 출고 자리에 가서 화면에서 "출차하기" → 바로 타요
--------------------------------------------------------------------------------
local Forklift = nil

local function needForklift()
    if IN and IN.stage == 'move' then return '지게차 입고' end
    if GetResourceState('bnd_trucking') == 'started' then
        local ok, st = pcall(function() return exports['bnd_trucking']:Stage() end)
        if ok and (st == 'load') then return '트럭 운송 · 화물 적재' end
    end
    return nil
end

local function openGarage()
    local job = needForklift()
    local out = Forklift and DoesEntityExist(Forklift)
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'garage', title = '물류센터 차량 출고', vehicles = {
        { id = 'forklift', name = '지게차', tag = '특수', where = '물류센터 지게차 자리', health = 100, fuel = 100,
          state = out and 'out' or (job and 'ok' or 'nojob'), job = job },
    } })
end

RegisterNUICallback('close', function(_, cb) SetNuiFocus(false, false) cb('ok') end)

RegisterNUICallback('take', function(d, cb)
    SetNuiFocus(false, false)
    cb('ok')
    if d.id ~= 'forklift' then return end
    if not needForklift() then return notify('지게차가 필요한 일을 먼저 시작하세요.', 'error') end
    if Forklift and DoesEntityExist(Forklift) then return notify('이미 지게차를 꺼냈어요.', 'error') end
    local p = W(Config.Layout.forklift)
    DoScreenFadeOut(250)
    while not IsScreenFadedOut() do Wait(10) end
    Forklift = spawnVeh(Config.Inbound.Forklift, p)
    if Forklift then
        TaskWarpPedIntoVehicle(PlayerPedId(), Forklift, -1)
        if IN then IN.forklift = Forklift TriggerServerEvent('bnd_logi:server:inTrack', 'forklift', NetworkGetNetworkIdFromEntity(Forklift)) end
    end
    DoScreenFadeIn(300)
end)

exports('Forklift', function() if Forklift and DoesEntityExist(Forklift) then return Forklift end return nil end)

local function endInbound()
    if not IN then return end
    if IN.carrying then del(IN.carrying) end
    for _, p in ipairs(IN.pallets or {}) do del(p) end
    for _, p in ipairs(IN.placedObj or {}) do del(p) end
    del(IN.forklift)
    IN = nil
end

local function startInbound()
    QBCore.Functions.TriggerCallback('bnd_logi:server:inStart', function(ok, slots)
        if not ok then return notify(slots or '시작할 수 없어요.', 'error') end
        IN = { slots = slots, done = {}, stage = 'move', pallets = {}, placedObj = {} }
        local ph = loadModel(Config.Inbound.Pallet)
        for i = 1, #slots do
            local w = W({ x = Config.Layout.inArea.x + (i - 1) * 2.6, y = Config.Layout.inArea.y })
            local o = CreateObject(ph, w.x, w.y, w.z, true, true, false)
            PlaceObjectOnGroundProperly(o)
            FreezeEntityPosition(o, true)
            IN.pallets[i] = o
            TriggerServerEvent('bnd_logi:server:inTrack', 'pallet' .. i, NetworkGetNetworkIdFromEntity(o))
        end
        notify(('지게차 출고 자리(노란 표시)에서 지게차를 꺼내, 팔레트 %d개를 오른쪽 초록 자리에 넣어 주세요.'):format(#slots), 'success')
    end)
end

RegisterNetEvent('bnd_logi:client:inState', function(stage, placed, total)
    if not IN then return end
    if stage == 'park' then
        IN.stage = 'park'
        notify('다 넣었어요! 지게차를 주차 자리(노란 표시)에 세워 주세요.')
    elseif stage == 'done' then
        local ped = PlayerPedId()
        if IN.forklift and GetVehiclePedIsIn(ped, false) == IN.forklift then TaskLeaveVehicle(ped, IN.forklift, 16) Wait(800) end
        IN.placedObj = {}
        if IN.forklift == Forklift then Forklift = nil end
        endInbound()
    end
end)

RegisterNetEvent('bnd_logi:client:inMenu', function(d)
    if d.action == 'start' then startInbound() else TriggerServerEvent('bnd_logi:server:inQuit') end
end)

local function inMenu()
    local menu = { { header = '🏗️ 지게차 입고', txt = '입고된 팔레트를 선반에 넣는 일', isMenuHeader = true } }
    if IN then
        menu[#menu + 1] = { header = '그만두기', params = { event = 'bnd_logi:client:inMenu', args = { action = 'quit' } } }
    else
        menu[#menu + 1] = { header = '일 시작하기', txt = ('팔레트 %d개 · 지게차 필요'):format(Config.Inbound.Count), params = { event = 'bnd_logi:client:inMenu', args = { action = 'start' } } }
    end
    if GetResourceState('bnd_skill') == 'started' then menu[#menu + 1] = { header = '📈 내 숙련도', params = { event = 'bnd_skill:client:show' } } end
    exports['qb-menu']:openMenu(menu)
end

local function inboundTick(ped, text)
    if not (IN.forklift and DoesEntityExist(IN.forklift)) and Forklift and DoesEntityExist(Forklift) then IN.forklift = Forklift end
    local fork = IN.forklift
    local slots = Config.Slots(Points.anchor, 1)
    if IN.stage == 'move' then
        for _, i in ipairs(IN.slots) do
            if not IN.done[i] then local s = slots[i] ring(v3(s), 2.6, 80, 255, 120, 130) text3d(v3(s) + vector3(0, 0, 1.4), '여기에 넣기') end
        end
        for _, p in ipairs(IN.pallets) do if DoesEntityExist(p) then local c = GetEntityCoords(p) DrawMarker(0, c.x, c.y, c.z + 2.0, 0, 0, 0, 0, 0, 0, 0.5, 0.5, 0.5, 80, 200, 255, 160, true, false, 2, false, nil, nil, false) end end
        if fork and DoesEntityExist(fork) and GetVehiclePedIsIn(ped, false) == fork then
            local f = GetOffsetFromEntityInWorldCoords(fork, 0.0, 2.2, 0.0)
            if not IN.carrying then
                local best, bd = nil, 2.6
                for i, p in ipairs(IN.pallets) do
                    if DoesEntityExist(p) then local d = #(f - GetEntityCoords(p)) if d < bd then best, bd = i, d end end
                end
                if best then
                    text = '[E] 팔레트 들기'
                    if IsControlJustReleased(0, 38) then
                        local p = table.remove(IN.pallets, best)
                        FreezeEntityPosition(p, false)
                        local bone = GetEntityBoneIndexByName(fork, 'forks')
                        if bone == -1 then AttachEntityToEntity(p, fork, 0, 0.0, 1.9, 0.35, 0.0, 0.0, 0.0, false, false, false, false, 2, true)
                        else AttachEntityToEntity(p, fork, bone, 0.0, 0.7, 0.1, 0.0, 0.0, 0.0, false, false, false, false, 2, true) end
                        IN.carrying = p
                    end
                end
            else
                for _, i in ipairs(IN.slots) do
                    if not IN.done[i] and #(f - v3(slots[i])) < 3.2 then
                        text = '[E] 선반에 넣기'
                        if IsControlJustReleased(0, 38) then
                            local p = IN.carrying
                            IN.carrying = nil
                            DetachEntity(p, true, false)
                            local s = slots[i]
                            SetEntityCoords(p, s.x, s.y, s.z, false, false, false, false)
                            SetEntityHeading(p, s.w)
                            PlaceObjectOnGroundProperly(p)
                            FreezeEntityPosition(p, true)
                            IN.placedObj[#IN.placedObj + 1] = p
                            IN.done[i] = true
                            TriggerServerEvent('bnd_logi:server:inPlace', i)
                        end
                    end
                end
                if not text then text = '초록 자리 앞에 지게차를 대세요' end
            end
        elseif not IsPedInAnyVehicle(ped, false) and not text then
            text = (fork and DoesEntityExist(fork)) and '지게차에 타세요' or '지게차 출고 자리(노란 표시)에서 지게차를 꺼내세요'
        end
    elseif IN.stage == 'park' then
        local fp = v3(W(Config.Layout.forklift))
        ring(fp, 3.0, 255, 200, 60, 130)
        if fork and GetVehiclePedIsIn(ped, false) == fork and #(GetEntityCoords(fork) - fp) < 4.0 and GetEntitySpeed(fork) < 0.8 then
            text = '[E] 지게차 주차하고 끝내기'
            if IsControlJustReleased(0, 38) then
                TriggerServerEvent('bnd_logi:server:inPark')
            end
        end
    end
    return text
end

--------------------------------------------------------------------------------
-- 근처 확인
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local sleep = 600
        local text = nil
        if Points and LocalPlayer.state.isLoggedIn then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)
            local onFoot = not IsPedInAnyVehicle(ped, false)
            -- 바깥 문
            local ent = v3(Points.entrance)
            if #(pos - ent) < 25.0 then
                sleep = 0
                DrawMarker(21, ent.x, ent.y, ent.z, 0, 0, 0, 0, 0, 0, 0.6, 0.6, 0.6, 255, 200, 60, 160, true, true, 2, false, nil, nil, false)
                if #(pos - ent) < 1.6 and onFoot then
                    text = '[E] 물류센터 들어가기'
                    if IsControlJustReleased(0, 38) then hidePrompt() teleport(Points.inside) end
                end
            end
            -- 창고 안
            local ins = v3(Points.inside)
            local anc = v3(Points.anchor)
            if #(pos - anc) < 90.0 or #(pos - ins) < 30.0 then
                sleep = 0
                if not decorDone then decorDone = true prepInterior(Points.inside) placeDecor() end
                DrawMarker(21, ins.x, ins.y, ins.z, 0, 0, 0, 0, 0, 0, 0.6, 0.6, 0.6, 255, 200, 60, 160, true, true, 2, false, nil, nil, false)
                if #(pos - ins) < 1.6 and onFoot then
                    text = '[E] 밖으로 나가기'
                    if IsControlJustReleased(0, 38) then hidePrompt() if packing then endPacking(true) end teleport(Points.entrance) end
                end
                local L = Config.Layout
                -- 포장 작업대
                for i, p in ipairs(L.packers) do
                    local w = v3(W(p))
                    if not packing then ring(w, 1.6, 80, 200, 255) end
                    text3d(w + vector3(0, 0, 1.3), '포장 작업대 ' .. i, 0.38)
                    if not packing and onFoot and #(pos - w) < 1.6 then
                        text = '[E] 포장하기'
                        if IsControlJustReleased(0, 38) then hidePrompt() startPacking(i) end
                    end
                end
                local dw = v3(W(L.dispatch))
                text3d(dw + vector3(0, 0, 1.4), '출고대', 0.42)
                if packing and packing.stage == 'carry' then
                    ring(dw, 2.4, 120, 255, 140, 160)
                    text3d(pos + vector3(0, 0, 1.1), packing.product .. ' → 출고대', 0.36)
                    if not IsEntityPlayingAnim(ped, 'anim@heists@box_carry@', 'idle', 3) then carryAnim(ped) end
                    DisableControlAction(0, 21, true) DisableControlAction(0, 22, true) DisableControlAction(0, 24, true)
                    if #(pos - dw) < 2.4 then
                        text = '[E] 출고대에 올려놓기'
                        if IsControlJustReleased(0, 38) then finishPacking() end
                    end
                end
                -- 지게차 출고 자리
                local gp = v3(W(L.forklift))
                local need = needForklift()
                if not (Forklift and DoesEntityExist(Forklift)) then
                    ring(gp, 2.4, 255, 200, 60, need and 160 or 70)
                    text3d(gp + vector3(0, 0, 1.3), '지게차 출고', 0.4)
                    if onFoot and #(pos - gp) < 2.4 then
                        text = '[E] 차량 출고'
                        if IsControlJustReleased(0, 38) then hidePrompt() openGarage() end
                    end
                end
                -- 입고 담당
                local ib = v3(W(L.inBoard))
                ring(ib, 1.6, 255, 200, 60)
                text3d(ib + vector3(0, 0, 1.3), '지게차 입고', 0.4)
                if onFoot and #(pos - ib) < 1.6 then
                    text = '[E] 지게차 입고 일'
                    if IsControlJustReleased(0, 38) then hidePrompt() inMenu() end
                end
                if IN then text = inboundTick(ped, text) end
            elseif decorDone then
                decorDone = false
                clearDecor()
            end
            if packing and #(pos - anc) > 120.0 and #(pos - ins) > 120.0 then endPacking(true) end
        end
        if text then showPrompt(text) else hidePrompt() end
        Wait(sleep)
    end
end)

exports('Teleport', function(where) if Points and Points[where] then teleport(Points[where]) end end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    hidePrompt() clearDecor() endPacking(true) endInbound()
end)

-- 선누도 퀵슬롯에서 쓰는 기능
exports('NearGarage', function()
    if not Points then return false end
    return #(GetEntityCoords(PlayerPedId()) - v3(W(Config.Layout.forklift))) < 6.0
end)
exports('OpenGarage', function() openGarage() end)

exports('Working', function()
    if IN then return '지게차 입고' end
    if packing then return '포장 작업' end
    return nil
end)
exports('Quit', function()
    if IN then TriggerServerEvent('bnd_logi:server:inQuit') end
    if packing then endPacking(true) end
end)

-- 지게차는 내려도 잠기지 않게
CreateThread(function()
    while true do
        Wait(800)
        if Forklift and DoesEntityExist(Forklift) and GetVehicleDoorLockStatus(Forklift) ~= 1 then
            SetVehicleDoorsLocked(Forklift, 1)
            SetVehicleDoorsLockedForAllPlayers(Forklift, false)
        end
    end
end)
