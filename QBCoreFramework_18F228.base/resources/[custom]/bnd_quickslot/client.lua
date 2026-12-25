local QBCore = exports['qb-core']:GetCoreObject()

local open = false
local actions = {}      -- 지금 열린 칸에 붙은 기능
local jobVeh = nil      -- 내가 소환한 직업 차량

local function notify(m, t) QBCore.Functions.Notify(m, t or 'primary') end

local function started(res) return GetResourceState(res) == 'started' end

local function try(res, fn, ...)
    if not started(res) then return nil end
    local args = { ... }
    local ok, r = pcall(function() return exports[res][fn](exports[res], table.unpack(args)) end)
    if ok then return r end
    return nil
end

local function myJob()
    local pd = QBCore.Functions.GetPlayerData() or {}
    return pd.job or {}
end

local function jobGarageHere()
    local pos = GetEntityCoords(PlayerPedId())
    local job = myJob()
    for i, g in ipairs(Config.JobGarages) do
        if job.name == g.job and job.onduty and #(pos - g.c) < g.radius then return i, g end
    end
end

--------------------------------------------------------------------------------
-- 차량 소환
--------------------------------------------------------------------------------
local function spawnJobVehicle(gi, vi)
    QBCore.Functions.TriggerCallback('bnd_quick:server:jobVehicle', function(ok, model)
        if not ok then return notify(model or '소환할 수 없어요.', 'error') end
        local g = Config.JobGarages[gi]
        if jobVeh and DoesEntityExist(jobVeh) then
            SetEntityAsMissionEntity(jobVeh, true, true)
            DeleteVehicle(jobVeh)
        end
        QBCore.Functions.SpawnVehicle(model, function(veh)
            SetEntityHeading(veh, g.spawn.w)
            SetVehicleNumberPlateText(veh, (g.job == 'police' and 'POL' or 'EMS') .. math.random(1000, 9999))
            SetVehicleDoorsLocked(veh, 1)
            SetVehicleDirtLevel(veh, 0.0)
            if started('bnd_fuel') then pcall(function() exports['bnd_fuel']:SetFuel(veh, 100) end) end
            local plate = QBCore.Functions.GetPlate(veh)
            TriggerEvent('vehiclekeys:client:SetOwner', plate)
            TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
            SetVehicleEngineOn(veh, true, true, false)
            jobVeh = veh
            notify(g.label .. ' 차량을 꺼냈어요.', 'success')
        end, vector3(g.spawn.x, g.spawn.y, g.spawn.z), true)
    end, gi, vi)
end

RegisterNetEvent('bnd_quick:client:jobVeh', function(d) spawnJobVehicle(d.g, d.v) end)

local function jobVehicleMenu(gi, g)
    local menu = { { header = '🚓 ' .. g.label .. ' 차고', isMenuHeader = true } }
    for vi, v in ipairs(g.vehicles) do
        menu[#menu + 1] = { header = v.label, txt = v.model, params = { event = 'bnd_quick:client:jobVeh', args = { g = gi, v = vi } } }
    end
    exports['qb-menu']:openMenu(menu)
end

local function storeJobVehicle()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 then return end
    TaskLeaveVehicle(ped, veh, 0)
    Wait(1200)
    SetEntityAsMissionEntity(veh, true, true)
    DeleteVehicle(veh)
    if veh == jobVeh then jobVeh = nil end
    notify('차량을 차고에 넣었어요.', 'success')
end

-- 지금 이 자리에서 할 수 있는 차량 기능 (없으면 nil)
local function vehicleAction()
    local ped = PlayerPedId()
    local inVeh = GetVehiclePedIsIn(ped, false) ~= 0
    -- 직업 차고 (경찰서 · 병원)
    local gi, g = jobGarageHere()
    if g then
        if inVeh then return { label = '차량 넣기', sub = g.label, icon = 'park', run = storeJobVehicle } end
        return { label = '차량 소환', sub = g.label, icon = 'car', run = function() jobVehicleMenu(gi, g) end }
    end
    -- 업무 지역 (트럭 운송)
    if not inVeh and try('bnd_trucking', 'NearGarage') then
        return { label = '차량 소환', sub = '운송업 주차장', icon = 'truck', run = function() try('bnd_trucking', 'OpenGarage') end }
    end
    -- 공영 주차장 (qb-garages)
    local cg = try('qb-garages', 'CurrentGarage')
    if cg then
        if cg.type == 'depot' then
            if not inVeh then return { label = '차량 찾기', sub = cg.label, icon = 'car', run = function() TriggerEvent('qb-garages:client:openCurrent') end } end
        elseif inVeh then
            return { label = '차량 넣기', sub = cg.label, icon = 'park', run = function() TriggerEvent('qb-garages:client:openCurrent') end }
        else
            return { label = '차량 소환', sub = cg.label, icon = 'car', run = function() TriggerEvent('qb-garages:client:openCurrent') end }
        end
    end
    return nil
end

--------------------------------------------------------------------------------
-- 음식 · 물
--------------------------------------------------------------------------------
local function foodSlots()
    local pd = QBCore.Functions.GetPlayerData() or {}
    local items = pd.items or {}
    local byName = {}
    for _, it in pairs(items) do
        if it and it.name and (it.amount or 0) > 0 then
            local b = byName[it.name]
            if b then b.amount = b.amount + it.amount else byName[it.name] = { item = it, amount = it.amount } end
        end
    end
    local out = {}
    for _, name in ipairs(Config.Food) do
        local b = byName[name]
        if b then
            local shared = QBCore.Shared.Items[name] or {}
            out[#out + 1] = {
                label = shared.label or name, sub = 'x' .. b.amount, icon = Config.Drinks[name] and 'drink' or 'food', image = shared.image and ('nui://qb-inventory/html/images/' .. shared.image) or nil,
                run = function() TriggerServerEvent('qb-inventory:server:useItem', b.item) end,
            }
        end
    end
    return out
end

--------------------------------------------------------------------------------
-- 열기 · 닫기
--------------------------------------------------------------------------------
local function close()
    if not open then return end
    open = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

--------------------------------------------------------------------------------
-- 퀵슬롯 메뉴 (F1 에 있던 기존 퀵슬롯 기능도 여기로 옮겼어요)
--   칸에 sub 가 있으면 누를 때 안쪽 메뉴로 들어가요
--------------------------------------------------------------------------------
local stack = {}         -- 들어간 메뉴들
local curItems = {}

local function nearestPlayer(maxDist)
    local me = PlayerPedId()
    local mp = GetEntityCoords(me)
    local best, bd = nil, maxDist or 2.5
    for _, pl in ipairs(GetActivePlayers()) do
        local ped = GetPlayerPed(pl)
        if ped ~= me then
            local d = #(GetEntityCoords(ped) - mp)
            if d < bd then best, bd = pl, d end
        end
    end
    return best
end

local function myVehicle()
    local ped = PlayerPedId()
    local v = GetVehiclePedIsIn(ped, false)
    if v ~= 0 then return v, true end
    local veh = QBCore.Functions.GetClosestVehicle()
    if veh and veh ~= 0 and #(GetEntityCoords(veh) - GetEntityCoords(ped)) < 4.0 then return veh, false end
    return nil
end

local DOORS = { { 0, '운전석 문' }, { 1, '조수석 문' }, { 2, '뒷문 (왼쪽)' }, { 3, '뒷문 (오른쪽)' }, { 4, '보닛' }, { 5, '트렁크' } }

local function toggleDoor(veh, i)
    if GetVehicleDoorAngleRatio(veh, i) > 0.1 then SetVehicleDoorShut(veh, i, false) else SetVehicleDoorOpen(veh, i, false, false) end
end

local function vehicleMenu()
    local veh, inside = myVehicle()
    if not veh then return nil end
    local items = {}
    if inside and GetPedInVehicleSeat(veh, -1) == PlayerPedId() then
        local on = GetIsVehicleEngineRunning(veh)
        items[#items + 1] = { label = on and '시동 끄기' or '시동 켜기', icon = 'key', run = function()
            SetVehicleEngineOn(veh, not on, false, true)
            if on then SetVehicleUndriveable(veh, false) end
        end }
    end
    local doors = {}
    for _, d in ipairs(DOORS) do
        if GetIsDoorValid(veh, d[1]) then doors[#doors + 1] = { label = d[2], icon = 'door', run = function() toggleDoor(veh, d[1]) end, keep = true } end
    end
    doors[#doors + 1] = { label = '문 모두 닫기', icon = 'door', run = function() SetVehicleDoorsShut(veh, false) end }
    items[#items + 1] = { label = '문 열기 · 닫기', icon = 'door', sub = doors }
    if inside then
        items[#items + 1] = { label = '창문 내리기 · 올리기', icon = 'window', run = function()
            local down = Entity(veh).state.bndWin
            for i = 0, 3 do if down then RollUpWindow(veh, i) else RollDownWindow(veh, i) end end
            Entity(veh).state:set('bndWin', not down, false)
        end }
        local seats = {}
        local names = { [-1] = '운전석', [0] = '조수석', [1] = '뒷좌석 (왼쪽)', [2] = '뒷좌석 (오른쪽)' }
        for seat = -1, GetVehicleMaxNumberOfPassengers(veh) - 1 do
            if IsVehicleSeatFree(veh, seat) then
                seats[#seats + 1] = { label = (names[seat] or ('좌석 ' .. (seat + 2))) .. '으로', icon = 'seat', run = function() SetPedIntoVehicle(PlayerPedId(), veh, seat) end }
            end
        end
        if #seats > 0 then items[#items + 1] = { label = '자리 옮기기', icon = 'seat', sub = seats } end
    else
        local r = GetEntityRotation(veh, 2)
        if math.abs(r.x) > 60.0 or math.abs(r.y) > 60.0 then
            items[#items + 1] = { label = '차 바로 세우기', icon = 'flip', run = function()
                QBCore.Functions.Progressbar('bnd_flip', '차를 바로 세우는 중…', 5000, false, true, { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true },
                    { animDict = 'missfinale_c2ig_11', anim = 'pushcar_offcliff_f', flags = 1 }, {}, {}, function()
                    ClearPedTasks(PlayerPedId())
                    SetVehicleOnGroundProperly(veh)
                end, function() ClearPedTasks(PlayerPedId()) end)
            end }
        end
    end
    return items
end

local handsUp = false

-- 이모트 (bnd_start 와 같은 동작)
local function loadDict(dict)
    RequestAnimDict(dict)
    local t = GetGameTimer() + 3000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < t do Wait(10) end
end

local function playEmote(e)
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then return notify('차 안에서는 할 수 없어요.', 'error') end
    ClearPedTasks(ped)
    if e.scenario then
        TaskStartScenarioInPlace(ped, e.scenario, 0, true)
    else
        loadDict(e.dict)
        TaskPlayAnim(ped, e.dict, e.anim, 3.0, 3.0, -1, e.flag or 1, 0, false, false, false)
    end
    notify('X 키를 누르면 동작을 멈춰요.', 'primary', 3000)
end

local function emoteList(from, to)
    local items = {}
    for i = from, to do
        local e = Config.Emotes[i]
        if e then items[#items + 1] = { label = e.label, icon = 'emote', run = function() playEmote(e) end } end
    end
    return items
end

local function emoteMenu()
    return {
        { label = '기본 동작', icon = 'emote', sub = emoteList(1, 7) },
        { label = '자세', icon = 'emote', sub = emoteList(8, 13) },
        { label = '춤', icon = 'emote', sub = emoteList(14, 15) },
    }
end

local function citizenMenu()
    local items = {
        { label = handsUp and '손 내리기' or '손 들기', icon = 'hands', run = function()
            local ped = PlayerPedId()
            handsUp = not handsUp
            if handsUp then
                RequestAnimDict('missminuteman_1ig_2')
                local t = GetGameTimer() + 2000
                while not HasAnimDictLoaded('missminuteman_1ig_2') and GetGameTimer() < t do Wait(10) end
                TaskPlayAnim(ped, 'missminuteman_1ig_2', 'handsup_base', 8.0, 8.0, -1, 50, 0, false, false, false)
            else
                StopAnimTask(ped, 'missminuteman_1ig_2', 'handsup_base', 1.0)
            end
        end },
        { label = '신분증 보여주기', icon = 'id', run = function() ExecuteCommand('showid') end },
        { label = '이모트', icon = 'emote', sub = emoteMenu() },
    }
    if started('bnd_phone') then
        items[#items + 1] = { label = '휴대폰 열기', icon = 'phone', run = function() ExecuteCommand('phone') end }
    end
    if started('bnd_voice') then   -- 마이크 끄기 · 켜기 (음소거)
        local m = false
        pcall(function() m = exports.bnd_voice:IsMuted() end)
        items[#items + 1] = { label = m and '마이크 켜기' or '마이크 끄기 (음소거)', icon = m and 'micon' or 'mute', run = function() exports.bnd_voice:ToggleMute() end }
    end
    if started('bnd_trade') then   -- 가까운 사람(3m)에게 1:1 거래 요청
        items[#items + 1] = { label = '거래하기', icon = 'trade', run = function() exports.bnd_trade:Request() end }
    end
    return items
end

local function policeMenu()
    local job = myJob()
    if not job or job.name ~= 'police' or not job.onduty or not started('qb-policejob') then return nil end
    local function onNear(ev)
        return function()
            if not nearestPlayer(2.5) then return notify('가까이에 사람이 없어요.', 'error') end
            TriggerEvent(ev)
        end
    end
    return {
        { label = '수갑 채우기 · 풀기', icon = 'cuff', run = onNear('police:client:CuffPlayer') },
        { label = '끌고 가기', icon = 'hands', run = onNear('police:client:EscortPlayer') },
        { label = '차에 태우기', icon = 'car', run = onNear('police:client:PutPlayerInVehicle') },
        { label = '차에서 내리기', icon = 'car', run = function() TriggerEvent('police:client:SetPlayerOutVehicle') end },
        { label = '몸 수색', icon = 'search', run = onNear('police:client:SearchPlayer') },
        { label = '비상 버튼', icon = 'alert', run = function() TriggerEvent('police:client:SendPoliceEmergencyAlert') end },
    }
end

local function mainItems()
    local items = {}
    local va = vehicleAction()
    if va then items[#items + 1] = { label = va.label, sub_ = va.sub, icon = va.icon, run = va.run } end
    local vm = vehicleMenu()
    if vm and #vm > 0 then items[#items + 1] = { label = '차량 조작', icon = 'car', sub = vm } end
    items[#items + 1] = { label = '시민 행동', icon = 'person', sub = citizenMenu() }
    local pm = policeMenu()
    if pm then items[#items + 1] = { label = '경찰 업무', icon = 'police', sub = pm } end
    local foods = {}
    for _, f in ipairs(foodSlots()) do foods[#foods + 1] = { label = f.label, sub_ = f.sub, image = f.image, icon = f.icon, run = f.run } end
    if #foods > 0 then
        if #foods <= 2 then for _, f in ipairs(foods) do items[#items + 1] = f end
        else items[#items + 1] = { label = '먹기 · 마시기', icon = 'food', sub = foods } end
    end
    return items
end

local function show(items, title)
    curItems = items
    local slots = {}
    for i, it in ipairs(items) do
        if i > Config.MaxSlots then break end
        slots[i] = { label = it.label, sub = it.sub_ or (it.sub and '▸ 더 보기') or nil, image = it.image, icon = it.icon }
    end
    SendNUIMessage({ action = 'open', slots = slots, max = Config.MaxSlots, key = Config.Key, title = title, back = #stack > 0 })
end

local function openWheel()
    if open then return close() end
    if not LocalPlayer.state.isLoggedIn or IsPauseMenuActive() or IsEntityDead(PlayerPedId()) or LocalPlayer.state.isDead then return end
    stack = {}
    open = true
    SetNuiFocus(true, true)
    SetCursorLocation(0.5, 0.5)
    show(mainItems())
end

RegisterCommand('bnd_quickslot', openWheel, false)
RegisterKeyMapping('bnd_quickslot', '선누도 퀵슬롯 (차량 · 시민 행동 · 음식 · 직업)', 'keyboard', Config.Key)

RegisterNUICallback('close', function(_, cb) close() cb('ok') end)

RegisterNUICallback('use', function(d, cb)
    cb('ok')
    local it = curItems[(tonumber(d.i) or -1) + 1]
    if not it then return close() end
    if it.sub then
        stack[#stack + 1] = curItems
        return show(it.sub, it.label)
    end
    if it.keep then
        -- 문 열기처럼 여러 번 누를 수 있는 건 메뉴를 그대로 둬요
        it.run()
        return show(curItems)
    end
    close()
    if it.run then it.run() end
end)

RegisterNUICallback('back', function(_, cb)
    cb('ok')
    local prev = table.remove(stack)
    if prev then show(prev) else close() end
end)

-- 안전벨트를 맨 채로 F 를 누르면: 벨트를 풀고 바로 내려요 (벨트 때문에 안 내려지던 문제)
CreateThread(function()
    while true do
        local sleep = 500
        local ped = PlayerPedId()
        if IsPedInAnyVehicle(ped, false) then
            sleep = 0
            -- R 키 시네마틱 카메라 끄기 (R 은 재장전 키로 써요)
            DisableControlAction(0, 80, true)
            local belt = false
            pcall(function() belt = exports['qb-smallresources']:HasSeatbeltOn() or exports['qb-smallresources']:HasHarness() end)
            local metroDriving = started('bnd_metro') and try('bnd_metro', 'Driving')
            if belt and not metroDriving and IsDisabledControlJustPressed(0, 75) then
                ExecuteCommand('toggleseatbelt')
                Wait(150)
                TaskLeaveVehicle(ped, GetVehiclePedIsIn(ped, false), 0)
            end
            -- F 를 눌렀는데 2.5초가 지나도 못 내리면 (버그로 끼었을 때) 강제로 내려 줘요
            if not metroDriving and (IsControlJustPressed(0, 75) or IsDisabledControlJustPressed(0, 75)) then
                local veh = GetVehiclePedIsIn(ped, false)
                local pressed = GetGameTimer()
                CreateThread(function()
                    while GetGameTimer() - pressed < 2500 do Wait(100) end
                    local p = PlayerPedId()
                    local md = (QBCore.Functions.GetPlayerData() or {}).metadata or {}
                    if md.ishandcuffed or md.isdead or md.inlaststand then return end   -- 수갑 찬 사람 · 기절한 사람은 안 돼요
                    if GetVehiclePedIsIn(p, false) == veh and veh ~= 0 and GetEntitySpeed(veh) < 2.0 and not GetIsTaskActive(p, 2) then
                        local b = false
                        pcall(function() b = exports['qb-smallresources']:HasSeatbeltOn() or exports['qb-smallresources']:HasHarness() end)
                        if b then ExecuteCommand('toggleseatbelt') end
                        SetVehicleDoorsLocked(veh, 1)
                        TaskLeaveVehicle(p, veh, 16)
                    end
                end)
            end
        end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- X = 모든 상호작용 취소 (자세 · 동작 · 시나리오를 바로 멈춰요)
--   진행 막대(먹기 · 살리기 · 운동 등)는 progressbar 가, 손들기는 qb-smallresources 가, 앉기는 bnd_sit 가 X 로 멈춰요
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local ped = PlayerPedId()
        if not IsPedInAnyVehicle(ped, false) and not IsNuiFocused() and IsControlJustPressed(0, 73) then
            local md = (QBCore.Functions.GetPlayerData() or {}).metadata or {}
            local busy = LocalPlayer.state.inv_busy          -- 진행 막대 중이면 progressbar 가 처리해요
            local sitting = started('bnd_sit') and try('bnd_sit', 'IsSitting')
            if not (md.ishandcuffed or md.isdead or md.inlaststand or busy or sitting or IsEntityAttached(ped) or IsPedRagdoll(ped)) then
                if IsPedUsingAnyScenario(ped) or GetScriptTaskStatus(ped, 0x4924437D) ~= 7 then
                    ClearPedTasks(ped)
                end
            end
        end
        Wait(0)
    end
end)

--------------------------------------------------------------------------------
-- F5 업무 종료: 지금 하고 있는 업무를 찾아서 한 번 더 묻고 그만둬요
--------------------------------------------------------------------------------
local function activeJobs()
    local list = {}
    local st = try('bnd_trucking', 'Stage')
    if st then list[#list + 1] = { label = '트럭 운송', run = function() TriggerServerEvent('bnd_truck:server:quit') end } end
    if try('bnd_raid', 'Active') then list[#list + 1] = { label = '에이전시 본부 털기 (크루 전체 작전 실패 · 이번에 챙긴 장물은 사라져요)', run = function() TriggerServerEvent('bnd_raid:server:quit') end } end
    if try('bnd_smuggle', 'Active') then list[#list + 1] = { label = '화물선 마약 밀수 (크루 전체 작전 실패 · 이번에 찾은 마약은 사라져요)', run = function() TriggerServerEvent('bnd_smuggle:server:quit') end } end
    local sw = try('bnd_sweep', 'Active')
    if sw then list[#list + 1] = { label = sw .. ' (크루 전체 작전 실패 · 이번에 챙긴 재료는 사라져요)', run = function() TriggerServerEvent('bnd_sweep:server:quit') end } end
    if try('bnd_salvage', 'Active') then list[#list + 1] = { label = '폐차 수리 (차는 사라지고 10분 뒤에 다시 받을 수 있어요)', run = function() TriggerServerEvent('bnd_salvage:server:quit') end } end
    if try('bnd_metro', 'Driving') then list[#list + 1] = { label = '지하철 운행', run = function() try('bnd_metro', 'StopDriving') end } end
    local rj = try('bnd_work', 'RouteJob')
    if rj then list[#list + 1] = { label = rj .. ' (보증금은 회사 앞에서 끝내야 돌려받아요)', run = function() try('bnd_work', 'QuitRoute') end } end
    return list
end

local pendingQuit = {}

RegisterNetEvent('bnd_quick:client:quit', function(d)
    local j = pendingQuit[tonumber(d.i) or 0]
    pendingQuit = {}
    if j then j.run() end
end)

RegisterCommand('bnd_quitjob', function()
    if not LocalPlayer.state.isLoggedIn then return end
    local list = activeJobs()
    if #list == 0 then return notify('지금 하고 있는 업무가 없어요.') end
    pendingQuit = list
    local menu = { { header = '⛔ 업무 종료', txt = '그만두면 지금까지 한 건 돈을 받지 못할 수 있어요', isMenuHeader = true } }
    for i, j in ipairs(list) do
        menu[#menu + 1] = { header = j.label .. ' 그만두기', params = { event = 'bnd_quick:client:quit', args = { i = i } } }
    end
    menu[#menu + 1] = { header = '취소', params = { event = 'qb-menu:client:closeMenu' } }
    exports['qb-menu']:openMenu(menu)
end, false)
RegisterKeyMapping('bnd_quitjob', '선누도 업무 종료', 'keyboard', Config.QuitKey)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then close() end
end)

-- 소환한 직업 차량은 내려도 잠기지 않게 (내가 L 로 잠갔으면 그대로)
CreateThread(function()
    while true do
        Wait(800)
        local mine = false
        if jobVeh and DoesEntityExist(jobVeh) then pcall(function() mine = exports['qb-vehiclekeys']:LockedByMe(QBCore.Functions.GetPlate(jobVeh)) end) end
        if jobVeh and not mine and DoesEntityExist(jobVeh) and GetVehicleDoorLockStatus(jobVeh) ~= 1 then
            SetVehicleDoorsLocked(jobVeh, 1)
            SetVehicleDoorsLockedForAllPlayers(jobVeh, false)
        end
    end
end)

exports('HasJob', function() return #activeJobs() > 0 end)
