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
    playGame({ action = 'lockpick', picks = c.picks, pad = c.pad }, function(ok)
        Busy = false
        ClearPedTasks(PlayerPedId())
        if ok then TriggerServerEvent('bnd_raid:h:door', id) else QBCore.Functions.Notify('자물쇠를 못 땄어요. 다시 해 보세요.', 'error') end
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
                            elseif GetGameTimer() > ZoneAt then ZoneAt = GetGameTimer() + 2000 TriggerServerEvent('bnd_raid:h:enter') end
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
                if W then
                    if out > W.leave and GetGameTimer() > ZoneAt then ZoneAt = GetGameTimer() + 1500 TriggerServerEvent('bnd_raid:h:exit') end
                else
                    ring(P.spawn, 0.9, 61, 220, 132)
                end
                if not S.unlocked and #(pos - v3(P.lock)) < 60.0 then ring(P.lock, 0.8, 90, 160, 255) end
                local door = Config.Heists[hid].pickDoors and GetResourceState('qb-doorlock') == 'started' and exports['qb-doorlock']:LockedDoorNear(1.8) or nil
                if door then
                    text, action = '[E] 자물쇠 따기', function() pickDoor(door) end
                elseif W and out > W.enter - 4.0 and S.unlocked and (S.mainTaken or 0) > 0 then
                    text = '이대로 나가면 습격 성공 · 경찰 추격전 시작'
                elseif not W and at(P.spawn, 1.6) then
                    text, action = (S.unlocked and (S.mainTaken or 0) > 0) and '[E] 털고 빠져나가기 (경찰 추격전 시작)' or '[E] 밖으로 나가기', function() TriggerServerEvent('bnd_raid:h:exit') end
                elseif not S.unlocked and at(P.lock, 1.6) then
                    text, action = '[E] ' .. Config.Heists[hid].lock.label, function() TriggerServerEvent('bnd_raid:h:begin', 'lock') end
                else
                    for i, p in ipairs(P.loot) do
                        if not (S.taken and S.taken[tostring(i)]) and at(p, 1.6) then
                            if p.main and not S.unlocked then text = '잠겨 있어요 · 먼저 보안 장치를 여세요'
                            else text, action = p.main and '[E] 털기' or '[E] 뒤지기', function() TriggerServerEvent('bnd_raid:h:begin', 'loot', i) end end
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
                for _, k in ipairs({ 'street', 'spawn', 'lock' }) do if P[k] then label(P[k], n .. ' ' .. k, 61, 220, 132) end end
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
    prompt(nil)
end)
