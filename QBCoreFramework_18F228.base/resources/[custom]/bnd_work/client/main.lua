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
    end
end

local function deletePed(id)
    if Peds[id] and DoesEntityExist(Peds[id]) then DeleteEntity(Peds[id]) end
    Peds[id] = nil
end

local function spawnPed(id, job, hub)
    local hash = BW.LoadModel(job.ped or 's_m_m_gentransport')
    if not hash then return end
    
    -- Z축 높이 보정 (땅에 박히는 현상 방지)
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

local makeNodeAt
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
        if ok then return makeNodeAt(job, pos) end
    end
    return nil
end

-- 한 자리에 작업 지점 (+ 소품) 만들기 · 무작위 자리 · 관리자가 찍은 자리 둘 다 써요
makeNodeAt = function(job, pos)
    do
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
            -- 찍은 자리: 정해진 시간 뒤 그 자리에 다시 생겨요
            if n.idx then z.cool = z.cool or {} z.cool[n.idx] = GetGameTimer() + ((Config.Jobs[id] and Config.Jobs[id].respawn) or 60) * 1000 end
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

-- 서버로 광석 판매 요청을 보내는 이벤트
RegisterNetEvent('bnd_work:client:executeMiningSell', function(data)
    -- data = { jobId = 'mining', oreItem = 'copper_ore', type = 'all' 또는 'one' }
    TriggerServerEvent('bnd_work:server:sell', data.jobId, data.oreItem, data.type)
end)

-- 각 광석별 [모두/낱개] 선택 메뉴
RegisterNetEvent('bnd_work:client:openOreSellSubMenu', function(data)
    local jobId = data.jobId
    local ore = data.ore -- { name = '구리광석', item = 'copper_ore', ... }
    local job = Config.Jobs[jobId]

    exports['qb-menu']:openMenu({
        { header = ore.name .. ' 판매', isMenuHeader = true },
        { header = '모두 판매하기', txt = '가진 ' .. ore.name .. '을 전부 판매합니다.', params = { event = 'bnd_work:client:executeMiningSell', args = { jobId = jobId, oreItem = ore.item, type = 'all' } } },
        { header = '낱개로 판매하기', txt = ore.name .. ' 1개를 판매합니다.', params = { event = 'bnd_work:client:executeMiningSell', args = { jobId = jobId, oreItem = ore.item, type = 'one' } } },
        { header = '돌아가기', params = { event = 'bnd_work:client:openMiningMarketMenu', args = jobId } }
    })
end)

-- 채광 판매소 메인 메뉴 (광석 4종류 나열)
RegisterNetEvent('bnd_work:client:openMiningMarketMenu', function(jobId)
    local job = Config.Jobs[jobId]
    local menuItems = {
        { header = job.hubLabel, txt = '판매할 광석을 선택하세요.', isMenuHeader = true }
    }

    for _, ore in ipairs(job.ores) do
        menuItems[#menuItems + 1] = {
            header = ore.name .. ' 팔기',
            txt = ('개당 %d~%d원'):format(ore.price[1], ore.price[2]),
            params = { event = 'bnd_work:client:openOreSellSubMenu', args = { jobId = jobId, ore = ore } }
        }
    end
    menuItems[#menuItems + 1] = { header = '닫기', params = { event = 'qb-menu:closeMenu' } }

    exports['qb-menu']:openMenu(menuItems)
end)

-- 기존 marketAction 함수에 'mining' 분기 추가
local function marketAction(id, job)
    return {
        prompt = ('[E] %s'):format(job.hubLabel),
        run = function()
            if id == 'mining' then
                TriggerEvent('bnd_work:client:openMiningMarketMenu', id)
            elseif id == 'logging' then
                -- 벌목 메뉴
                exports['qb-menu']:openMenu({
                    { header = job.hubLabel, txt = job.desc, isMenuHeader = true },
                    { header = ('%s 팔기'):format(job.unit), txt = ('개당 %d~%d원'):format(job.price[1], job.price[2]), params = { event = 'bnd_work:client:openSellSubMenu', args = id } },
                })
            else
                -- 낚시 등 기존 로직
                exports['qb-menu']:openMenu({
                    { header = job.hubLabel, txt = '물(바다 · 호수 · 강)을 보고 서면 어디서든 낚시해요.', isMenuHeader = true },
                    { header = ('%s 팔기'):format(job.unit), txt = ('1마리 %d~%d원'):format(job.price[1], job.price[2]), params = { event = 'bnd_work:client:menuSell', args = id } },
                    { header = '낚싯대 사기', txt = ('%d원 · 낚시할 때 필요해요'):format(job.rod.price), params = { event = 'bnd_work:client:menuRod', args = id } },
                })
            end
        end,
    }
end

-- 일터 NPC 와 대화 (경찰서 · 시청과 같은 대화창). bnd_npc 가 꺼져 있으면 예전처럼 바로 행동
local function won(n)   -- 12000 → 12,000
    local s = tostring(math.floor(tonumber(n) or 0))
    return (s:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', ''))
end

local function hubOptions(id, job)
    local opts, runs = {}, {}
    local function add(key, label, icon, fn) opts[#opts + 1] = { id = key, label = label, icon = icon } runs[key] = fn end
    if job.rod then
        add('sell', ('%s 팔기 (1마리 %d~%d원)'):format(job.unit, job.price[1], job.price[2]), 'money', function() TriggerServerEvent('bnd_work:server:sell', id) end)
        add('rod', ('낚싯대 사기 (%d원)'):format(job.rod.price), 'cart', function() TriggerServerEvent('bnd_work:server:buyRod', id) end)
    elseif job.type == 'gather' and (job.ores or job.item) then
        -- 가방에 있는 광석 · 목재 아이템을 종류별로 팔아요
        local items = (QBCore.Functions.GetPlayerData() or {}).items or {}
        local function count(name) local n = 0 for _, it in pairs(items) do if it and it.name == name then n = n + (tonumber(it.amount) or 0) end end return n end
        local kinds = job.ores or { { name = job.unit, item = job.item, price = job.price } }
        local any = 0
        for i, o in ipairs(kinds) do
            local n = count(o.item)
            any = any + n
            if job.ores then
                opts[#opts + 1] = { id = 'ore' .. i, label = ('%s %d개 팔기 · 개당 %s~%s원'):format(o.name, n, won(o.price[1]), won(o.price[2])), icon = 'money', disabled = n == 0 }
                runs['ore' .. i] = function() TriggerServerEvent('bnd_work:server:sell', id, o.item, 'all') end
            end
        end
        add('sell', job.ores and ('가진 광석 전부 팔기 (%d개)'):format(any) or ('%s %d개 팔기 · 개당 %s~%s원'):format(job.unit, any, won(job.price[1]), won(job.price[2])), 'money',
            function() TriggerServerEvent('bnd_work:server:sell', id, nil, 'all') end)
    elseif job.type == 'gather' then
        add('sell', ('%s 팔기'):format(job.unit), 'money', function() TriggerServerEvent('bnd_work:server:sell', id) end)
    elseif BW.RouteHubAction then
        local a = BW.RouteHubAction(id, job)
        if a then add('route', (a.prompt or ''):gsub('^%[E%]%s*', ''), 'job', a.run) end
    end
    return opts, runs
end

local function hubTalk(id, job)
    local opts, runs = hubOptions(id, job)
    opts[#opts + 1] = { id = 'exit', label = '나가기', icon = 'exit' }
    local text = job.rod and '물(바다 · 호수 · 강)을 보고 서면 어디서든 낚시할 수 있어요. 잡은 건 여기서 사 드려요.'
        or (job.type == 'gather' and ('%s 가져오셨어요? 바로 쳐 드릴게요.'):format(job.unit))
        or ('%s 일 하러 오셨어요?'):format(job.label)
    exports.bnd_npc:Talk({ ped = Peds[id], name = job.hubLabel or job.label, text = text, options = opts }, function(pick)
        if pick and runs[pick] then runs[pick]() end
    end)
end

local function talkAction(id, job)
    if GetResourceState('bnd_npc') ~= 'started' then return nil end
    return { prompt = ('[E] %s 직원과 대화하기'):format(job.hubLabel or job.label), run = function() hubTalk(id, job) end }
end

local function sellAction(id, job)
    return {
        prompt = ('[E] %s에 팔기'):format(job.unit),
        run = function() TriggerServerEvent('bnd_work:server:sell', id, nil, 'all') end,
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
                if onFoot and not found and d < 2.2 and GetResourceState('bnd_npc') == 'started' and exports.bnd_npc:IsTalking() then
                    found = false   -- 대화 중엔 [E] 안 띄워요
                elseif onFoot and not found and d < 2.2 and talkAction(id, job) then
                    found = talkAction(id, job)
                elseif onFoot and not found and d < 2.2 then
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
                local spots = place.spots
                if spots then   -- 찍은 자리: 가장 가까운 자리까지 거리로 켜고 꺼요
                    d = 99999.0
                    for _, sp in ipairs(spots) do
                        local dd = #(vector2(pos.x, pos.y) - vector2(sp.x, sp.y))
                        if dd < d then d = dd end
                    end
                    d = d - job.radius
                end
                if d < job.radius + 60.0 then
                    local z = Zones[id]
                    if not z then
                        z = { nodes = {}, cool = {} }
                        Zones[id] = z
                    end
                    if spots then
                        local have = {}
                        for _, n in ipairs(z.nodes) do if n.idx then have[n.idx] = true end end
                        local now = GetGameTimer()
                        for i, sp in ipairs(spots) do
                            if not have[i] and (z.cool[i] or 0) <= now then
                                local node = makeNodeAt(job, vector3(sp.x, sp.y, BW.GroundZ(sp.x, sp.y, sp.z)))
                                if node then node.idx = i z.nodes[#z.nodes + 1] = node end
                            end
                        end
                    else
                        while #z.nodes < job.nodes do
                            local node = newNode(job, center, z.nodes)
                            if not node then break end
                            z.nodes[#z.nodes + 1] = node
                        end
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

            -- 낚시: 낚싯대가 있고 앞에 물(바다 · 호수 · 강)이 있으면 어디서든 [E] 낚시하기
            if job.water and onFoot and not found and GetEntitySpeed(ped) < 0.5 and waterAhead(ped, pos) then
                found = actionFor(id, job, pos)
            end
        end

        if not found and onFoot and BW.RouteAction then found = BW.RouteAction(pos) end
        Current = found or nil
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
-- 게임 안 설정(F9)으로 바뀌면 지도 표시를 다시 그려요
RegisterNetEvent('bnd_cfg:set', function(res)
    if res ~= GetCurrentResourceName() then return end
    refreshBlips()
end)

local function applyPlaces(data)
    WorkOverrides = type(data) == 'table' and data or {}
    for id in pairs(Peds) do deletePed(id) end
    for id in pairs(Zones) do clearZone(id) end
    for id in pairs(Stations) do clearStations(id) end
    refreshBlips()
end

RegisterNetEvent('bnd_work:client:places', applyPlaces)

-- 벌이 든 벌집: 피 반 깎기 (죽지는 않아요)
RegisterNetEvent('bnd_work:client:sting', function()
    local ped = PlayerPedId()
    local hp, max = GetEntityHealth(ped), GetEntityMaxHealth(ped)
    local cut = math.floor((max - 100) / 2)
    SetEntityHealth(ped, math.max(101, hp - cut))
    PlayPain(ped, 6, 0, 0)
    ShakeGameplayCam('SMALL_EXPLOSION_SHAKE', 0.15)
end)

-- 관리자 /workspot ... list: 찍은 자리를 60초 동안 지도에 보여 줘요
local SpotBlips = {}
RegisterNetEvent('bnd_work:client:showSpots', function(list)
    for _, b in ipairs(SpotBlips) do RemoveBlip(b) end
    SpotBlips = {}
    for i, sp in ipairs(list or {}) do
        local b = AddBlipForCoord(sp.x, sp.y, sp.z)
        SetBlipSprite(b, 1) SetBlipColour(b, 2) SetBlipScale(b, 0.6)
        ShowNumberOnBlip(b, i)
        SpotBlips[#SpotBlips + 1] = b
    end
    SetTimeout(60000, function() for _, b in ipairs(SpotBlips) do RemoveBlip(b) end SpotBlips = {} end)
end)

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
    BW.SetPrompt(nil)
end)

BW.SpawnPed = spawnPed    -- 노가다 NPC 등 다른 파일에서 쓰기 위해 공개
BW.Peds = Peds    -- 노가다 NPC 생성 확인용

--------------------------------------------------------------------------------
-- F5 키: 미니게임 / 업무 강제 종료 및 마우스 포커스 해제 (비상 탈출)
--------------------------------------------------------------------------------
RegisterNUICallback('closeNUI', function(data, cb)
    SetNuiFocus(false, false)
    ClearPedTasks(PlayerPedId())
    cb('ok')
end)

CreateThread(function()
    while true do
        Wait(0)
        if IsControlJustPressed(0, 166) then -- 166번 = F5 키
            SetNuiFocus(false, false)
            SendNUIMessage({ action = 'closeMinigame' })
            ClearPedTasks(PlayerPedId())
            exports['qb-core']:HideText()
            if BW.Busy then BW.Busy = false end
            TriggerServerEvent('bnd_work:server:clearLast')   -- 하던 일 그만두기 → 바로 다른 일 가능
            BW.Notify('하던 일을 멈췄어요. 이제 다른 일을 할 수 있어요.', 'error', 3000)
            Wait(500)
        end
    end
end)