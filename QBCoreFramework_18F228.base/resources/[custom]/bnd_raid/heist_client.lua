-- 습격 T3 (은행) · T4 (군사기지) 게임 쪽: 지도 표시 · 초록 원 · [E] · 경비 · 진행표 (heist_server.lua 와 짝)
local QBCore = exports['qb-core']:GetCoreObject()
local HP = nil                -- 자리 (서버가 보내요)
local S = nil                 -- 내 습격 상태
local hid = nil
local Busy, Show = false, false
local Blip = nil
local Guards, Boxes = {}, {}
local shown = nil
local LeftAt, BoxAt = 0, 0
local DoorDone = false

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

local function clearBoxes() for i, o in pairs(Boxes) do if DoesEntityExist(o) then DeleteEntity(o) end Boxes[i] = nil end end
local function cleanup()
    hid, S, Busy, DoorDone = nil, nil, false, false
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
RegisterNetEvent('bnd_raid:h:progress', function(kind, idx, seconds, label)
    if Busy then return end
    Busy = true
    prompt(nil)
    local anim = kind == 'lock' and { animDict = 'anim@heists@prison_heiststation@cop_reactions', anim = 'cop_b_idle', flags = 1 }
        or { animDict = 'anim@heists@ornate_bank@grab_cash', anim = 'grab', flags = 1 }
    QBCore.Functions.Progressbar('bnd_heist', kind == 'lock' and ((label or '잠금 여는 중') .. '...') or '터는 중...', seconds * 1000, false, true,
        { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true }, anim, {}, {},
        function() Busy = false ClearPedTasks(PlayerPedId()) TriggerServerEvent('bnd_raid:h:finish', kind, idx) end,
        function() Busy = false ClearPedTasks(PlayerPedId()) QBCore.Functions.Notify('그만뒀어요.', 'error') end)
end)

-- 금고 문 (은행): 잠금이 풀리면 내 화면에서 문을 돌려 열어요 (크루 인스턴스 안 · 각자 화면)
local function openDoor(d)
    local obj = GetClosestObjectOfType(d.x + 0.0, d.y + 0.0, d.z + 0.0, 3.0, GetHashKey(d.model), false, false, false)
    if obj ~= 0 then
        FreezeEntityPosition(obj, false)
        SetEntityHeading(obj, GetEntityHeading(obj) + (d.turn or -100.0))
        FreezeEntityPosition(obj, true)
        return true
    end
    return false
end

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
                { label = st == 1 and '지도의 초록 원에서 잠입하기' or '잠입하기' },
                { label = h.lock.label .. ((h.lock.item or '') ~= '' and (' (%s 필요)'):format(((QBCore.Shared.Items or {})[h.lock.item] or {}).label or h.lock.item) or '') },
                { label = hid == 'op_military' and '무기 상자 털기' or '금고 사물함 털기', sub = ('(%d/%d)'):format(S.mainTaken or 0, S.mainTotal or 0) },
                { label = '들어온 자리로 빠져나가기' },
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
            local function at(p, r) return p and #(pos - v3(p)) <= (r or 1.8) end
            if not inside then
                if next(Boxes) then clearBoxes() end
                DoorDone = false
                if (S.stage or 1) <= 2 and #(pos - v3(P.street)) < 150.0 then
                    sleep = 0
                    ring(P.street, 1.6, 61, 220, 132)
                    if at(P.street, 2.4) then text, action = '[E] 잠입하기', function() TriggerServerEvent('bnd_raid:h:enter') end end
                end
            else
                sleep = 0
                if GetGameTimer() > BoxAt then BoxAt = GetGameTimer() + 1000 syncBoxes() end
                if S.unlocked and P.door and not DoorDone then DoorDone = openDoor(P.door) end
                ring(P.spawn, 0.9, 61, 220, 132)
                if not S.unlocked and #(pos - v3(P.lock)) < 60.0 then ring(P.lock, 0.8, 90, 160, 255) end
                if at(P.spawn, 1.6) then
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
    prompt(nil)
end)
