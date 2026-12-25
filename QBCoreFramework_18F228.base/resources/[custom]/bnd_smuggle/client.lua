local QBCore = exports['qb-core']:GetCoreObject()

local S = nil            -- 서버가 보내 준 작전 상태
local LeftAt = 0         -- 남은 시간 계산용
local Blips = {}
local Crates = {}        -- [번호] = 물건 (내 화면에만)
local Mine = {}          -- 내가 만든 경비 · 추격조 (끝나면 지워요)
local Searching = false
local Arrived = false
local Ambushed = false
local VanReported = false
local ScoutPct, InVan, NearDrop = 0, false, false
ShowUntil = 0
ScoutT, ScoutSent = 0, false
ZoneIn, ZoneAt = nil, 0

local function notify(msg, kind, ms) QBCore.Functions.Notify(msg, kind or 'primary', ms or 5000) end

local function loadModel(m)
    local h = type(m) == 'number' and m or GetHashKey(m)
    if not IsModelInCdimage(h) then return nil end
    RequestModel(h)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
    return HasModelLoaded(h) and h or nil
end

local function clearBlip(k) if Blips[k] then RemoveBlip(Blips[k]) Blips[k] = nil end end
local function clearCrates() for i, o in pairs(Crates) do if DoesEntityExist(o) then DeleteEntity(o) end Crates[i] = nil end end

local function cleanup()
    SendNUIMessage({ action = 'hide' })
    for k in pairs(Blips) do clearBlip(k) end
    clearCrates()
    for _, e in ipairs(Mine) do if DoesEntityExist(e) then DeleteEntity(e) end end
    Mine = {}
    S, Searching, Arrived, Ambushed, VanReported = nil, false, false, false, false
    ScoutT, ScoutSent, ScoutPct, InVan, NearDrop = 0, false, 0, false, false
    ZoneIn, ZoneAt = nil, 0
end

local function hostileGroup()
    local _, g = AddRelationshipGroup('BND_SMUGGLE_CARTEL')
    SetRelationshipBetweenGroups(5, g, GetHashKey('PLAYER'))
    SetRelationshipBetweenGroups(5, GetHashKey('PLAYER'), g)
    SetRelationshipBetweenGroups(0, g, g)
    return g
end

local function armPed(ped, group, weapon)
    SetEntityAsMissionEntity(ped, true, true)
    SetPedRelationshipGroupHash(ped, group)
    SetPedMaxHealth(ped, Config.GuardHealth) SetEntityHealth(ped, Config.GuardHealth)
    SetPedArmour(ped, Config.GuardArmor)
    SetPedAccuracy(ped, Config.GuardAccuracy)
    SetPedCombatAttributes(ped, 46, true)
    SetPedCombatAttributes(ped, 5, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedDropsWeaponsWhenDead(ped, false)
    SetPedSeeingRange(ped, Config.GuardSight or 45.0)
    SetPedHearingRange(ped, Config.GuardSight or 45.0)
    SetPedCombatAbility(ped, math.floor(Config.GuardAbility or 2))
    Entity(ped).state:set('bnd_npcDmg', Config.GuardDamage or 1.0, true)   -- 주는 피해 배율 (bnd_combat)
    GiveWeaponToPed(ped, GetHashKey(weapon), 250, false, true)
    SetCurrentPedWeapon(ped, GetHashKey(weapon), true)
end

--------------------------------------------------------------------------------
-- 브리핑: 화물선으로 GPS
--------------------------------------------------------------------------------
-- 밑작업: 넓은 수색 구역만 (정확한 배 위치는 안 알려 줘요)
RegisterNetEvent('bnd_smuggle:client:brief', function(area, name)
    cleanup()
    local r = AddBlipForRadius(area.x, area.y, area.z, (area.r or 260.0) + 0.0)
    SetBlipColour(r, 1)
    SetBlipAlpha(r, 110)
    Blips.area = r
    local b = AddBlipForCoord(area.x, area.y, area.z)
    SetBlipSprite(b, 161)          -- 수색
    SetBlipColour(b, 1)
    SetBlipRoute(b, true)
    SetBlipRouteColour(b, 1)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(name .. ' · 목표 화물선 수색 구역') EndTextCommandSetBlipName(b)
    Blips.areaC = b
    TriggerServerEvent('bnd_smuggle:server:sync')
end)

-- 화물선을 찾았어요 → 정확한 위치
RegisterNetEvent('bnd_smuggle:client:found', function(c)
    clearBlip('area') clearBlip('areaC')
    if Blips.ship then return end
    local b = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(b, 410)          -- 배
    SetBlipColour(b, 1)
    SetBlipRoute(b, true)
    SetBlipRouteColour(b, 1)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(Config.Name .. ' · 목표 화물선') EndTextCommandSetBlipName(b)
    Blips.ship = b
end)

RegisterNetEvent('bnd_smuggle:client:ended', function() cleanup() end)
exports('Active', function() return S ~= nil end)   -- F5 업무 종료 (bnd_quickslot)

-- GTA 습격 완료처럼 초록 화면 + 효과음
local CelebUntil = 0
RegisterNetEvent('bnd_smuggle:client:celebrate', function(d)
    if type(d) ~= 'table' then return end
    local secs = tonumber(d.seconds) or 11
    CelebUntil = GetGameTimer() + secs * 1000
    local myUntil = CelebUntil
    AnimpostfxPlay('HeistCelebPass', 0, true)
    PlaySoundFrontend(-1, 'Mission_Pass_Notify', 'DLC_HEISTS_GENERAL_FRONTEND_SOUNDS', true)
    SendNUIMessage({ action = 'celebrate', data = d })
    SetTimeout(secs * 1000, function()
        if CelebUntil ~= myUntil then return end
        AnimpostfxStop('HeistCelebPass')
        SendNUIMessage({ action = 'celebrateEnd' })
    end)
end)
AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() then AnimpostfxStop('HeistCelebPass') end end)

--------------------------------------------------------------------------------
-- 1단계 준비 (한 명만): 갑판 자리 찾기 → 상자 · 경비 자리
--   화물선 위를 촘촘히 훑어서, 부두보다 높고 머리 위가 트인 가장 흔한 높이(= 갑판)를 골라요
--------------------------------------------------------------------------------
local function groundAt(x, y, fromZ)
    local ok, z = GetGroundZFor_3dCoord(x + 0.0, y + 0.0, fromZ + 0.0, false)
    if ok then return z end
    return nil
end

local function scanDeck()
    local c = Config.Ship.center
    local R = Config.Ship.scanRadius
    local cands = {}
    for dx = -R, R, 4.0 do
        for dy = -R, R, 4.0 do
            if dx * dx + dy * dy <= R * R then
                local x, y = c.x + dx, c.y + dy
                -- 아래에서부터 올라가며 처음 만나는 높은 바닥 (부두 · 물보다 높은 곳)
                local deck = nil
                for fz = 9.0, 44.0, 2.5 do
                    local g = groundAt(x, y, fz)
                    if g and g > 8.0 and g < fz then deck = g break end
                end
                if deck then
                    local over = groundAt(x, y, deck + 2.6)   -- 머리 위가 트였는지 (컨테이너 아래가 아닌지)
                    if over and math.abs(over - deck) < 0.4 then cands[#cands + 1] = { x = x, y = y, z = deck } end
                end
            end
        end
        Wait(0)
    end
    if #cands == 0 then return {} end
    -- 가장 흔한 높이 = 갑판
    local bins = {}
    for _, p in ipairs(cands) do local k = math.floor(p.z + 0.5) bins[k] = (bins[k] or 0) + 1 end
    local best, bestN = nil, -1
    for k, n in pairs(bins) do if n > bestN then best, bestN = k, n end end
    local deck = {}
    for _, p in ipairs(cands) do if math.abs(p.z - best) <= 1.2 then deck[#deck + 1] = p end end
    return deck
end

-- 서로 멀리 떨어진 자리 n개 고르기
local function spread(points, n, avoid)
    local out, used = {}, {}
    if #points == 0 then return out end
    local first = math.random(1, #points)
    out[1] = points[first] used[first] = true
    while #out < n do
        local bi, bd = nil, -1
        for i, p in ipairs(points) do
            if not used[i] then
                local d = math.huge
                for _, q in ipairs(out) do d = math.min(d, (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) end
                for _, q in ipairs(avoid or {}) do d = math.min(d, (p.x - q.x) ^ 2 + (p.y - q.y) ^ 2 + 9.0) end
                if d > bd then bi, bd = i, d end
            end
        end
        if not bi then break end
        used[bi] = true
        out[#out + 1] = points[bi]
    end
    return out
end

RegisterNetEvent('bnd_smuggle:client:setup', function(runId, manual)
    manual = manual or {}
    CreateThread(function()
        local c = Config.Ship.center
        local deadline = GetGameTimer() + 15000
        while GetGameTimer() < deadline do
            RequestCollisionAtCoord(c.x, c.y, c.z)
            if HasCollisionLoadedAroundEntity(PlayerPedId()) then break end
            Wait(300)
        end
        Wait(500)
        -- 관리자가 찍은 자리가 있으면 그걸 쓰고, 없으면 갑판을 자동으로 찾아요
        local spots = manual.spots
        local guardSpots = manual.guards
        if not spots or not guardSpots then
            local deck = scanDeck()
            spots = spots or spread(deck, Config.SearchSpots)
            guardSpots = guardSpots or spread(deck, Config.GuardCount, spots)
        end
        local g = hostileGroup()
        local nets = {}
        for i, p in ipairs(guardSpots) do
            local h = loadModel(Config.GuardModels[((i - 1) % #Config.GuardModels) + 1])
            if h then
                RequestCollisionAtCoord(p.x, p.y, p.z)
                if i % 5 == 0 then Wait(100) end   -- 많이 나올 때 한꺼번에 몰리지 않게
                local ped = CreatePed(4, h, p.x, p.y, p.z, (p.w or math.random(0, 359)) + 0.0, true, true)
                armPed(ped, g, Config.GuardWeapons[((i - 1) % #Config.GuardWeapons) + 1])
                TaskGuardCurrentPosition(ped, 10.0, 10.0, true)
                SetModelAsNoLongerNeeded(h)
                Mine[#Mine + 1] = ped
                nets[#nets + 1] = NetworkGetNetworkIdFromEntity(ped)
            end
        end
        TriggerServerEvent('bnd_smuggle:server:spots', runId, spots, nets)
    end)
end)

--------------------------------------------------------------------------------
-- 상태: 상자 · 차량 · 목표 지점 표시
--------------------------------------------------------------------------------
local function placeCrates()
    if not S or not S.spots or S.stage ~= 1 then clearCrates() return end
    local done = {}
    for _, i in ipairs(S.searched or {}) do done[i] = true end
    local h = loadModel(Config.CrateModel)
    for i, p in ipairs(S.spots) do
        if done[i] then
            if Crates[i] and DoesEntityExist(Crates[i]) then DeleteEntity(Crates[i]) end
            Crates[i] = nil
        elseif not Crates[i] and h then
            local o = CreateObject(h, p.x, p.y, p.z, false, false, false)
            PlaceObjectOnGroundProperly(o)
            FreezeEntityPosition(o, true)
            Crates[i] = o
        end
    end
end

RegisterNetEvent('bnd_smuggle:client:state', function(st)
    local first = S == nil
    S = st
    LeftAt = GetGameTimer() + (st.left or 0) * 1000
    placeCrates()
    if st.stage == 2 then
        clearBlip('ship')
        if not Blips.drop and st.drop then
            local b = AddBlipForCoord(st.drop.x, st.drop.y, st.drop.z)
            SetBlipSprite(b, 501)       -- 소포
            SetBlipColour(b, 5)
            SetBlipRoute(b, true)
            SetBlipRouteColour(b, 5)
            BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName('밀수 목표: ' .. st.drop.name) EndTextCommandSetBlipName(b)
            Blips.drop = b
        end
        if st.van and not Blips.van and NetworkDoesNetworkIdExist(st.van) then
            local v = NetToVeh(st.van)
            if v ~= 0 then
                local b = AddBlipForEntity(v)
                SetBlipSprite(b, 67)        -- 밴
                SetBlipColour(b, 2)
                BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName('운반 차량') EndTextCommandSetBlipName(b)
                Blips.van = b
            end
        end
    end
    if st.stage == 3 then
        clearBlip('drop') clearBlip('van') clearBlip('ship')
        if st.car and not Blips.car and NetworkDoesNetworkIdExist(st.car) then
            local v = NetToVeh(st.car)
            if v ~= 0 then
                local b = AddBlipForEntity(v)
                SetBlipSprite(b, 225) SetBlipColour(b, 3)
                BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName('크루 차량 (도주)') EndTextCommandSetBlipName(b)
                Blips.car = b
            end
        end
    end
    if first then
        if st.stage == 0 and not Blips.areaC and st.area then
            TriggerEvent('bnd_smuggle:client:brief', st.area, Config.Name)
        elseif st.stage == 1 and not Blips.ship then
            TriggerEvent('bnd_smuggle:client:found', Config.Ship.center)
        end
    end
end)

--------------------------------------------------------------------------------
-- 상자 뒤지기
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_smuggle:client:search', function(i)
    if Searching then return end
    Searching = true
    local ped = PlayerPedId()
    TaskStartScenarioInPlace(ped, 'PROP_HUMAN_BUM_BIN', 0, true)
    QBCore.Functions.Progressbar('bnd_smuggle_search', '화물 상자 뒤지는 중...', Config.SearchSeconds * 1000, false, true,
        { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true }, {}, {}, {},
        function()
            ClearPedTasks(PlayerPedId())
            Searching = false
            TriggerServerEvent('bnd_smuggle:server:finishSearch', i, true)
        end,
        function()
            ClearPedTasks(PlayerPedId())
            Searching = false
            TriggerServerEvent('bnd_smuggle:server:finishSearch', i, false)
        end)
end)

--------------------------------------------------------------------------------
-- 2단계: 운반 차량 (마약을 마지막으로 찾은 사람 화면에서 만들어요)
--------------------------------------------------------------------------------
-- 마약을 가진 크루 중 가장 가까운 사람 (없으면 nil)
local function nearestHolder(from)
    local best, bd = nil, math.huge
    for _, sid in ipairs((S and S.holders) or {}) do
        local pl = GetPlayerFromServerId(sid)
        if pl and pl ~= -1 then
            local ped = GetPlayerPed(pl)
            if ped ~= 0 and DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) then
                local d = #(GetEntityCoords(ped) - from)
                if d < bd then best, bd = ped, d end
            end
        end
    end
    return best, bd
end

local function chase(driver, gunner, target)
    if driver and DoesEntityExist(driver) and not IsPedDeadOrDying(driver, true) then
        TaskVehicleChase(driver, target)
        SetTaskVehicleChaseBehaviorFlag(driver, 1, true)
        SetTaskVehicleChaseIdealPursuitDistance(driver, 15.0)
    end
    if gunner and DoesEntityExist(gunner) and not IsPedDeadOrDying(gunner, true) then
        TaskCombatPed(gunner, target, 0, 16)
    end
end

local function removeCar(c)
    for _, e in ipairs({ c.driver, c.gunner, c.car }) do
        if e and DoesEntityExist(e) then
            NetworkRequestControlOfEntity(e)
            SetEntityAsMissionEntity(e, true, true)
            DeleteEntity(e)
        end
    end
end

local function spawnAmbush(runId, van)
    local A = Config.Ambush
    if not A.enabled then return end
    local g = hostileGroup()
    local nets, cars = {}, {}
    local vh = loadModel(A.model)
    if not vh then return end
    for k = 1, A.cars do
        local back = GetOffsetFromEntityInWorldCoords(van, (k - 1) * 6.0, -110.0 - k * 15.0, 0.0)
        local ok, node, head = GetClosestVehicleNodeWithHeading(back.x, back.y, back.z, 1, 3.0, 0)
        if not ok then   -- 길이 안 불러와졌으면 조금 더 가까이 · 그래도 없으면 그 자리 땅 위에
            back = GetOffsetFromEntityInWorldCoords(van, (k - 1) * 6.0, -60.0 - k * 12.0, 0.0)
            ok, node, head = GetClosestVehicleNodeWithHeading(back.x, back.y, back.z, 1, 3.0, 0)
            if not ok then
                local found, gz = GetGroundZFor_3dCoord(back.x, back.y, back.z + 50.0, false)
                node, head, ok = vector3(back.x, back.y, found and gz or back.z), GetEntityHeading(van), true
            end
        end
        if ok then
            local car = CreateVehicle(vh, node.x, node.y, node.z, head, true, true)
            SetEntityAsMissionEntity(car, true, true)
            Mine[#Mine + 1] = car
            nets[#nets + 1] = NetworkGetNetworkIdFromEntity(car)
            local c = { car = car }
            for seat = -1, 0 do
                local ph = loadModel(A.pedModels[((seat + 1) % #A.pedModels) + 1])
                if ph then
                    local p = CreatePedInsideVehicle(car, 4, ph, seat, true, true)
                    armPed(p, g, A.weapon)
                    if seat == -1 then c.driver = p else c.gunner = p end
                    Mine[#Mine + 1] = p
                    nets[#nets + 1] = NetworkGetNetworkIdFromEntity(p)
                    SetModelAsNoLongerNeeded(ph)
                end
            end
            local t = nearestHolder(GetEntityCoords(car)) or PlayerPedId()
            c.target = t
            chase(c.driver, c.gunner, t)
            cars[#cars + 1] = c
        end
    end
    SetModelAsNoLongerNeeded(vh)
    if #nets > 0 then
        TriggerServerEvent('bnd_smuggle:server:nets', runId, nets)
        notify('뒤에 카르텔 추격조가 따라붙었어요! 마약을 가진 사람을 노려요.', 'error', 7000)
    end
    print(('[bnd_smuggle] 추격조 차 %d대 만듦 (모델 %s)'):format(#cars, tostring(A.model)))
    -- 마약을 가진 크루 모두를 쫓아요: 차마다 가장 가까운 사람 · 너무 멀어지면 없애요
    CreateThread(function()
        while S and S.id == runId and (S.stage or 0) == 2 and #cars > 0 do
            Wait((A.retarget or 2) * 1000)
            for i = #cars, 1, -1 do
                local c = cars[i]
                if not DoesEntityExist(c.car) then
                    table.remove(cars, i)
                else
                    local t, d = nearestHolder(GetEntityCoords(c.car))
                    if not t and (A.despawn or 300.0) > #(GetEntityCoords(c.car) - GetEntityCoords(PlayerPedId())) then t, d = PlayerPedId(), 0.0 end   -- 마약 가진 사람을 못 찾으면 나를 쫓아요
                    if not t or d > (A.despawn or 300.0) then
                        removeCar(c)
                        table.remove(cars, i)
                    elseif t ~= c.target then
                        c.target = t
                        chase(c.driver, c.gunner, t)
                    end
                end
            end
        end
    end)
end

RegisterNetEvent('bnd_smuggle:client:spawnVan', function(runId, c)
    CreateThread(function()
        local h = loadModel(Config.VanModel)
        if not h then return end
        local ok, node, head = GetClosestVehicleNodeWithHeading(c.x, c.y, c.z, 1, 3.0, 0)
        if not ok then local me = GetEntityCoords(PlayerPedId()) node, head = me, 0.0 end
        local v = CreateVehicle(h, node.x, node.y, node.z + 0.5, head, true, true)
        SetEntityAsMissionEntity(v, true, true)
        SetVehicleNumberPlateText(v, Config.VanPlate)
        SetVehicleOnGroundProperly(v)
        SetVehicleEngineOn(v, false, true, false)
        SetModelAsNoLongerNeeded(h)
        local net = NetworkGetNetworkIdFromEntity(v)
        SetNetworkIdCanMigrate(net, true)
        TriggerServerEvent('bnd_smuggle:server:van', runId, net)
    end)
end)

-- 추격조: 서버가 지금 밴 운전자에게 보내요 (출발하고 Ambush.delay 초 뒤)
RegisterNetEvent('bnd_smuggle:client:ambush', function(runId, net)
    if Ambushed or not S or S.id ~= runId then return end
    -- 밴이 안 보이면 (멀리 있거나 다른 사람이 운전) 내 차 · 내 캐릭터 뒤에 만들어요
    local v = (net and NetworkDoesNetworkIdExist(net)) and NetToVeh(net) or 0
    if v == 0 or not DoesEntityExist(v) then
        local ped = PlayerPedId()
        v = GetVehiclePedIsIn(ped, false)
        if v == 0 then v = ped end
    end
    Ambushed = true
    CreateThread(function() spawnAmbush(runId, v) end)
end)

-- 3단계: 크루 도주 차량 (밴을 반납한 사람 화면에서 · 원래 세계)
-- 목표 지점 근처 도로 자리를 서버에 알려 줘요 (크루가 타고 온 차를 거기로 옮겨요)
RegisterNetEvent('bnd_smuggle:client:getawaySpot', function(runId, d)
    CreateThread(function()
        Wait(1500)
        clearBlip('drop') clearBlip('van')
        local ok, node, head = GetClosestVehicleNodeWithHeading(d.x + 0.0, d.y + 0.0, d.z + 0.0, 1, 3.0, 0)
        if not ok then local me = GetEntityCoords(PlayerPedId()) node, head = me, GetEntityHeading(PlayerPedId()) end
        TriggerServerEvent('bnd_smuggle:server:getawaySpot', runId, { x = node.x, y = node.y, z = node.z, h = head })
    end)
end)

RegisterNetEvent('bnd_smuggle:client:spawnGetaway', function(runId, d)
    CreateThread(function()
        Wait(1500)   -- 원래 세계로 옮겨진 뒤에 만들어요
        clearBlip('drop') clearBlip('van')
        local h = loadModel(Config.GetawayModel)
        if not h then return end
        local ok, node, head = GetClosestVehicleNodeWithHeading(d.x + 0.0, d.y + 0.0, d.z + 0.0, 1, 3.0, 0)
        if not ok then local me = GetEntityCoords(PlayerPedId()) node, head = me, GetEntityHeading(PlayerPedId()) end
        local v = CreateVehicle(h, node.x, node.y, node.z + 0.5, head, true, true)
        SetEntityAsMissionEntity(v, true, true)
        SetVehicleNumberPlateText(v, Config.GetawayPlate)
        SetVehicleOnGroundProperly(v)
        SetModelAsNoLongerNeeded(h)
        local net = NetworkGetNetworkIdFromEntity(v)
        SetNetworkIdCanMigrate(net, true)
        TriggerServerEvent('bnd_smuggle:server:getaway', runId, net)
    end)
end)

RegisterNetEvent('bnd_smuggle:client:keys', function(plate)
    TriggerEvent('vehiclekeys:client:SetOwner', plate)
end)

--------------------------------------------------------------------------------
-- 화면 · 상호작용
--------------------------------------------------------------------------------
-- [E] 안내: 시청 NPC 처럼 화면 왼쪽 qb-core 안내창으로 (머리 위 글자 대신)
--   그리는 곳에서 매 프레임 hint(글자) 를 부르면, 안 부르게 되면 알아서 사라져요
local HintText, HintAt, HintShown = nil, 0, nil
local function hint(text)
    HintText = tostring(text or ''):gsub('~n~', ' · ')
    HintAt = GetGameTimer()
end
CreateThread(function()
    while true do
        local want = (HintText and GetGameTimer() - HintAt < 250) and HintText or nil
        if want and GetResourceState('bnd_npc') == 'started' and (exports.bnd_npc:IsTalking() or exports.bnd_npc:IsPanelOpen()) then want = nil end   -- 대화 중엔 숨겨요
        if want ~= HintShown then
            if want then exports['qb-core']:DrawText(want, 'left') else exports['qb-core']:HideText() end
            HintShown = want
        end
        Wait(100)
    end
end)
AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() and HintShown then exports['qb-core']:HideText() end end)
local function draw3D(x, y, z, text) hint(text) end   -- 예전 이름 그대로 (GTA 글꼴은 한글이 깨져서 안내창으로)

-- 미니맵 위 진행표 (트럭 운송과 같은 모양)
local lastPanel, panelAt = '', 0
local function panel()
    if not S or IsPauseMenuActive() then
        if lastPanel ~= 'hide' then SendNUIMessage({ action = 'hide' }) lastPanel = 'hide' end
        return
    end
    local st = S.stage or 0
    local steps = {
        { label = '항구에서 목표 화물선 찾기', sub = (st == 0 and ScoutPct > 0) and ('확인 중 ' .. ScoutPct .. '%') or nil },
        { label = '화물선에서 마약 찾기', sub = (st >= 1) and ('(' .. (S.found or 0) .. '/' .. (S.need or Config.DrugsNeeded) .. ')') or nil },
        { label = '운반 차량 타기' },
        { label = '목표 지점으로 운반', sub = (st == 2 and S.drop) and S.drop.name or nil },
        { label = '밴 반납하고 돈 받기' },
        { label = ('%d분 동안 마약 지키기 (경찰 따돌리기)'):format(math.floor(Config.PursuitSeconds / 60)) },
    }
    local now = 1
    if st == 1 then now = 2 elseif st == 2 then now = (not InVan) and 3 or (NearDrop and 5 or 4) elseif st == 3 then now = 6 end
    for i, s in ipairs(steps) do s.done = i < now s.now = i == now end
    local msg = { action = 'show', title = Config.Name, progress = ('%d/%d'):format(now - 1, #steps), steps = steps,
        left = math.max(0, math.floor((LeftAt - GetGameTimer()) / 1000)), footer = ((S.stage or 0) < 3 and S.lives) and ('크루 %d명 · 목숨 %s · F5 포기'):format(S.crew or 1, S.lives > 0 and string.rep('♥', S.lives) or '없음') or ('크루 %d명 · F5 작전 포기'):format(S.crew or 1) }
    local key = json.encode(steps) .. msg.footer
    if key ~= lastPanel or GetGameTimer() - panelAt > 10000 then
        lastPanel, panelAt = key, GetGameTimer()
        SendNUIMessage(msg)
    end
end

-- 바라보는 방향 안에 점이 있는지 (각도, 도)
local function lookAngle(target)
    local cp = GetFinalRenderedCamCoord()
    local r = GetFinalRenderedCamRot(2)
    local rx, rz = math.rad(r.x), math.rad(r.z)
    local f = vector3(-math.sin(rz) * math.cos(rx), math.cos(rz) * math.cos(rx), math.sin(rx))
    local d = target - cp
    local len = #d
    if len < 0.01 then return 0.0 end
    local dot = (f.x * d.x + f.y * d.y + f.z * d.z) / len
    return math.deg(math.acos(math.max(-1.0, math.min(1.0, dot))))
end

CreateThread(function()
    while true do
        local sleep = 1000
        if S then
            sleep = 0
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)
            panel()

            -- 따로 세션: 수색 구역 안에 들어가면 크루만 있는 세션으로 (서버가 옮겨요)
            if S.area and (S.stage or 0) < 2 then
                local inside = #(vector2(pos.x, pos.y) - vector2(S.area.x, S.area.y)) < (S.area.r or 260.0)
                if inside ~= ZoneIn or GetGameTimer() > ZoneAt then
                    if inside ~= ZoneIn then
                        ZoneIn = inside
                        TriggerServerEvent('bnd_smuggle:server:zone', S.id, inside)
                    end
                    ZoneAt = GetGameTimer() + 5000
                    if inside then TriggerServerEvent('bnd_smuggle:server:zone', S.id, true) end   -- 차에서 내리기 전 실패했어도 다시
                end
            end

            if S.stage == 0 then
                -- 밑작업: 화물선 가까이에서 배를 바라보고 있으면 확인
                local c = vector3(Config.Ship.center.x, Config.Ship.center.y, Config.Ship.center.z)
                local flat = #(vector2(pos.x, pos.y) - vector2(c.x, c.y))
                local K = Config.Scout
                if flat <= K.seeDistance and lookAngle(c) <= K.seeAngle then
                    ScoutT = (ScoutT or 0) + GetFrameTime()
                    ScoutPct = math.min(100, math.floor(ScoutT / K.seeSeconds * 100))
                    if ScoutT >= K.seeSeconds and not ScoutSent then
                        ScoutSent = true
                        TriggerServerEvent('bnd_smuggle:server:scouted', S.id)
                        SetTimeout(5000, function() ScoutSent = false end)
                    end
                else
                    ScoutT = math.max(0, (ScoutT or 0) - GetFrameTime() * 0.5)
                    ScoutPct = math.floor((ScoutT or 0) / K.seeSeconds * 100)
                end
            elseif S.stage == 1 then
                -- 도착 알리기 (갑판 준비)
                local c = Config.Ship.center
                if not S.spots and not Arrived and #(pos - vector3(c.x, c.y, c.z)) < Config.Ship.arriveRadius then
                    Arrived = true
                    TriggerServerEvent('bnd_smuggle:server:arrived')
                    SetTimeout(20000, function() if S and not S.spots then Arrived = false end end)   -- 준비가 안 되면 다시
                end
                -- 가장 가까운 상자
                if S.spots and not Searching then
                    local done = {}
                    for _, i in ipairs(S.searched or {}) do done[i] = true end
                    for i, p in ipairs(S.spots) do
                        if not done[i] then
                            local d = #(pos - vector3(p.x, p.y, p.z))
                            if d < 25.0 then
                                DrawMarker(2, p.x, p.y, p.z + 1.4, 0, 0, 0, 180.0, 0, 0, 0.25, 0.25, 0.25, 255, 200, 60, 180, true, true, 2, false, nil, nil, false)
                            end
                            if d < 2.0 then
                                draw3D(p.x, p.y, p.z + 1.0, '[E] 화물 상자 뒤지기')
                                if IsControlJustReleased(0, 38) and not IsPedInAnyVehicle(ped, false) then
                                    TriggerServerEvent('bnd_smuggle:server:startSearch', i)
                                end
                            end
                        end
                    end
                end
            elseif S.stage == 2 then
                local van = (S.van and NetworkDoesNetworkIdExist(S.van)) and NetToVeh(S.van) or 0
                InVan = van ~= 0 and GetVehiclePedIsIn(ped, false) == van
                NearDrop = InVan and S.drop and #(pos - vector3(S.drop.x, S.drop.y, S.drop.z)) < Config.DeliverRadius * 2
                if van ~= 0 and DoesEntityExist(van) then
                    if (IsEntityDead(van) or GetVehicleEngineHealth(van) <= -3900.0) and not VanReported then
                        VanReported = true
                        TriggerServerEvent('bnd_smuggle:server:vanLost', S.id)
                    end
                    if S.van and not Blips.van then
                        local b = AddBlipForEntity(van)
                        SetBlipSprite(b, 67) SetBlipColour(b, 2)
                        BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName('운반 차량') EndTextCommandSetBlipName(b)
                        Blips.van = b
                    end
                end
                local dp = S.drop
                if dp then
                    local d = #(pos - vector3(dp.x, dp.y, dp.z))
                    if d < 60.0 then
                        DrawMarker(1, dp.x, dp.y, dp.z - 1.0, 0, 0, 0, 0, 0, 0, Config.DeliverRadius * 2, Config.DeliverRadius * 2, 1.0, 255, 60, 60, 90, false, false, 2, false, nil, nil, false)
                    end
                    if d < Config.DeliverRadius and van ~= 0 and GetVehiclePedIsIn(ped, false) == van then
                        draw3D(dp.x, dp.y, dp.z + 1.0, '[E] 밴 반납하고 돈 받기')
                        if IsControlJustReleased(0, 38) then
                            TriggerServerEvent('bnd_smuggle:server:deliver', S.id)
                            Wait(1500)
                        end
                    end
                end
            end
        end
        Wait(sleep)
    end
end)

-- 관리자: 저장한 자리 보기 (60초) · 노랑 = 화물 상자, 빨강 = 경비, 초록 = 목표 지점
RegisterNetEvent('bnd_smuggle:client:showPoints', function(pts)
    local untilT = GetGameTimer() + 60000
    ShowUntil = untilT
    CreateThread(function()
        while GetGameTimer() < untilT and ShowUntil == untilT do
            local function mark(list, r, g, b, label)
                for i, p in ipairs(list or {}) do
                    local z = (p.z or 0) + (label == '목표' and -1.0 or 0.0)
                    DrawMarker(1, p.x, p.y, z, 0, 0, 0, 0, 0, 0, 0.8, 0.8, 0.6, r, g, b, 150, false, false, 2, false, nil, nil, false)
                    draw3D(p.x, p.y, z + 1.2, ('%s %d'):format(label, i))
                end
            end
            mark(pts.crates, 255, 200, 60, '상자')
            mark(pts.guards, 255, 60, 60, '경비')
            mark(pts.drops, 60, 220, 120, '목표')
            Wait(0)
        end
    end)
end)

AddEventHandler('onResourceStop', function(r)
    if r == GetCurrentResourceName() then cleanup() end
end)

CreateThread(function()
    Wait(2000)
    TriggerServerEvent('bnd_smuggle:server:sync')
end)
