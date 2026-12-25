-- 습격 T3 (은행) · T4 (군사기지) 게임 쪽: 지도 표시 · 초록 원 · [E] · 경비 · 진행표 (heist_server.lua 와 짝)
local QBCore = exports['qb-core']:GetCoreObject()
local HP = nil                -- 자리 (서버가 보내요)
local S = nil                 -- 내 습격 상태
local hid = nil
local Busy, Show = false, false
local Blip = nil
local Guards, Boxes = {}, {}
local shown = nil
local LeftAt, BoxAt, ZoneAt = 0, 0, 0
local Game, GameId = nil, 0   -- 지금 하는 미니게임 { id, done }
local Hacked = false          -- 내가 방금 해킹했는지 (금고 문 장면)

function HeistInRun() return hid ~= nil end   -- client.lua 의 exports Active (F5) 가 같이 봐요

local function v3(p) return vector3(p.x + 0.0, p.y + 0.0, p.z + 0.0) end
local function me() return tostring(GetPlayerServerId(PlayerId())) end
local function prompt(t)
    if shown == t then return end
    if t then exports['qb-core']:DrawText(t, 'left') else exports['qb-core']:HideText() end
    shown = t
end
local function ring(p, r, cr, cg, cb)
    DrawMarker(1, p.x, p.y, p.z - 1.0, 0, 0, 0, 0, 0, 0, r * 2.0, r * 2.0, 0.8, cr, cg, cb, 110, false, false, 2, false, nil, nil, false)
    DrawMarker(2, p.x, p.y, p.z + 0.9, 0, 0, 0, 180.0, 0, 0, 0.45, 0.45, 0.45, cr, cg, cb, 210, true, true, 2, false, nil, nil, false)
end
local function loadFirst(list)
    for _, m in ipairs(list or {}) do
        local h = GetHashKey(m)
        if IsModelInCdimage(h) then
            RequestModel(h)
            local t = GetGameTimer() + 4000
            while not HasModelLoaded(h) and GetGameTimer() < t do Wait(20) end
            if HasModelLoaded(h) then return h end
        end
    end
end

-- 걸어서 들어가는 건물 (Config.Heists[..].walkIn): 가운데에서 떨어진 거리
local function zoneDist(W, c)
    if math.abs(c.z - W.z) > (W.height or 25.0) then return 9999.0 end
    return #(vector2(c.x, c.y) - vector2(W.x, W.y))
end
local function clearBoxes() for i, o in pairs(Boxes) do if DoesEntityExist(o) then DeleteEntity(o) end Boxes[i] = nil end end
local function cleanup()
    if Game then SendNUIMessage({ action = 'gameStop' }) end
    hid, S, Busy, Hacked = nil, nil, false, false
    if Blip and DoesBlipExist(Blip) then RemoveBlip(Blip) end
    Blip = nil
    for _, ped in ipairs(Guards) do if DoesEntityExist(ped) and NetworkHasControlOfEntity(ped) then DeleteEntity(ped) end end
    Guards = {}
    clearBoxes()
    prompt(nil)
    SendNUIMessage({ action = 'hide' })
end

RegisterNetEvent('bnd_raid:h:points', function(p) HP = p end)
CreateThread(function() Wait(2000) TriggerServerEvent('bnd_raid:h:sync') end)

RegisterNetEvent('bnd_raid:h:brief', function(id)
    hid = id
    local p = HP and HP[id] and HP[id].street
    if Blip and DoesBlipExist(Blip) then RemoveBlip(Blip) end
    if p then
        Blip = AddBlipForCoord(p.x, p.y, p.z)
        SetBlipSprite(Blip, id == 'op_military' and 432 or 500) SetBlipColour(Blip, 1) SetBlipScale(Blip, 1.0)
        SetBlipRoute(Blip, true) SetBlipRouteColour(Blip, 1)
        BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(Config.Heists[id].name) EndTextCommandSetBlipName(Blip)
    end
end)
RegisterNetEvent('bnd_raid:h:state', function(s)
    S = s
    hid = s and s.hid or hid
    if s and s.left then LeftAt = GetGameTimer() + s.left * 1000 end
    if s and s.stage == 3 and Blip then RemoveBlip(Blip) Blip = nil end
end)
RegisterNetEvent('bnd_raid:h:ended', function() cleanup() end)

-- 순간이동 뒤 땅에 맞추기 (추정 높이라서)
RegisterNetEvent('bnd_raid:h:snap', function()
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    local t = GetGameTimer() + 5000
    while GetGameTimer() < t do
        RequestCollisionAtCoord(c.x, c.y, c.z)
        if HasCollisionLoadedAroundEntity(ped) then break end
        Wait(100)
    end
    local ok, gz = GetGroundZFor_3dCoord(c.x, c.y, c.z + 3.0, false)
    if ok and math.abs(gz - c.z) < 6.0 then SetEntityCoordsNoOffset(ped, c.x, c.y, gz + 0.05, false, false, false) end
end)

--------------------------------------------------------------------------------
-- 경비 (처음 잠입한 크루원 게임이 만들어요 · 크루 인스턴스 안에서만)
--------------------------------------------------------------------------------
-- 증원: 은행 문 밖에서 나와 문을 열고 크루가 있는 곳까지 찾아가요
local function nearestCrew(from)
    local best, bd = nil, 150.0
    for k in pairs((S and S.inside) or {}) do
        local pl = GetPlayerFromServerId(tonumber(k))
        local p = pl ~= -1 and GetPlayerPed(pl) or 0
        if p ~= 0 and not IsPedDeadOrDying(p, true) then
            local d = #(GetEntityCoords(p) - from)
            if d < bd then best, bd = p, d end
        end
    end
    return best, bd
end
local function hunt(ped, speed)      -- 보이면 싸우고, 안 보이면 길을 따라 다가가요
    local lost, goal = 0, nil
    while DoesEntityExist(ped) and not IsPedDeadOrDying(ped, true) and S and S.stage == 2 do
        if NetworkHasControlOfEntity(ped) then
            local c = GetEntityCoords(ped)
            local t, d = nearestCrew(c)
            if t then
                if d < 30.0 and HasEntityClearLosToEntity(ped, t, 17) then
                    lost = 0
                    if goal or not IsPedInCombat(ped, t) then goal = nil TaskCombatPed(ped, t, 0, 16) end
                else
                    lost = lost + 1
                    local tc = GetEntityCoords(t)
                    if lost >= 3 and (not goal or #(goal - tc) > 4.0 or IsPedStill(ped)) then
                        goal = tc
                        ClearPedTasks(ped)
                        TaskFollowNavMeshToCoord(ped, tc.x, tc.y, tc.z, speed, -1, 1.5, 0, 0.0)
                    end
                end
            end
        end
        Wait(1000)
    end
end
RegisterNetEvent('bnd_raid:h:reinforce', function(p)
    local h = hid and Config.Heists[hid]
    local R = h and h.reinforce
    if not R or not p then return end
    local runId, G = S and S.id, h.guard or {}
    Wait(math.floor((R.delay or 4) * 1000))
    local _, group = AddRelationshipGroup('BND_HEIST_GUARDS')
    SetRelationshipBetweenGroups(5, group, GetHashKey('PLAYER'))
    SetRelationshipBetweenGroups(5, GetHashKey('PLAYER'), group)
    SetRelationshipBetweenGroups(0, group, group)
    local n, face = 0, math.rad(p.w or 0.0)
    while n < R.max and S and S.id == runId and S.stage == 2 do
        if #(GetEntityCoords(PlayerPedId()) - v3(p)) > 130.0 then break end      -- 이미 은행을 떠났으면 그만
        local nets = {}
        for b = 1, math.min(R.batch or 2, R.max - n) do
            n = n + 1
            local m = loadFirst({ R.models[((n - 1) % #R.models) + 1] })
            if m then
                local off = (b - ((R.batch or 2) + 1) / 2) * 1.4      -- 옆으로 나란히
                local x, y = p.x + math.cos(face) * off, p.y + math.sin(face) * off
                local ok, gz = GetGroundZFor_3dCoord(x + 0.0, y + 0.0, p.z + 1.0, false)
                local z = ok and math.abs(gz - (p.z - 1.0)) < 3.0 and gz or p.z - 1.0
                local ped = CreatePed(4, m, x + 0.0, y + 0.0, z, ((p.w or 0.0) + 180.0) % 360.0, true, true)
                local w = GetHashKey(R.weapons[((n - 1) % #R.weapons) + 1])
                SetEntityAsMissionEntity(ped, true, true)
                SetPedRelationshipGroupHash(ped, group)
                SetPedMaxHealth(ped, G.health or 200) SetEntityHealth(ped, G.health or 200)
                SetPedArmour(ped, G.armor or 50) SetPedAccuracy(ped, G.accuracy or 30)
                SetPedCombatAttributes(ped, 46, true) SetPedCombatAttributes(ped, 5, true)
                SetPedCombatMovement(ped, 2)
                SetPedCombatAbility(ped, math.floor(G.ability or 2))
                SetPedFleeAttributes(ped, 0, false)
                SetPedDropsWeaponsWhenDead(ped, false)
                SetPedSeeingRange(ped, G.sight or 45.0) SetPedHearingRange(ped, G.sight or 45.0)
                Entity(ped).state:set('bnd_npcDmg', G.damage or 1.0, true)
                GiveWeaponToPed(ped, w, 250, false, true)
                SetCurrentPedWeapon(ped, w, true)
                SetModelAsNoLongerNeeded(m)
                Guards[#Guards + 1] = ped
                nets[#nets + 1] = NetworkGetNetworkIdFromEntity(ped)
                CreateThread(function() hunt(ped, (R.speed or 1.6) + 0.0) end)
            end
        end
        if #nets > 0 then TriggerServerEvent('bnd_raid:h:guardNets', nets) end
        Wait(math.floor((R.every or 8) * 1000))
    end
end)

RegisterNetEvent('bnd_raid:h:spawnGuards', function(id, list)
    local h = Config.Heists[id]
    if not h then return end
    Wait(2500)
    local _, group = AddRelationshipGroup('BND_HEIST_GUARDS')
    SetRelationshipBetweenGroups(5, group, GetHashKey('PLAYER'))
    SetRelationshipBetweenGroups(5, GetHashKey('PLAYER'), group)
    SetRelationshipBetweenGroups(0, group, group)
    local nets, G = {}, h.guard or {}
    for i, g in ipairs(list) do
        local model = h.guardModels[((i - 1) % #h.guardModels) + 1]
        local weapon = h.guardWeapons[((i - 1) % #h.guardWeapons) + 1]
        local mh = GetHashKey(model)
        RequestModel(mh)
        local t = GetGameTimer() + 4000
        while not HasModelLoaded(mh) and GetGameTimer() < t do Wait(20) end
        if HasModelLoaded(mh) then
            RequestCollisionAtCoord(g.x, g.y, g.z)
            local z = g.z - 1.0
            local ok, gz = GetGroundZFor_3dCoord(g.x + 0.0, g.y + 0.0, g.z + 2.0, false)
            if ok and math.abs(gz - z) < 4.0 then z = gz end
            local ped = CreatePed(4, mh, g.x + 0.0, g.y + 0.0, z, (g.w or 0.0) + 0.0, true, true)
            SetEntityAsMissionEntity(ped, true, true)
            SetPedRelationshipGroupHash(ped, group)
            SetPedMaxHealth(ped, G.health or 200) SetEntityHealth(ped, G.health or 200)
            SetPedArmour(ped, G.armor or 50)
            SetPedAccuracy(ped, G.accuracy or 30)
            SetPedCombatAttributes(ped, 46, true) SetPedCombatAttributes(ped, 5, true)
            SetPedFleeAttributes(ped, 0, false)
            SetPedDropsWeaponsWhenDead(ped, false)
            SetPedSeeingRange(ped, G.sight or 45.0) SetPedHearingRange(ped, G.sight or 45.0)
            SetPedCombatAbility(ped, math.floor(G.ability or 2))
            Entity(ped).state:set('bnd_npcDmg', G.damage or 1.0, true)
            GiveWeaponToPed(ped, GetHashKey(weapon), 250, false, true)
            SetCurrentPedWeapon(ped, GetHashKey(weapon), true)
            if h.walkIn then      -- 밖에서 만들면 건물 바닥이 아직 없어서 떨어질 수 있어요 → 바닥이 생길 때까지 고정
                FreezeEntityPosition(ped, true)
                CreateThread(function()
                    local limit = GetGameTimer() + 120000
                    while DoesEntityExist(ped) and GetGameTimer() < limit do
                        local close = GetInteriorFromEntity(PlayerPedId()) ~= 0
                        if not close then
                            local c = GetEntityCoords(ped)
                            for _, p in ipairs(GetActivePlayers()) do if #(GetEntityCoords(GetPlayerPed(p)) - c) < 15.0 then close = true end end
                        end
                        if close and HasCollisionLoadedAroundEntity(ped) then break end
                        Wait(200)
                    end
                    local t = GetGameTimer() + 3000
                    while DoesEntityExist(ped) and not NetworkHasControlOfEntity(ped) and GetGameTimer() < t do NetworkRequestControlOfEntity(ped) Wait(50) end
                    if DoesEntityExist(ped) then FreezeEntityPosition(ped, false) end
                end)
            end
            TaskGuardCurrentPosition(ped, 10.0, 10.0, true)
            SetModelAsNoLongerNeeded(mh)
            Guards[#Guards + 1] = ped
            nets[#nets + 1] = NetworkGetNetworkIdFromEntity(ped)
        end
    end
    TriggerServerEvent('bnd_raid:h:guardNets', nets)
end)

--------------------------------------------------------------------------------
-- 진행 (서버가 시간을 다시 확인해요)
--------------------------------------------------------------------------------
-- 미니게임 (html/games.js): 끝나면 done(성공)
local function playGame(msg, done)
    GameId = GameId + 1
    local g = { id = GameId, done = done }
    Game = g
    msg.id = g.id
    SendNUIMessage(msg)
    SetNuiFocus(true, true)
    CreateThread(function()      -- 쓰러지거나 습격이 끝나면 닫아요
        while Game == g do
            local m = (QBCore.Functions.GetPlayerData() or {}).metadata or {}
            if not hid or m.isdead or m.inlaststand or m.ishandcuffed or IsEntityDead(PlayerPedId()) or (g.lock and S and S.unlocked) then SendNUIMessage({ action = 'gameStop' }) end
            Wait(300)
        end
    end)
    return g
end
RegisterNUICallback('heistGame', function(d, cb)
    cb('ok')
    local g = Game
    if not g or tonumber(d.id) ~= g.id then return end
    Game = nil
    SetNuiFocus(false, false)
    g.done(d.ok == true)
end)
local function playAnim(dict, name)
    RequestAnimDict(dict)
    local t = GetGameTimer() + 2000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < t do Wait(20) end
    if HasAnimDictLoaded(dict) then TaskPlayAnim(PlayerPedId(), dict, name, 4.0, 4.0, -1, 1, 0, false, false, false) end
end
local function pickDoor(id)
    local c = Config.Heists[hid].pickDoors
    Busy = true
    prompt(nil)
    playAnim('veh@break_in@0h@p_m_one@', 'low_force_entry_ds')
    playGame({ action = 'lockpick', steps = c.steps, dist = c.dist }, function(ok)
        Busy = false
        ClearPedTasks(PlayerPedId())
        if ok then TriggerServerEvent('bnd_raid:h:door', id) else QBCore.Functions.Notify('자물쇠 따기를 그만뒀어요.', 'error') end
    end)
end

RegisterNetEvent('bnd_raid:h:progress', function(kind, idx, seconds, label)
    if Busy then return end
    local T = kind == 'lock' and hid and Config.Heists[hid].lock.typing
    if T then
        Busy = true
        prompt(nil)
        playAnim('anim@heists@prison_heiststation@cop_reactions', 'cop_b_idle')
        playGame({ action = 'typing', words = T.words, lives = T.lives, seconds = T.seconds, fall = T.fall, every = T.every, name = Config.Heists[hid].short .. ' 금고' }, function(ok)
            Busy = false
            ClearPedTasks(PlayerPedId())
            if ok then
                Hacked = true
                TriggerServerEvent('bnd_raid:h:finish', 'lock')
            elseif not (S and S.unlocked) then
                QBCore.Functions.Notify('해킹에 실패했어요. 다시 해 보세요.', 'error')
            end
        end).lock = true
        return
    end
    Busy = true
    prompt(nil)
    local anim = kind == 'lock' and { animDict = 'anim@heists@prison_heiststation@cop_reactions', anim = 'cop_b_idle', flags = 1 }
        or { animDict = 'anim@heists@ornate_bank@grab_cash', anim = 'grab', flags = 1 }
    QBCore.Functions.Progressbar('bnd_heist', kind == 'lock' and ((label or '잠금 여는 중') .. '...') or '터는 중...', seconds * 1000, false, true,
        { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true }, anim, {}, {},
        function() Busy = false ClearPedTasks(PlayerPedId()) TriggerServerEvent('bnd_raid:h:finish', kind, idx) end,
        function() Busy = false ClearPedTasks(PlayerPedId()) QBCore.Functions.Notify('그만뒀어요.', 'error') end)
end)

-- 금고 문 · 안쪽 잠긴 문: 내 화면에서만 열어요 (크루 인스턴스 안 · 크루 모두 같은 상태를 받아요)
local Vault = nil          -- { at = 열리기 시작한 때 (nil = 처음부터 열려 있음) }
local OpenDoors = {}       -- [문 번호] = true (qb-doorlock)
local function vaultObj(v) return GetClosestObjectOfType(v.x + 0.0, v.y + 0.0, v.z + 0.0, 6.0, GetHashKey(v.model), false, false, false) end
local function vaultHeading(v)
    local k = Vault.at and math.min(1.0, math.max(0.0, (GetGameTimer() - Vault.at - 900) / ((v.seconds or 7.0) * 1000 - 900))) or 1.0
    k = k * k * (3.0 - 2.0 * k)      -- 천천히 시작해서 천천히 멈춰요
    return v.closed + (v.open - v.closed) * k, k < 1.0
end
-- 해킹한 사람에게 문 열리는 장면 (맞으면 바로 끝나요)
local function vaultScene(v)
    CreateThread(function()
        local ped = PlayerPedId()
        local c, hp = GetEntityCoords(ped), GetEntityHealth(ped)
        local d = vector3(v.x, v.y, v.z) - c
        local n = #d
        if n > 15.0 or n < 0.5 then return end
        local cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
        SetCamCoord(cam, c.x + d.x / n * 0.6, c.y + d.y / n * 0.6, c.z + 0.75)
        PointCamAtCoord(cam, v.x, v.y, v.z)
        SetCamFov(cam, 60.0)
        ShakeCam(cam, 'ROAD_VIBRATION_SHAKE', 0.4)
        RenderScriptCams(true, true, 700, true, true)
        local t = GetGameTimer() + math.floor((v.seconds or 7.0) * 1000) - 500
        while GetGameTimer() < t and GetEntityHealth(ped) >= hp do Wait(50) end
        RenderScriptCams(false, true, 600, true, true)
        Wait(650)
        DestroyCam(cam, false)
    end)
end
local function closeAll()
    if next(OpenDoors) then
        for id in pairs(OpenDoors) do pcall(function() exports['qb-doorlock']:LocalOpen(id, false) end) end
        OpenDoors = {}
    end
    if Vault then
        Vault = nil
        LocalPlayer.state:set('bndVault', false, false)
        for _, h in pairs(Config.Heists) do
            if h.vault then
                local obj = vaultObj(h.vault)
                if obj ~= 0 then SetEntityHeading(obj, h.vault.closed + 0.0) end
            end
        end
    end
end
CreateThread(function()
    local wasLocked, doorAt = false, 0
    while true do
        local sleep = 500
        local h = hid and Config.Heists[hid]
        if h and S and S.inside and S.inside[me()] then
            if h.vault then
                if S.unlocked and not Vault then
                    Vault = { at = wasLocked and GetGameTimer() or nil }
                    LocalPlayer.state:set('bndVault', true, false)     -- qb-bankrobbery 가 문을 다시 닫지 않게
                    local far = #(GetEntityCoords(PlayerPedId()) - vector3(h.vault.x, h.vault.y, h.vault.z))
                    if Vault.at and far < 45.0 then
                        SendNUIMessage({ action = 'vault', seconds = h.vault.seconds or 7.0, volume = math.max(0.05, 0.6 * (1.0 - far / 45.0)) })
                        if Hacked and h.vault.camera ~= false then vaultScene(h.vault) end
                    end
                    Hacked = false
                end
                wasLocked = not S.unlocked
                if Vault then
                    local want, moving = vaultHeading(h.vault)
                    if moving then sleep = 0 else sleep = 200 end
                    local obj = vaultObj(h.vault)
                    if obj ~= 0 and math.abs((GetEntityHeading(obj) - want + 180.0) % 360.0 - 180.0) > 0.05 then
                        FreezeEntityPosition(obj, true)
                        SetEntityHeading(obj, want)
                    end
                end
            end
            if h.pickDoors and GetGameTimer() > doorAt then      -- 멀어졌다 오면 다시 잠길 수 있어서 계속 맞춰요
                doorAt = GetGameTimer() + 500
                for _, id in ipairs(S.doors or {}) do
                    OpenDoors[id] = true
                    pcall(function() exports['qb-doorlock']:LocalOpen(id, true) end)
                end
            end
        else
            wasLocked = false
            -- 걸어서 들어가는 건물은 추격전이 시작돼도 안에 있는 크루가 갇히지 않게, 건물 밖으로 나갈 때까지 열어 둬요
            local stay = false
            if Vault or next(OpenDoors) then
                local c = GetEntityCoords(PlayerPedId())
                for _, x in pairs(Config.Heists) do
                    if x.walkIn and zoneDist(x.walkIn, c) < x.walkIn.enter then
                        stay = true
                        if x.vault and Vault then
                            local obj = vaultObj(x.vault)
                            if obj ~= 0 then SetEntityHeading(obj, x.vault.open + 0.0) end
                        end
                    end
                end
            end
            if stay then for id in pairs(OpenDoors) do pcall(function() exports['qb-doorlock']:LocalOpen(id, true) end) end
            else closeAll() end
        end
        Wait(sleep)
    end
end)

-- 털 자리 상자 · 트롤리 (안 털린 곳만 · 내 화면에만)
local function syncBoxes()
    local P = HP[hid]
    for i, p in ipairs(P.loot or {}) do
        local want = not (S.taken and S.taken[tostring(i)]) and (not p.main or S.unlocked or hid == 'op_military')
        if want and not Boxes[i] then
            local h = loadFirst(hid == 'op_military' and Config.HeistCrateModels or Config.HeistBoxModels)
            if h then
                local z = p.z - 1.0
                local ok, gz = GetGroundZFor_3dCoord(p.x + 0.0, p.y + 0.0, p.z + 0.5, false)
                if ok and math.abs(gz - z) < 2.0 then z = gz end
                local o = CreateObject(h, p.x + 0.0, p.y + 0.0, z, false, false, false)
                SetEntityHeading(o, (p.w or 0.0) + 0.0)
                FreezeEntityPosition(o, true)
                SetModelAsNoLongerNeeded(h)
                Boxes[i] = o
            end
        elseif not want and Boxes[i] then
            if DoesEntityExist(Boxes[i]) then DeleteEntity(Boxes[i]) end
            Boxes[i] = nil
        end
    end
end

--------------------------------------------------------------------------------
-- 돈주머니 운송 (Config.Heists[..].delivery): 손에 들기 · 내려놓기 · 트럭에 싣기 · 운송
--------------------------------------------------------------------------------
local BagProps, GroundProps = {}, {}     -- [서버 번호] · [주머니 번호] = 내 화면 물건
local VanBlip, DropBlip = nil, nil
local function delObj(o) if o and DoesEntityExist(o) then DeleteEntity(o) end end
local function delBlip(b) if b and DoesBlipExist(b) then RemoveBlip(b) end end
local function vanEnt()
    local net = S and S.vanNet
    local v = net and NetworkDoesNetworkIdExist(net) and NetworkGetEntityFromNetworkId(net) or 0
    return v ~= 0 and DoesEntityExist(v) and v or nil
end
local function vanBack(v)      -- 트럭 뒤 (짐칸 문 앞)
    local lo = GetModelDimensions(GetEntityModel(v))
    return GetOffsetFromEntityInWorldCoords(v, 0.0, lo.y - 0.7, 0.0)
end
local function holding() return S and S.stage == 2 and S.held and S.held[me()] or false end
local function clearBags()
    for k, o in pairs(BagProps) do delObj(o) BagProps[k] = nil end
    for k, o in pairs(GroundProps) do delObj(o) GroundProps[k] = nil end
    delBlip(VanBlip) delBlip(DropBlip)
    VanBlip, DropBlip = nil, nil
end

RegisterNetEvent('bnd_raid:h:carProps', function(net, props)      -- 다시 만든 내 차에 튜닝 · 색 · 상태 입히기
    local t = GetGameTimer() + 15000
    while GetGameTimer() < t do
        local v = NetworkDoesNetworkIdExist(net) and NetworkGetEntityFromNetworkId(net) or 0
        if v ~= 0 and DoesEntityExist(v) then
            if NetworkHasControlOfEntity(v) then
                QBCore.Functions.SetVehicleProperties(v, props)
                SetVehicleOnGroundProperly(v)
                return
            end
            NetworkRequestControlOfEntity(v)
        end
        Wait(100)
    end
end)

RegisterNetEvent('bnd_raid:h:vanSpot', function(st)      -- 은행 앞에서 가장 가까운 도로
    local ok, n, h = GetClosestVehicleNodeWithHeading(st.x + 0.0, st.y + 0.0, st.z + 0.0, 1, 3.0, 0)
    TriggerServerEvent('bnd_raid:h:vanSpot', ok and { x = n.x, y = n.y, z = n.z, w = h } or {})
end)

CreateThread(function()      -- 주머니 물건 · 지도 표시
    while true do
        local h = hid and Config.Heists[hid]
        if h and h.delivery and S and S.stage == 2 and S.inside and S.inside[me()] then
            local D = h.delivery
            for k in pairs(S.held or {}) do      -- 크루가 든 주머니 (크루 모두에게 보여요)
                local pl = GetPlayerFromServerId(tonumber(k))
                local ped = pl ~= -1 and GetPlayerPed(pl) or 0
                if ped ~= 0 and (not BagProps[k] or not DoesEntityExist(BagProps[k]) or not IsEntityAttachedToEntity(BagProps[k], ped)) then
                    delObj(BagProps[k])
                    local m = loadFirst({ D.bag, 'prop_cs_heist_bag_02' })
                    if m then
                        local c, p, o = GetEntityCoords(ped), D.hand.pos, D.hand.rot
                        local obj = CreateObject(m, c.x, c.y, c.z, false, false, false)
                        local _, top = GetModelDimensions(m)
                        SetEntityCollision(obj, false, false)
                        AttachEntityToEntity(obj, ped, GetPedBoneIndex(ped, D.hand.bone), 0.05 + top.z + p.x, p.y + 0.0, p.z + 0.0, o.x + 0.0, o.y + 0.0, o.z + 0.0, true, true, false, false, 1, true)
                        BagProps[k] = obj
                    end
                end
            end
            for k, o in pairs(BagProps) do if not (S.held or {})[k] then delObj(o) BagProps[k] = nil end end
            local want = {}
            for _, b in ipairs(S.ground or {}) do
                want[b.id] = true
                if not GroundProps[b.id] or not DoesEntityExist(GroundProps[b.id]) then
                    local m = loadFirst({ D.bag, 'prop_cs_heist_bag_02' })
                    if m then
                        local obj = CreateObject(m, b.x, b.y, b.z - 0.9, false, false, false)
                        PlaceObjectOnGroundProperly(obj)
                        FreezeEntityPosition(obj, true)
                        SetEntityCollision(obj, false, false)
                        GroundProps[b.id] = obj
                    end
                end
            end
            for k, o in pairs(GroundProps) do if not want[k] then delObj(o) GroundProps[k] = nil end end
            -- 트럭 · 목표 지점 표시
            local v = vanEnt()
            local ped = PlayerPedId()
            local inVan = v and GetVehiclePedIsIn(ped, false) == v
            if S.unlocked and Blip then RemoveBlip(Blip) Blip = nil end
            if v and not inVan then
                if not VanBlip or not DoesBlipExist(VanBlip) then
                    VanBlip = AddBlipForEntity(v)
                    SetBlipSprite(VanBlip, 67) SetBlipColour(VanBlip, 5) SetBlipScale(VanBlip, 0.95)
                    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName('은행 수송 트럭') EndTextCommandSetBlipName(VanBlip)
                end
            else delBlip(VanBlip) VanBlip = nil end
            if inVan and (S.vanBags or 0) >= (S.mainTotal or 1) and HP and HP[hid].dropoff then
                if not DropBlip or not DoesBlipExist(DropBlip) then
                    local d = HP[hid].dropoff
                    DropBlip = AddBlipForCoord(d.x + 0.0, d.y + 0.0, d.z + 0.0)
                    SetBlipSprite(DropBlip, 1) SetBlipColour(DropBlip, 5)
                    SetBlipRoute(DropBlip, true) SetBlipRouteColour(DropBlip, 5)
                    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName('돈 운송 목표 지점') EndTextCommandSetBlipName(DropBlip)
                end
            else delBlip(DropBlip) DropBlip = nil end
            -- 짐칸 문: 싣는 동안 열려 있고 운전자가 타면 닫혀요
            if v and NetworkHasControlOfEntity(v) then
                local open = GetVehicleDoorAngleRatio(v, 2) > 0.1
                local driver = not IsVehicleSeatFree(v, -1)
                if driver and open then SetVehicleDoorShut(v, 2, false) SetVehicleDoorShut(v, 3, false)
                elseif not driver and not open then SetVehicleDoorOpen(v, 2, false, false) SetVehicleDoorOpen(v, 3, false, false) end
            end
            Wait(300)
        else
            clearBags()
            Wait(700)
        end
    end
end)

CreateThread(function()      -- 들고 있는 동안: 한 손이라 뛸 수 있고 권총만 · 차 타기 막기 · [X] 내려놓기
    local toldAt = 0
    while true do
        if holding() then
            local ped = PlayerPedId()
            local w = GetSelectedPedWeapon(ped)
            if w ~= `WEAPON_UNARMED` and GetWeapontypeGroup(w) ~= `GROUP_PISTOL` then
                SetCurrentPedWeapon(ped, `WEAPON_UNARMED`, true)
                if GetGameTimer() > toldAt then toldAt = GetGameTimer() + 4000 QBCore.Functions.Notify('돈주머니를 든 손으로는 권총만 쓸 수 있어요.', 'error') end
            end
            for _, k in ipairs({ 23, 73 }) do DisableControlAction(0, k, true) end
            if IsDisabledControlJustPressed(0, 73) and not IsNuiFocused() then TriggerServerEvent('bnd_raid:h:bagDrop') Wait(400) end
            Wait(0)
        else
            Wait(200)
        end
    end
end)

-- 경찰 NPC 추격조 (트럭 운전하는 사람 게임이 만들어요 · 크루 세션 안에만 있어요)
local function copTarget(v)      -- 트럭에 탄 크루 → 없으면 가장 가까운 크루
    for seat = -1, 2 do
        local p = GetPedInVehicleSeat(v, seat)
        if p ~= 0 and IsPedAPlayer(p) and not IsPedDeadOrDying(p, true) then return p end
    end
    local best, bd = nil, 300.0
    for _, pl in ipairs(GetActivePlayers()) do
        local p = GetPlayerPed(pl)
        local d = #(GetEntityCoords(p) - GetEntityCoords(v))
        if d < bd and not IsPedDeadOrDying(p, true) then best, bd = p, d end
    end
    return best
end
local function copChase(c, target)
    local onFoot = not IsPedInAnyVehicle(target, false)
    for i, p in ipairs(c.peds) do
        if DoesEntityExist(p) and not IsPedDeadOrDying(p, true) then
            if i == 1 and not onFoot and IsPedInVehicle(p, c.car, false) then
                TaskVehicleChase(p, target)
                SetTaskVehicleChaseBehaviorFlag(p, 1, true)
                SetTaskVehicleChaseIdealPursuitDistance(p, 12.0)
            else TaskCombatPed(p, target, 0, 16) end
        end
    end
    c.target, c.foot = target, onFoot
end
RegisterNetEvent('bnd_raid:h:cops', function(net)
    local K = hid and Config.Heists[hid].delivery and Config.Heists[hid].delivery.cops
    local v = NetworkDoesNetworkIdExist(net) and NetworkGetEntityFromNetworkId(net) or 0
    if not K or v == 0 or not DoesEntityExist(v) then return TriggerServerEvent('bnd_raid:h:copNets', {}) end
    local runId = S and S.id
    local _, group = AddRelationshipGroup('BND_HEIST_COPS')
    SetRelationshipBetweenGroups(5, group, GetHashKey('PLAYER'))
    SetRelationshipBetweenGroups(5, GetHashKey('PLAYER'), group)
    SetRelationshipBetweenGroups(0, group, group)
    local nets, cars = {}, {}
    for k = 1, K.cars do
        local m = loadFirst({ K.models[((k - 1) % #K.models) + 1], 'police' })
        local pos, node, head
        for _, back in ipairs({ 90.0 + k * 15.0, 55.0 + k * 12.0 }) do      -- 트럭 뒤쪽 도로
            local b = GetOffsetFromEntityInWorldCoords(v, 0.0, -back, 0.0)
            local ok, n, h = GetClosestVehicleNodeWithHeading(b.x, b.y, b.z, 1, 3.0, 0)
            if ok and #(n - GetEntityCoords(v)) > 35.0 then node, head = n, h break end
            pos = b
        end
        if not node then
            local ok, z = GetGroundZFor_3dCoord(pos.x, pos.y, pos.z + 50.0, false)
            node, head = vector3(pos.x, pos.y, ok and z or pos.z), GetEntityHeading(v)
        end
        -- 트럭 쪽을 보게 + 차끼리 안 겹치게
        local to = GetEntityCoords(v) - node
        local face = GetHeadingFromVector_2d(to.x, to.y)
        if math.abs((head - face + 180.0) % 360.0 - 180.0) > 90.0 then head = head + 180.0 end
        for _, c in ipairs(cars) do
            if #(GetEntityCoords(c.car) - node) < 6.0 then local r = math.rad(head) node = node - vector3(-math.sin(r), math.cos(r), 0.0) * 8.0 end
        end
        if m then
            local car = CreateVehicle(m, node.x, node.y, node.z + 0.3, head, true, true)
            SetEntityAsMissionEntity(car, true, true)
            SetVehicleOnGroundProperly(car)
            SetVehicleEngineOn(car, true, true, false)
            SetVehicleSiren(car, true)
            SetVehicleDoorsLocked(car, 1)
            local c = { car = car, peds = {} }
            nets[#nets + 1] = NetworkGetNetworkIdFromEntity(car)
            for i = 1, K.crew or 2 do
                local ph = loadFirst({ K.peds[((i + k) % #K.peds) + 1] })
                local p = ph and CreatePedInsideVehicle(car, 6, ph, i - 2, true, true) or 0
                if p ~= 0 then
                    SetEntityAsMissionEntity(p, true, true)
                    SetPedRelationshipGroupHash(p, group)
                    SetPedMaxHealth(p, K.health or 200) SetEntityHealth(p, K.health or 200)
                    SetPedArmour(p, K.armor or 50) SetPedAccuracy(p, K.accuracy or 20)
                    SetPedCombatAbility(p, math.floor(K.ability or 1))
                    SetPedCombatAttributes(p, 46, true) SetPedCombatAttributes(p, 5, true) SetPedCombatAttributes(p, 2, true)
                    SetPedFleeAttributes(p, 0, false)
                    SetPedDropsWeaponsWhenDead(p, false)
                    SetDriverAbility(p, 1.0) SetDriverAggressiveness(p, 0.7)
                    Entity(p).state:set('bnd_npcDmg', K.damage or 0.7, true)
                    local w = GetHashKey(K.weapons[((i - 1) % #K.weapons) + 1])
                    GiveWeaponToPed(p, w, 500, false, true)
                    SetCurrentPedWeapon(p, w, true)
                    c.peds[#c.peds + 1] = p
                    nets[#nets + 1] = NetworkGetNetworkIdFromEntity(p)
                    SetModelAsNoLongerNeeded(ph)
                end
            end
            SetModelAsNoLongerNeeded(m)
            if #c.peds > 0 then copChase(c, copTarget(v) or PlayerPedId()) end
            cars[#cars + 1] = c
        end
    end
    TriggerServerEvent('bnd_raid:h:copNets', nets)
    CreateThread(function()      -- 목표 다시 잡기 · 따돌리면 포기 (치우는 건 서버도 해요)
        while S and S.id == runId and S.stage == 2 and #cars > 0 and DoesEntityExist(v) do
            Wait(2000)
            local t = DoesEntityExist(v) and copTarget(v)
            for i = #cars, 1, -1 do
                local c = cars[i]
                if not DoesEntityExist(c.car) then table.remove(cars, i)
                elseif t then
                    if #(GetEntityCoords(c.car) - GetEntityCoords(v)) > (K.escape or 450.0) then
                        for _, e in ipairs({ c.peds[1], c.peds[2], c.peds[3], c.peds[4], c.car }) do
                            if e and DoesEntityExist(e) then NetworkRequestControlOfEntity(e) SetEntityAsMissionEntity(e, true, true) DeleteEntity(e) end
                        end
                        table.remove(cars, i)
                    elseif t ~= c.target or c.foot ~= not IsPedInAnyVehicle(t, false) then copChase(c, t) end
                end
            end
        end
    end)
end)

-- 목표 지점 주차 칸 (네모): 트럭이 안에 들어오면 초록
local DropZ = nil
local function inDrop(d, Z, c)
    local a, dx, dy = math.rad(d.w or 0.0), c.x - d.x, c.y - d.y
    return math.abs(dx * math.cos(a) + dy * math.sin(a)) <= Z.w / 2 and math.abs(-dx * math.sin(a) + dy * math.cos(a)) <= Z.l / 2 and math.abs(c.z - d.z) < 6.0
end
local function drawDrop(d, Z, ok)
    local found, gz = GetGroundZFor_3dCoord(d.x, d.y, d.z + 2.0, false)
    if found and math.abs(gz - d.z) < 4.0 then DropZ = gz end
    local z, a, P = (DropZ or d.z - 1.0) + 0.06, math.rad(d.w or 0.0), {}
    local cs, sn = math.cos(a), math.sin(a)
    for i, s in ipairs({ { -1, 1 }, { 1, 1 }, { 1, -1 }, { -1, -1 } }) do
        local x, y = s[1] * Z.w / 2, s[2] * Z.l / 2
        P[i] = vector3(d.x + x * cs - y * sn, d.y + x * sn + y * cs, z)
    end
    local r, g, b = 255, 211, 77
    if ok then r, g, b = 61, 220, 132 end
    local function quad(p1, p2, p3, p4, al)      -- 앞뒤 모두 보이게
        DrawPoly(p1.x, p1.y, p1.z, p2.x, p2.y, p2.z, p3.x, p3.y, p3.z, r, g, b, al)
        DrawPoly(p1.x, p1.y, p1.z, p3.x, p3.y, p3.z, p4.x, p4.y, p4.z, r, g, b, al)
        DrawPoly(p3.x, p3.y, p3.z, p2.x, p2.y, p2.z, p1.x, p1.y, p1.z, r, g, b, al)
        DrawPoly(p4.x, p4.y, p4.z, p3.x, p3.y, p3.z, p1.x, p1.y, p1.z, r, g, b, al)
    end
    quad(P[1], P[2], P[3], P[4], 60)
    local up = vector3(0.0, 0.0, 0.6)
    for i = 1, 4 do local q = P[i % 4 + 1] quad(P[i], q, q + up, P[i] + up, 140) end
end

-- 지금 할 수 있는 운송 행동: 글자, 할 일
local function deliveryAct(ped, pos)
    local h = Config.Heists[hid]
    local v = vanEnt()
    if IsPedInAnyVehicle(ped, false) then
        local d, left = HP[hid].dropoff, (S.mainTotal or 0) - (S.vanBags or 0)
        if v and d and GetVehiclePedIsIn(ped, false) == v then
            local driver = GetPedInVehicleSeat(v, -1) == ped
            if left > 0 then return driver and ('돈주머니 %d개가 남았어요 · 모두 실어야 운송할 수 있어요'):format(left) or nil end
            local Z = h.delivery.zone
            if #(pos - v3(d)) < 150.0 then
                local ok = inDrop(d, Z, GetEntityCoords(v))
                drawDrop(d, Z, ok)
                if ok and driver then
                    if GetEntitySpeed(v) < 1.5 then return '[E] 돈 넘기고 운송 끝내기', function() TriggerServerEvent('bnd_raid:h:deliver') end end
                    return '차를 세우세요'
                elseif driver and #(pos - v3(d)) < 40.0 then return '표시된 네모 안에 트럭을 세우세요' end
            end
        end
        return
    end
    if v then
        local b = vanBack(v)
        local near = #(pos - b)
        if holding() then
            if near < 80.0 then DrawMarker(2, b.x, b.y, b.z + 0.6, 0, 0, 0, 180.0, 0, 0, 0.35, 0.35, 0.35, 255, 211, 77, 200, true, true, 2, false, nil, nil, false) end
            if near < 2.2 then return ('[E] 돈주머니 싣기 (%d/%d)'):format(S.vanBags or 0, S.mainTotal or 0), function() TriggerServerEvent('bnd_raid:h:bagLoad') end end
        end
    end
    if holding() then return '[X] 돈주머니 내려놓기 · 트럭 뒤로 가져가서 실으세요' end
    for _, b in ipairs(S.ground or {}) do
        if #(pos - v3(b)) < 25.0 then DrawMarker(2, b.x, b.y, b.z + 0.1, 0, 0, 0, 180.0, 0, 0, 0.26, 0.26, 0.26, 255, 211, 77, 200, true, true, 2, false, nil, nil, false) end
        if #(pos - v3(b)) < 1.8 then return '[E] 돈주머니 들기', function() TriggerServerEvent('bnd_raid:h:bagPick', b.id) end end
    end
end

--------------------------------------------------------------------------------
-- 진행표 (에이전시와 같은 오른쪽 화면)
--------------------------------------------------------------------------------
local last, lastAt = nil, 0
CreateThread(function()
    while true do
        if hid and S and HP then
            local h = Config.Heists[hid]
            local st = S.stage or 1
            local inside = S.inside and S.inside[me()]
            local steps = {
                { label = h.walkIn and '은행으로 들어가기' or st == 1 and '지도의 초록 원에서 잠입하기' or '잠입하기' },
                { label = h.lock.label .. ((h.lock.item or '') ~= '' and (' (%s 필요)'):format(((QBCore.Shared.Items or {})[h.lock.item] or {}).label or h.lock.item) or '') },
                { label = hid == 'op_military' and '무기 상자 털기' or '금고 사물함 털기', sub = ('(%d/%d)'):format(S.mainTaken or 0, S.mainTotal or 0) },
                { label = h.walkIn and '은행 밖으로 빠져나가기' or '들어온 자리로 빠져나가기' },
                { label = ('%d분 동안 장물 지키기 (경찰 따돌리기)'):format(math.floor(h.pursuit / 60)) },
            }
            local now = 1
            if st == 2 then now = not S.unlocked and 2 or ((S.mainTaken or 0) == 0 and 3 or 4) elseif st == 3 then now = 5 end
            if h.delivery then
                local v = vanEnt()
                steps[3] = { label = '돈주머니를 트럭에 싣기', sub = ('(%d/%d)'):format(S.vanBags or 0, S.mainTotal or 0) }
                steps[4] = { label = '트럭 몰고 발전소로 운송하기' }
                if st == 2 and S.unlocked then now = ((S.vanBags or 0) >= (S.mainTotal or 1) and v and GetVehiclePedIsIn(PlayerPedId(), false) == v) and 4 or 3 end
            end
            for i, s in ipairs(steps) do s.done = i < now s.now = i == now end
            local left = math.max(0, math.floor((LeftAt - GetGameTimer()) / 1000))
            local msg = { action = 'show', title = ('T%d · %s'):format(h.tier, h.name), progress = ('%d/5'):format(now - 1), steps = steps,
                left = st >= 2 and left or nil, leftLabel = st == 3 and '추격전 남은 시간' or '남은 작전 시간',
                footer = ('크루 %d명 · 목숨 %s · F5 포기'):format(S.crew or 1, st < 3 and ((S.lives or 0) > 0 and string.rep('♥', S.lives) or '없음') or '-') }
            local key = json.encode(steps) .. st .. tostring(inside)
            if key ~= last or GetGameTimer() - lastAt > 10000 then last, lastAt = key, GetGameTimer() SendNUIMessage(msg) end
            Wait(500)
        else
            if last then SendNUIMessage({ action = 'hide' }) last = nil end
            Wait(1000)
        end
    end
end)

--------------------------------------------------------------------------------
-- 원 · [E]
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local sleep, text, action = 700, nil, nil
        if hid and S and HP and HP[hid] and not Busy then
            local P = HP[hid]
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)
            local inside = S.inside and S.inside[me()]
            local W = Config.Heists[hid].walkIn
            local function at(p, r) return p and #(pos - v3(p)) <= (r or 1.8) end
            if not inside then
                if next(Boxes) then clearBoxes() end
                if W then
                    local d = zoneDist(W, pos)
                    if (S.stage or 1) <= 2 and d < 200.0 then
                        sleep = 200
                        if d <= W.enter then
                            if IsPedInAnyVehicle(ped, false) then text = '차에서 내려서 들어가세요'
                            elseif GetGameTimer() > ZoneAt then ZoneAt = GetGameTimer() + 2000
                                local car = GetVehiclePedIsIn(ped, true)      -- 세워 둔 내 차도 같은 세션으로
                                if car ~= 0 and DoesEntityExist(car) and NetworkGetEntityIsNetworked(car) then
                                    TriggerServerEvent('bnd_raid:h:enter', NetworkGetNetworkIdFromEntity(car), QBCore.Functions.GetVehicleProperties(car))
                                else TriggerServerEvent('bnd_raid:h:enter') end
                            end
                        end
                    end
                elseif (S.stage or 1) <= 2 and #(pos - v3(P.street)) < 150.0 then
                    sleep = 0
                    ring(P.street, 1.6, 61, 220, 132)
                    if at(P.street, 2.4) then text, action = '[E] 잠입하기', function() TriggerServerEvent('bnd_raid:h:enter') end end
                end
            else
                sleep = 0
                if GetGameTimer() > BoxAt then BoxAt = GetGameTimer() + 1000 syncBoxes() end
                local out = W and zoneDist(W, pos) or 0.0
                local D = Config.Heists[hid].delivery
                local dText, dAct
                if D and S.unlocked then dText, dAct = deliveryAct(ped, pos) end
                if W then
                    if out > W.leave and not (D and S.unlocked) and GetGameTimer() > ZoneAt then ZoneAt = GetGameTimer() + 1500 TriggerServerEvent('bnd_raid:h:exit') end
                else
                    ring(P.spawn, 0.9, 61, 220, 132)
                end
                if not S.unlocked and #(pos - v3(P.lock)) < 60.0 then ring(P.lock, 0.8, 90, 160, 255) end
                local door = (not W or out < W.leave) and Config.Heists[hid].pickDoors and GetResourceState('qb-doorlock') == 'started' and exports['qb-doorlock']:LockedDoorNear(1.8) or nil
                if door then
                    text, action = '[E] 자물쇠 따기', function() pickDoor(door) end
                elseif dText then
                    text, action = dText, dAct
                elseif W and not D and out > W.enter - 4.0 and S.unlocked and (S.mainTaken or 0) > 0 then
                    text = '이대로 나가면 습격 성공 · 경찰 추격전 시작'
                elseif not W and at(P.spawn, 1.6) then
                    text, action = (S.unlocked and (S.mainTaken or 0) > 0) and '[E] 털고 빠져나가기 (경찰 추격전 시작)' or '[E] 밖으로 나가기', function() TriggerServerEvent('bnd_raid:h:exit') end
                elseif not S.unlocked and at(P.lock, 1.6) then
                    text, action = '[E] ' .. Config.Heists[hid].lock.label, function() TriggerServerEvent('bnd_raid:h:begin', 'lock') end
                else
                    for i, p in ipairs(P.loot) do
                        if not (S.taken and S.taken[tostring(i)]) and at(p, 1.6) then
                            if p.main and not S.unlocked then text = '잠겨 있어요 · 먼저 보안 장치를 여세요'
                            else text, action = p.main and (D and '[E] 돈주머니 챙기기' or '[E] 털기') or '[E] 뒤지기', function() TriggerServerEvent('bnd_raid:h:begin', 'loot', i) end end
                            break
                        end
                    end
                end
                for i, p in ipairs(P.loot) do
                    if not (S.taken and S.taken[tostring(i)]) and (S.unlocked or not p.main) and #(pos - v3(p)) < 25.0 then
                        DrawMarker(2, p.x, p.y, p.z + 0.3, 0, 0, 0, 180.0, 0, 0, 0.26, 0.26, 0.26, p.main and 240 or 61, p.main and 194 or 220, p.main and 75 or 132, 200, true, true, 2, false, nil, nil, false)
                    end
                end
            end
        end
        prompt(text)
        if action and IsControlJustReleased(0, 38) then action() Wait(400) end
        Wait(sleep)
    end
end)

-- 관리자 자리 보기 (/heistshow)
RegisterNetEvent('bnd_raid:h:toggleShow', function(p)
    HP, Show = p, not Show
    QBCore.Functions.Notify(Show and '습격(은행 · 군사기지) 자리 표시를 켰어요.' or '습격 자리 표시를 껐어요.', 'primary')
end)
CreateThread(function()
    while true do
        if Show and HP then
            local function label(p, s, r, g, b)
                DrawMarker(28, p.x, p.y, p.z, 0, 0, 0, 0, 0, 0, 0.25, 0.25, 0.25, r, g, b, 160, false, false, 2, false, nil, nil, false)
                if GetResourceState('bnd_label') == 'started' then exports.bnd_label:Text3D(vector3(p.x, p.y, p.z + 0.4), s) end
            end
            for id, P in pairs(HP) do
                local n = Config.Heists[id] and Config.Heists[id].short or id
                for _, k in ipairs({ 'street', 'spawn', 'lock', 'van', 'dropoff', 'backup' }) do if P[k] then label(P[k], n .. ' ' .. k, 61, 220, 132) end end
                for i, p in ipairs(P.loot or {}) do label(p, ('%s 털기 #%d%s'):format(n, i, p.main and ' · 금고/무기고' or ''), 240, 194, 75) end
                for i, p in ipairs(P.guards or {}) do label(p, ('%s 경비 #%d'):format(n, i), 255, 91, 77) end
            end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, ped in ipairs(Guards) do if DoesEntityExist(ped) then DeleteEntity(ped) end end
    clearBoxes()
    closeAll()
    if Game then SetNuiFocus(false, false) end
    clearBags()
    prompt(nil)
end)
