local QBCore = exports['qb-core']:GetCoreObject()

-- client/route.lua 와 같이 쓰는 도우미
BW = BW or {}
BW.Busy = false
BW.JobHooks = BW.JobHooks or {} -- Hook 등록용 테이블

local Blips, Peds, Zones, Stations = {}, {}, {}, {}
local Current = nil
local PromptText = nil

RegisterNetEvent('QBCore:Client:UpdateObject', function()
    QBCore = exports['qb-core']:GetCoreObject()
end)

--------------------------------------------------------------------------------
-- 도우미
--------------------------------------------------------------------------------
function BW.Notify(msg, nType, length)
    QBCore.Functions.Notify(msg, nType or 'primary', length or 5000)
end

function BW.SetPrompt(text)
    if PromptText == text then return end
    PromptText = text
    if text then exports['qb-core']:DrawText(text, 'left') else exports['qb-core']:HideText() end
end

function BW.LoadModel(name)
    local hash = type(name) == 'number' and name or joaat(name)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local timeout = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < timeout do Wait(10) end
    return HasModelLoaded(hash) and hash or nil
end

function BW.GroundZ(x, y, z)
    for _, h in ipairs({ z + 3.0, z + 30.0, 1000.0 }) do
        local ok, gz = GetGroundZFor_3dCoord(x, y, h, false)
        if ok then return gz end
    end
    return z
end

function BW.Progress(label, seconds, animation, onDone, onCancel)
    BW.Busy = true
    QBCore.Functions.Progressbar('bnd_work', label, seconds * 1000, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
    }, animation or {}, {}, {}, function()
        ClearPedTasks(PlayerPedId())
        BW.Busy = false
        if onDone then onDone() end
    end, function()
        ClearPedTasks(PlayerPedId())
        BW.Busy = false
        if onCancel then onCancel() end
    end)
end

local function vec(t) return vector3(t.x, t.y, t.z) end

--------------------------------------------------------------------------------
-- 지도 표시 / NPC
--------------------------------------------------------------------------------
local function refreshBlips()
    for _, b in pairs(Blips) do RemoveBlip(b) end
    Blips = {}
    if not Config.Blips then return end
    for id, job in pairs(Config.Jobs) do
        local place = WorkPlace(id)
        local at = (job.type == 'task') and place.center or place.hub
        if at and job.blip then
            local b = AddBlipForCoord(at.x, at.y, at.z)
            SetBlipSprite(b, job.blip.sprite)
            SetBlipColour(b, job.blip.colour)
            SetBlipScale(b, 0.75)
            SetBlipAsShortRange(b, true)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName('시민 직업: ' .. job.label)
            EndTextCommandSetBlipName(b)
            Blips[id] = b
        end
        -- 낚시터 (자리마다 하나씩)
        for i, sp in ipairs(job.spots or {}) do
            local p, bl = sp.pos, job.spotBlip or job.blip
            if p and bl then
                local b = AddBlipForCoord(p.x, p.y, p.z)
                SetBlipSprite(b, bl.sprite)
                SetBlipColour(b, bl.colour)
                SetBlipScale(b, 0.6)
                SetBlipAsShortRange(b, true)
                BeginTextCommandSetBlipName('STRING')
                AddTextComponentSubstringPlayerName(sp.label or '낚시터')
                EndTextCommandSetBlipName(b)
                Blips[id .. ':spot' .. i] = b
            end
        end
    end
end

--------------------------------------------------------------------------------
-- 낚시터 표시: 바닥에 낚싯대 몇 개가 박혀 있어요 (내 화면에만, 가까이 가면 생겨요)
--------------------------------------------------------------------------------
local SpotProps = {}   -- [직업:번호] = { 오브젝트 ... }
local ROD_MODEL = 'prop_fishing_rod_01'   -- GTA 낚시 동작이 쓰는 낚싯대

local function clearSpotProps(key)
    for _, o in ipairs(SpotProps[key] or {}) do if DoesEntityExist(o) then DeleteEntity(o) end end
    SpotProps[key] = nil
end

local function makeSpotProps(key, p)
    SpotProps[key] = {}
    local hash = BW.LoadModel(ROD_MODEL)
    if not hash then return end
    -- 모델의 긴 쪽을 찾아서, 물 쪽으로 기울어진 채 땅에 꽂히게 세워요
    local mn, mx = GetModelDimensions(hash)
    local dx, dy, dz = mx.x - mn.x, mx.y - mn.y, mx.z - mn.z
    local w = p.w or 0.0
    local r = math.rad(w)
    local fx, fy = -math.sin(r), math.cos(r)   -- 물 쪽 (앞)
    local rx, ry = fy, -fx                     -- 오른쪽
    for k, off in ipairs({ -1.2, 0.0, 1.2 }) do
        local x, y = p.x + rx * off - fx * 1.0, p.y + ry * off - fy * 1.0
        local gz = BW.GroundZ(x, y, p.z)
        local o = CreateObjectNoOffset(hash, x, y, gz, false, false, false)
        local lean = 20.0 + k * 4.0
        if dz >= dx and dz >= dy then
            SetEntityRotation(o, lean, 0.0, w, 2, true)          -- 세로로 긴 모델: 앞으로 조금 기울이기
        elseif dy >= dx then
            SetEntityRotation(o, 90.0 - lean, 0.0, w, 2, true)   -- 앞뒤로 긴 모델: 세우고 조금 기울이기
        else
            SetEntityRotation(o, 0.0, 90.0 - lean, w + 90.0, 2, true)
        end
        FreezeEntityPosition(o, true)
        SetEntityCollision(o, false, false)
        SpotProps[key][#SpotProps[key] + 1] = o
    end
    SetModelAsNoLongerNeeded(hash)
end

local function deletePed(id)
    if Peds[id] and DoesEntityExist(Peds[id]) then DeleteEntity(Peds[id]) end
    Peds[id] = nil
end

local function spawnPed(id, job, hub)
    local hash = BW.LoadModel(job.ped or 's_m_m_gentransport')
    if not hash then return end
    
    -- ★ Z축 높이 보정 (땅에 박히는 현상 방지)
    local groundZ = BW.GroundZ(hub.x, hub.y, hub.z)
    local ped = CreatePed(4, hash, hub.x, hub.y, groundZ, hub.h or 0.0, false, true)
    
    SetModelAsNoLongerNeeded(hash)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
    Peds[id] = ped
end

--------------------------------------------------------------------------------
-- 작업 지점 (채광, 벌목, 노가다, 청소) / 요리 그릴
--------------------------------------------------------------------------------
local function removeNode(node)
    if node.prop and DoesEntityExist(node.prop) then DeleteEntity(node.prop) end
    node.prop = nil
end

local function newNode(job, center, others)
    for _ = 1, 15 do
        local ang = math.random() * math.pi * 2
        local r = math.sqrt(math.random()) * job.radius
        local x, y = center.x + math.cos(ang) * r, center.y + math.sin(ang) * r
        local pos = vector3(x, y, BW.GroundZ(x, y, center.z))
        local ok = true
        for _, o in ipairs(others) do
            if #(o.pos - pos) < 5.0 then ok = false break end
        end
        if ok then
            local node = { pos = pos }
            if job.prop then
                local hash = joaat(job.prop)
                if not IsModelInCdimage(hash) then
                    print(('^1[bnd_work] 없는 모델 %s -> 쓰레기봉투로 대체'):format(job.prop))
                    hash = joaat('prop_cs_rub_binbag_01')
                end
                RequestModel(hash)
                local deadline = GetGameTimer() + 3000
                while not HasModelLoaded(hash) and GetGameTimer() < deadline do Wait(10) end
                if HasModelLoaded(hash) then
                    node.prop = CreateObject(hash, pos.x, pos.y, pos.z + 0.5, false, false, false)
                    if job.propScale and job.propScale ~= 1.0 then
                        local sc = job.propScale
                        local f, rv, u, p = GetEntityMatrix(node.prop)
                        SetEntityMatrix(node.prop,
                            f.x * sc, f.y * sc, f.z * sc,
                            rv.x * sc, rv.y * sc, rv.z * sc,
                            u.x * sc, u.y * sc, u.z * sc,
                            pos.x, pos.y, pos.z)
                    end
                    SetEntityCoords(node.prop, pos.x, pos.y, pos.z, false, false, false, false)
                    PlaceObjectOnGroundProperly(node.prop)
                    SetEntityVisible(node.prop, true, true)
                    FreezeEntityPosition(node.prop, true)
                    print(('^2[bnd_work] prop 생성됨 %s / %.1f %.1f %.1f'):format(job.prop, pos.x, pos.y, pos.z))
                else
                    print(('^1[bnd_work] 모델 로딩 실패 %s'):format(job.prop))
                end
                SetModelAsNoLongerNeeded(hash)
            end
            return node
        end
    end
    return nil
end

local function clearZone(id)
    local z = Zones[id]
    if not z then return end
    for _, node in ipairs(z.nodes) do removeNode(node) end
    Zones[id] = nil
end

local function clearStations(id)
    for _, s in ipairs(Stations[id] or {}) do
        if s.prop and DoesEntityExist(s.prop) then DeleteEntity(s.prop) end
    end
    Stations[id] = nil
end

local function makeStations(id, job, hub)
    local list = {}
    for i, off in ipairs(job.stations) do
        local x, y = hub.x + off.x, hub.y + off.y
        local pos = vector3(x, y, BW.GroundZ(x, y, hub.z))
        local s = { pos = pos }
        local hash = job.stationProp and BW.LoadModel(job.stationProp)
        if hash then
            s.prop = CreateObject(hash, pos.x, pos.y, pos.z, false, false, false)
            PlaceObjectOnGroundProperly(s.prop)
            FreezeEntityPosition(s.prop, true)
            SetModelAsNoLongerNeeded(hash)
        end
        list[i] = s
    end
    Stations[id] = list
end

local function finishNode(id, node)
    local z = Zones[id]
    if not z then return end
    for i, n in ipairs(z.nodes) do
        if n == node then
            removeNode(n)
            table.remove(z.nodes, i)
            break
        end
    end
end
BW.FinishNode = finishNode

--------------------------------------------------------------------------------
-- 낚시: 앞에 물이 있으면 어디서든
--------------------------------------------------------------------------------
local function waterAhead(ped, pos)
    local fwd = GetEntityForwardVector(ped)
    local fx, fy = pos.x + fwd.x * 5.0, pos.y + fwd.y * 5.0
    local ok, height = GetWaterHeight(fx, fy, pos.z)
    return ok and height < pos.z - 0.3 and pos.z - height < 15.0, vector3(fx, fy, height or pos.z)
end

--------------------------------------------------------------------------------
-- 행동 만들기
--------------------------------------------------------------------------------
local function actionFor(id, job, where, node)
    -- ★ Hook이 등록되어 있으면 Hook 사용 (미니게임 등 특수 행동)
    if BW.JobHooks and BW.JobHooks[id] then
        return {
            prompt = job.action.prompt,
            run = function()
                BW.JobHooks[id](id, job, where, node)
            end
        }
    end
    
    -- Hook 없으면 기본 프로그레스바 (gather/task 직업 공통)
    local scenario = job.action.scenario
    if job.action.scenarios then scenario = job.action.scenarios[math.random(#job.action.scenarios)] end
    return {
        prompt = job.action.prompt,
        run = function()
            local coords = GetEntityCoords(PlayerPedId())
            BW.Progress(job.action.label, job.action.seconds, { task = scenario }, function()
                TriggerServerEvent('bnd_work:server:done', id, { x = coords.x, y = coords.y, z = coords.z })
                if node then
                    finishNode(id, node)
                end
            end)
        end,
    }
end

-- 수산 시장처럼 파는 것도 있는 NPC: 메뉴 (팔기 · 낚싯대 사기)
RegisterNetEvent('bnd_work:client:menuSell', function(id) TriggerServerEvent('bnd_work:server:sell', id) end)
RegisterNetEvent('bnd_work:client:menuRod', function(id) TriggerServerEvent('bnd_work:server:buyRod', id) end)

local function marketAction(id, job)
    return {
        prompt = ('[E] %s'):format(job.hubLabel),
        run = function()
            exports['qb-menu']:openMenu({
                { header = job.hubLabel, txt = '낚시터는 지도의 물고기 표시예요.', isMenuHeader = true },
                { header = ('%s 팔기'):format(job.unit), txt = ('1마리 %d~%d원'):format(job.price[1], job.price[2]), params = { event = 'bnd_work:client:menuSell', args = id } },
                { header = '낚싯대 사기', txt = ('%d원 · 낚시할 때 필요해요'):format(job.rod.price), params = { event = 'bnd_work:client:menuRod', args = id } },
            })
        end,
    }
end

local function sellAction(id, job)
    return {
        prompt = ('[E] %s에 팔기'):format(job.unit),
        run = function() TriggerServerEvent('bnd_work:server:sell', id) end,
    }
end

--------------------------------------------------------------------------------
-- 주변 살피기 (0.3초마다)
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local onFoot = not IsPedInAnyVehicle(ped, false) and not IsEntityDead(ped)
        local found = nil

        for id, job in pairs(Config.Jobs) do
            local place = WorkPlace(id)
            local hub, center = place.hub, place.center

            -- NPC (판매소 / 회사)
            if hub and job.type ~= 'task' then
                local d = #(pos - vec(hub))
                if d < 60.0 and not Peds[id] then spawnPed(id, job, hub) elseif d > 80.0 and Peds[id] then deletePed(id) end
                if onFoot and not found and d < 2.2 then
                    if job.rod then found = marketAction(id, job)
                    elseif job.type == 'gather' then found = sellAction(id, job)
                    elseif BW.RouteHubAction then found = BW.RouteHubAction(id, job) end
                end
            end

            -- 요리 그릴
            if job.stations and hub then
                local d = #(pos - vec(hub))
                if d < 30.0 and not Stations[id] then makeStations(id, job, hub) elseif d > 80.0 and Stations[id] then clearStations(id) end
                if onFoot and not found and Stations[id] then
                    for _, s in ipairs(Stations[id]) do
                        if #(pos - s.pos) < 1.8 then found = actionFor(id, job, s.pos) break end
                    end
                end
            end

            -- 작업 지점
            if center and job.radius and not job.stations and not job.anywhere then
                local d = #(vector2(pos.x, pos.y) - vector2(center.x, center.y))
                if d < job.radius + 60.0 then
                    local z = Zones[id]
                    if not z then
                        z = { nodes = {} }
                        Zones[id] = z
                    end
                    while #z.nodes < job.nodes do
                        local node = newNode(job, center, z.nodes)
                        if not node then break end
                        z.nodes[#z.nodes + 1] = node
                    end
                    for _, node in ipairs(z.nodes) do
                        -- 멀리서 만든 지점은 땅이 덜 불러와져 높이가 틀릴 수 있어서, 가까이 오면 한 번 더 맞춰요
                        if not node.refined and #(pos - node.pos) < 25.0 then
                            node.refined = true
                            node.pos = vector3(node.pos.x, node.pos.y, BW.GroundZ(node.pos.x, node.pos.y, node.pos.z))
                            if node.prop and DoesEntityExist(node.prop) then
                                SetEntityCoords(node.prop, node.pos.x, node.pos.y, node.pos.z, false, false, false, false)
                                PlaceObjectOnGroundProperly(node.prop)
                            end
                        end
                    end
                    if onFoot and not found then
                        for _, node in ipairs(z.nodes) do
                            if #(pos - node.pos) < 1.8 then found = actionFor(id, job, node.pos, node) break end
                        end
                    end
                elseif d > job.radius + 120.0 and Zones[id] then
                    clearZone(id)
                end
            end

            -- 낚시터: 가까이 가면 낚싯대 표시, 낚시터 안에서 물을 보고 서면 [E] 낚시하기
            for i, sp in ipairs(job.spots or {}) do
                local p = sp.pos
                if p then
                    local key = id .. ':' .. i
                    local d = #(vector2(pos.x, pos.y) - vector2(p.x, p.y))
                    if d < 90.0 and not SpotProps[key] then makeSpotProps(key, p)
                    elseif d > 130.0 and SpotProps[key] then clearSpotProps(key) end
                    if onFoot and not found and d <= (job.spotRadius or 12.0) and GetEntitySpeed(ped) < 0.5 and waterAhead(ped, pos) then
                        found = actionFor(id, job, pos)
                    end
                end
            end
        end

        if not found and onFoot and BW.RouteAction then found = BW.RouteAction(pos) end
        Current = found
        Wait(300)
    end
end)

-- 표시 그리기 + 키 입력 (매 프레임)
CreateThread(function()
    while true do
        local sleep = 300
        local pos = GetEntityCoords(PlayerPedId())
        for _, z in pairs(Zones) do
            for _, node in ipairs(z.nodes) do
                if #(pos - node.pos) < 30.0 then
                    sleep = 0
                    DrawMarker(2, node.pos.x, node.pos.y, node.pos.z + 1.2, 0.0, 0.0, 0.0, 0.0, 180.0, 0.0, 0.3, 0.3, 0.3, 80, 200, 255, 180, true, true, 2, false, nil, nil, false)
                end
            end
        end
        if BW.DrawRoute then
            if BW.DrawRoute(pos) then sleep = 0 end
        end
        if Current and not BW.Busy then
            sleep = 0
            BW.SetPrompt(Current.prompt)
            if IsControlJustReleased(0, 38) then
                local a = Current
                Current = nil
                BW.SetPrompt(nil)
                a.run()
                Wait(300)
            end
        else
            BW.SetPrompt(nil)
        end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- /work : 직업 목록 + 길 안내
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_work:client:waypoint', function(id)
    local place = WorkPlace(id)
    local job = Config.Jobs[id]
    local at = place and ((job.type == 'task') and place.center or place.hub)
    if at then
        SetNewWaypoint(at.x, at.y)
        BW.Notify(('%s 일터를 지도에 표시했어요.'):format(job.label), 'success')
    end
end)

RegisterCommand(Config.Command, function()
    QBCore.Functions.TriggerCallback('bnd_work:server:stock', function(stock)
        local menu = { { header = '시민 직업', txt = '직업 배정 없이 누구나 할 수 있어요. 고르면 지도에 길을 표시해요.', isMenuHeader = true } }
        local ids = {}
        for id in pairs(Config.Jobs) do ids[#ids + 1] = id end
        table.sort(ids, function(a, b) return (Config.Jobs[a].order or 99) < (Config.Jobs[b].order or 99) end)
        for _, id in ipairs(ids) do
            local job = Config.Jobs[id]
            local extra = ''
            if job.type == 'gather' then extra = (' · 가방 %d/%d'):format(tonumber(stock[id]) or 0, job.capacity) end
            menu[#menu + 1] = {
                header = job.label .. extra,
                txt = job.desc,
                params = { event = 'bnd_work:client:waypoint', args = id },
            }
        end
        exports['qb-menu']:openMenu(menu)
    end)
end, false)

CreateThread(function()
    TriggerEvent('chat:addSuggestion', '/' .. Config.Command, '시민 직업 목록 (운송, 채광, 환경미화, 벌목, 요리, 낚시, 노가다, 청소)')
end)

--------------------------------------------------------------------------------
-- 위치 받기 / 정리
--------------------------------------------------------------------------------
local function clearAllSpots()
    for key in pairs(SpotProps) do clearSpotProps(key) end
end

-- /fishpoint 로 낚시터가 바뀌면 (cfgsync 가 Config 를 먼저 바꿔 둬요) 지도 표시 · 낚싯대를 다시 그려요
RegisterNetEvent('bnd_cfg:set', function(res)
    if res ~= GetCurrentResourceName() then return end
    clearAllSpots()
    refreshBlips()
end)

local function applyPlaces(data)
    WorkOverrides = type(data) == 'table' and data or {}
    clearAllSpots()
    for id in pairs(Peds) do deletePed(id) end
    for id in pairs(Zones) do clearZone(id) end
    for id in pairs(Stations) do clearStations(id) end
    refreshBlips()
end

RegisterNetEvent('bnd_work:client:places', applyPlaces)

CreateThread(function()
    Wait(1500)
    QBCore.Functions.TriggerCallback('bnd_work:server:places', applyPlaces)
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    for id in pairs(Peds) do deletePed(id) end
    for id in pairs(Zones) do clearZone(id) end
    for id in pairs(Stations) do clearStations(id) end
    for _, b in pairs(Blips) do RemoveBlip(b) end
    clearAllSpots()
    BW.SetPrompt(nil)
end)

BW.SpawnPed = spawnPed    -- 노가다 NPC 등 다른 파일에서 쓰기 위해 공개
BW.Peds = Peds    -- 노가다 NPC 생성 확인용

--------------------------------------------------------------------------------
-- F5 키: 미니게임 / 업무 강제 종료 및 마우스 포커스 해제 (비상 탈출)
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        Wait(0)
        if IsControlJustPressed(0, 166) then -- 166번 = F5 키
            SetNuiFocus(false, false)
            SendNUIMessage({ action = 'closeMinigame' })
            ClearPedTasks(PlayerPedId())
            exports['qb-core']:HideText()
            if BW.Busy then BW.Busy = false end
            BW.Notify('업무 / 미니게임을 강제 종료했습니다.', 'primary', 2500)
            Wait(1000)
        end
    end
end)