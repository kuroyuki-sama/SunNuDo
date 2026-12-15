local QBCore = exports['qb-core']:GetCoreObject()

local Points = nil
local State = nil          -- 서버가 보내는 습격 상태 (내가 크루일 때만)
local InRun = false
local Busy = false
local Hacking = false
local Blip, AgentBlip = nil, nil
local shownText = nil
local Show = false         -- 관리자 자리 표시
local Guards = {}
local AgentPed = nil
local VaultObj = nil
local Boxes = {}           -- [털 자리 번호] = 상자 · 노트북 (내 화면에만)
local LeftAt = 0
local BoxSyncAt = 0

local function v3(p) return vector3(p.x + 0.0, p.y + 0.0, p.z + 0.0) end
local function me() return tostring(GetPlayerServerId(PlayerId())) end
local function prompt(text)
    if shownText == text then return end
    if text then exports['qb-core']:DrawText(text, 'left') else exports['qb-core']:HideText() end
    shownText = text
end

local function clearBlip(b) if b and DoesBlipExist(b) then RemoveBlip(b) end return nil end
local function makeBlip(p, sprite, color, name)
    local b = AddBlipForCoord(p.x, p.y, p.z)
    SetBlipSprite(b, sprite) SetBlipColour(b, color) SetBlipScale(b, 0.95)
    SetBlipRoute(b, true) SetBlipRouteColour(b, color)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(name) EndTextCommandSetBlipName(b)
    return b
end

local function deleteAgent()
    if AgentPed and DoesEntityExist(AgentPed) then DeleteEntity(AgentPed) end
    AgentPed = nil
end

local function deleteVault()
    if VaultObj and DoesEntityExist(VaultObj) then DeleteEntity(VaultObj) end
    VaultObj = nil
end

-- 지하 금고: 자리에 금고 물건을 놓아요 (내 화면에만 · 크루 세션 안)
local function spawnVault(p)
    for _, m in ipairs(Config.VaultModels or {}) do
        local h = GetHashKey(m)
        if IsModelInCdimage(h) then
            RequestModel(h)
            local t = GetGameTimer() + 4000
            while not HasModelLoaded(h) and GetGameTimer() < t do Wait(20) end
            if HasModelLoaded(h) then
                local z = p.z - 1.0
                local ok, gz = GetGroundZFor_3dCoord(p.x + 0.0, p.y + 0.0, p.z + 0.5, false)
                if ok and math.abs(gz - z) < 2.0 then z = gz end
                VaultObj = CreateObject(h, p.x + 0.0, p.y + 0.0, z, false, false, false)
                SetEntityHeading(VaultObj, (p.w or 0.0) + 0.0)
                FreezeEntityPosition(VaultObj, true)
                SetEntityInvincible(VaultObj, true)
                SetModelAsNoLongerNeeded(h)
                return
            end
        end
    end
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
-- 지금 구역의 안 털린 자리에 작은 상자 (노트북 자리는 노트북) · 털린 자리는 치워요
local function syncBoxes(zone)
    local taken = (State and State.taken) or {}
    for i, p in ipairs(Points.loot or {}) do
        local want = (p.zone or 'office') == zone and not taken[tostring(i)]
        if want and not Boxes[i] then
            local isLaptop = i == (State and State.laptop)
            local h = loadFirst(isLaptop and Config.LaptopModels or Config.LootModels)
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

local function cleanup()
    InRun, State, Busy = false, nil, false
    Blip = clearBlip(Blip)
    AgentBlip = clearBlip(AgentBlip)
    for _, ped in ipairs(Guards) do if DoesEntityExist(ped) and NetworkHasControlOfEntity(ped) then DeleteEntity(ped) end end
    Guards = {}
    deleteAgent()
    deleteVault()
    clearBoxes()
    prompt(nil)
    SendNUIMessage({ action = 'hide' })
end

RegisterNetEvent('bnd_raid:client:points', function(p) Points = p end)
CreateThread(function() Wait(1500) TriggerServerEvent('bnd_raid:server:sync') end)

RegisterNetEvent('bnd_raid:client:brief', function(street, name)
    InRun = true
    Blip = clearBlip(Blip)
    Blip = makeBlip(street, 521, 2, name or '습격 목표')
end)

RegisterNetEvent('bnd_raid:client:state', function(s)
    State = s
    if s and s.left then LeftAt = GetGameTimer() + s.left * 1000 end
    -- 단계마다 지도 표시
    if s and (s.stage or 0) >= 3 then
        Blip = clearBlip(Blip)
        if s.stage == 3 and s.agent and not AgentBlip then AgentBlip = makeBlip(s.agent, 480, 5, '에이전트 (기밀 USB 전달)') end
        if s.stage == 4 then AgentBlip = clearBlip(AgentBlip) end
    end
end)
RegisterNetEvent('bnd_raid:client:ended', function() cleanup() end)
exports('Active', function() return InRun end)   -- F5 업무 종료 (bnd_quickslot)

--------------------------------------------------------------------------------
-- 진행표 (미니맵 위, 트럭 운송 · 화물선 밀수와 같은 모양)
--------------------------------------------------------------------------------
local lastPanel, panelAt = nil, 0
CreateThread(function()
    while true do
        if InRun and Points and State then
            local st = State.stage or 1
            local inside = State.inside and State.inside[me()]
            local steps = {
                { label = '건물 앞 초록 원에서 잠입하기' },
                { label = '노트북 해킹해서 기밀 USB 얻기' },
                { label = '건물에서 빠져나가기' },
                { label = '에이전트에게 USB 전달', sub = (st == 3 and State.agent) and State.agent.name or nil },
                { label = ('%d분 동안 경찰 따돌리기'):format(math.floor(Config.PursuitSeconds / 60)) },
            }
            local now = 1
            if st == 2 then now = State.hacked and 3 or 2 elseif st == 3 then now = 4 elseif st == 4 then now = 5 end
            if st == 2 and not inside and State.hacked then now = 3 end
            for i, s in ipairs(steps) do s.done = i < now s.now = i == now end
            -- 덤: 장물 · 금고 (안 해도 돼요)
            if st == 2 then
                steps[#steps + 1] = { label = '(덤) 사무실 · 지하 장물 뒤지기', sub = ('(%d/%d)'):format(State.lootTaken or 0, State.lootTotal or 0), done = (State.lootTotal or 0) > 0 and (State.lootTaken or 0) >= State.lootTotal }
                if Points.vault then steps[#steps + 1] = { label = '(덤) 지하 금고 털기', done = State.vaultTaken and true or false } end
            end
            local left = math.max(0, math.floor((LeftAt - GetGameTimer()) / 1000))
            local msg = { action = 'show', title = Config.Name, progress = ('%d/%d'):format(now - 1, 5), steps = steps, left = (st >= 2) and left or nil,
                leftLabel = st == 4 and '추격전 남은 시간' or (st == 3 and '전달 남은 시간' or '남은 작전 시간'),
                footer = (st < 4 and State.lives) and ('크루 %d명 · 목숨 %s · F5 포기'):format(State.crew or 1, State.lives > 0 and string.rep('♥', State.lives) or '없음') or ('크루 %d명 · F5 작전 포기'):format(State.crew or 1) }
            local key = json.encode(steps) .. tostring(st)
            if key ~= lastPanel or GetGameTimer() - panelAt > 10000 then
                lastPanel, panelAt = key, GetGameTimer()
                SendNUIMessage(msg)
            end
            Wait(500)
        else
            if lastPanel then SendNUIMessage({ action = 'hide' }) lastPanel = nil end
            Wait(1000)
        end
    end
end)

--------------------------------------------------------------------------------
-- GTA 습격 완료처럼 초록 화면 + 효과음
--------------------------------------------------------------------------------
local CelebUntil = 0
RegisterNetEvent('bnd_raid:client:celebrate', function(d)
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

--------------------------------------------------------------------------------
-- 노트북 해킹 (화살표 순서 외우기)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_raid:client:hack', function(seq, show, seconds)
    if Hacking then return end
    Hacking = true
    prompt(nil)
    SetNuiFocus(true, false)   -- 키보드만 (마우스 커서는 안 띄움)
    SendNUIMessage({ action = 'hack', seq = seq, show = show, seconds = seconds })
    local ped = PlayerPedId()
    TaskStartScenarioInPlace(ped, 'PROP_HUMAN_SEAT_COMPUTER', 0, true)
    CreateThread(function()
        while Hacking do DisableAllControlActions(0) Wait(0) end
        ClearPedTasks(PlayerPedId())
    end)
end)
RegisterNUICallback('hackResult', function(data, cb)
    cb('ok')
    if not Hacking then return end
    Hacking = false
    SetNuiFocus(false, false)
    TriggerServerEvent('bnd_raid:server:hackResult', type(data) == 'table' and data.inputs or {})
end)

--------------------------------------------------------------------------------
-- 경비: 그 구역에 처음 들어간 크루원 게임이 만들어요 (크루 인스턴스 안에서만 보여요)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_raid:client:spawnGuards', function(list, _, zone)
    local first = list[1]
    local fp = vector3(first.x + 0.0, first.y + 0.0, first.z + 0.0)
    local deadline = GetGameTimer() + 12000
    while GetGameTimer() < deadline do
        local p = PlayerPedId()
        RequestCollisionAtCoord(fp.x, fp.y, fp.z)
        if #(GetEntityCoords(p) - fp) < 150.0 and HasCollisionLoadedAroundEntity(p) and GetInteriorFromEntity(p) ~= 0 then break end
        Wait(250)
    end
    Wait(800)
    local _, group = AddRelationshipGroup('BND_RAID_GUARDS')
    SetRelationshipBetweenGroups(5, group, GetHashKey('PLAYER'))
    SetRelationshipBetweenGroups(5, GetHashKey('PLAYER'), group)
    SetRelationshipBetweenGroups(0, group, group)
    local nets = {}
    for i, g in ipairs(list) do
        local model = Config.GuardModels[((i - 1) % #Config.GuardModels) + 1]
        local weapon = Config.GuardWeapons[((i - 1) % #Config.GuardWeapons) + 1]
        local h = GetHashKey(model)
        RequestModel(h)
        local t = GetGameTimer() + 4000
        while not HasModelLoaded(h) and GetGameTimer() < t do Wait(20) end
        if HasModelLoaded(h) then
            RequestCollisionAtCoord(g.x, g.y, g.z)
            local ped = CreatePed(4, h, g.x, g.y, g.z - 1.0, g.w or 0.0, true, true)
            SetEntityAsMissionEntity(ped, true, true)
            SetPedRelationshipGroupHash(ped, group)
            SetPedMaxHealth(ped, Config.GuardHealth) SetEntityHealth(ped, Config.GuardHealth)
            SetPedArmour(ped, Config.GuardArmor)
            SetPedAccuracy(ped, Config.GuardAccuracy)
            SetPedCombatAttributes(ped, 46, true)
            SetPedCombatAttributes(ped, 5, true)
            SetPedFleeAttributes(ped, 0, false)
            SetPedDropsWeaponsWhenDead(ped, false)
            SetPedSeeingRange(ped, 40.0)
            SetPedHearingRange(ped, 40.0)
            GiveWeaponToPed(ped, GetHashKey(weapon), 250, false, true)
            SetCurrentPedWeapon(ped, GetHashKey(weapon), true)
            TaskGuardCurrentPosition(ped, 8.0, 8.0, true)
            SetModelAsNoLongerNeeded(h)
            Guards[#Guards + 1] = ped
            nets[#nets + 1] = NetworkGetNetworkIdFromEntity(ped)
        end
    end
    TriggerServerEvent('bnd_raid:server:guardNets', nets, zone)
end)

--------------------------------------------------------------------------------
-- 털기 진행 (서버가 시간을 다시 확인해요)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_raid:client:doProgress', function(kind, idx, seconds)
    if Busy then return end
    Busy = true
    prompt(nil)
    local label = kind == 'vault' and ((State and State.vaultOpen) and '금고 비우는 중...' or '금고 문 여는 중...') or '뒤지는 중...'
    local anim = kind == 'vault' and not (State and State.vaultOpen)
        and { animDict = 'mini@safe_cracking', anim = 'dial_turn_anti_fast_1', flags = 1 }
        or { animDict = 'anim@heists@prison_heiststation@cop_reactions', anim = 'cop_b_idle', flags = 1 }
    QBCore.Functions.Progressbar('bnd_raid', label, seconds * 1000, false, true,
        { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true }, anim, {}, {},
        function()
            Busy = false
            ClearPedTasks(PlayerPedId())
            TriggerServerEvent('bnd_raid:server:finish', kind, idx)
        end,
        function()
            Busy = false
            ClearPedTasks(PlayerPedId())
            QBCore.Functions.Notify('그만뒀어요.', 'error')
        end)
end)

--------------------------------------------------------------------------------
-- 에이전트 NPC (USB 받는 사람): 가까이 가면 생겨요 · 내 화면에만
--------------------------------------------------------------------------------
local function spawnAgent(a)
    local h = GetHashKey(Config.AgentModel)
    RequestModel(h)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(20) end
    if not HasModelLoaded(h) then return end
    local z = a.z
    local ok, gz = GetGroundZFor_3dCoord(a.x + 0.0, a.y + 0.0, a.z + 2.0, false)
    if ok then z = gz end
    AgentPed = CreatePed(4, h, a.x + 0.0, a.y + 0.0, z, (a.w or 0.0) + 0.0, false, true)
    SetEntityInvincible(AgentPed, true)
    FreezeEntityPosition(AgentPed, true)
    SetBlockingOfNonTemporaryEvents(AgentPed, true)
    TaskStartScenarioInPlace(AgentPed, 'WORLD_HUMAN_STAND_MOBILE', 0, true)
    SetModelAsNoLongerNeeded(h)
end

local function talkAgent()
    if GetResourceState('bnd_npc') == 'started' and AgentPed and DoesEntityExist(AgentPed) then
        exports.bnd_npc:Talk({
            ped = AgentPed, name = '에이전트', speech = false,
            text = '물건은 가져왔나? 확인되면 바로 사라지는 게 좋을 거야. 경찰이 곧 냄새 맡을 테니.',
            options = { { id = 'give', label = '기밀 USB 넘기기', icon = 'job' }, { id = 'exit', label = '나가기', icon = 'exit' } },
        }, function(id) if id == 'give' then TriggerServerEvent('bnd_raid:server:deliver') end end)
    else
        TriggerServerEvent('bnd_raid:server:deliver')
    end
end

--------------------------------------------------------------------------------
-- 원 표시 · 주변 [E]
--------------------------------------------------------------------------------
local function ring(p, r, cr, cg, cb, a, zOff)
    -- 바닥에 크게 깔리는 원 + 위에서 통통 튀는 화살표 (멀리서도 보여요)
    DrawMarker(1, p.x, p.y, p.z - (zOff or 1.0), 0, 0, 0, 0, 0, 0, r * 2.0, r * 2.0, 0.8, cr, cg, cb, a or 110, false, false, 2, false, nil, nil, false)
    DrawMarker(2, p.x, p.y, p.z + 0.9, 0, 0, 0, 180.0, 0, 0, 0.45, 0.45, 0.45, cr, cg, cb, 210, true, true, 2, false, nil, nil, false)
end

CreateThread(function()
    while true do
        local sleep = 600
        local text, action = nil, nil
        if InRun and Points and State and not Busy and not Hacking then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)
            local zone = State.inside and State.inside[me()]
            local st = State.stage or 1
            local function at(p, r) return p and #(pos - v3(p)) <= (r or 1.8) end
            if not zone then
                if next(Boxes) then clearBoxes() end
                -- 건물 입구: 크고 잘 보이는 초록 원
                if st <= 2 and #(pos - v3(Points.street)) < 120.0 then
                    sleep = 0
                    ring(Points.street, 1.6, 61, 220, 132, 120)
                    if at(Points.street, 2.4) then text, action = '[E] 건물에 잠입하기', function() TriggerServerEvent('bnd_raid:server:enter') end end
                end
                -- 에이전트
                local a = State.agent
                if a and st == 3 then
                    local d = #(pos - v3(a))
                    if d < 150.0 then
                        sleep = 0
                        if not AgentPed or not DoesEntityExist(AgentPed) then spawnAgent(a) end
                        ring(a, 1.4, 120, 140, 255, 110)
                        if d < 3.0 then text, action = '[E] 에이전트에게 기밀 USB 넘기기', talkAgent end
                    end
                elseif AgentPed and st ~= 3 then
                    deleteAgent()
                end
            else
                sleep = 0
                -- 털 자리 상자 (1초마다 맞춰요)
                if GetGameTimer() > (BoxSyncAt or 0) then BoxSyncAt = GetGameTimer() + 1000 syncBoxes(zone) end
                -- 지하 금고: 금고 물건 + 원 (멀리서도 보여요)
                if zone == 'garage' and Points.vault then
                    if not VaultObj or not DoesEntityExist(VaultObj) then spawnVault(Points.vault) end
                    if not State.vaultTaken and #(pos - v3(Points.vault)) < 60.0 then ring(Points.vault, 1.1, 255, 170, 60, 100) end
                elseif zone ~= 'garage' and VaultObj then
                    deleteVault()
                end
                if zone == 'office' then ring(Points.inside, 0.9, 61, 220, 132, 90) end
                if zone == 'office' and Points.down then ring(Points.down, 0.9, 240, 194, 75, 90) end
                if zone == 'garage' and Points.up then ring(Points.up, 0.9, 240, 194, 75, 90) end
                local li = State.laptop
                if zone == 'office' and at(Points.inside, 1.6) then text, action = '[E] 건물 밖으로 나가기', function() TriggerServerEvent('bnd_raid:server:exit') end
                elseif zone == 'office' and at(Points.down, 1.6) then text, action = '[E] 지하로 내려가기', function() TriggerServerEvent('bnd_raid:server:move', 'garage') end
                elseif zone == 'garage' and at(Points.up, 1.6) then text, action = '[E] 위층으로 올라가기', function() TriggerServerEvent('bnd_raid:server:move', 'office') end
                elseif zone == 'garage' and at(Points.vault, 2.0) and not State.vaultTaken then
                    text = State.vaultOpen and '[E] 금고 비우기' or ('[E] 금고 문 열기' .. (Config.VaultItem ~= '' and ' (드릴 필요)' or ''))
                    action = function() TriggerServerEvent('bnd_raid:server:begin', 'vault') end
                else
                    for i, p in ipairs(Points.loot) do
                        if (p.zone or 'office') == zone and not (State.taken and State.taken[tostring(i)]) and at(p, 1.6) then
                            if i == li then
                                if not State.hacked then text, action = '[E] 기밀 노트북 해킹하기', function() TriggerServerEvent('bnd_raid:server:hackStart') end end
                            else
                                text, action = '[E] 뒤지기', function() TriggerServerEvent('bnd_raid:server:begin', 'loot', i) end
                            end
                            break
                        end
                    end
                end
                -- 안 털린 자리 표시 (노트북은 파란색 · 크게)
                for i, p in ipairs(Points.loot) do
                    if (p.zone or 'office') == zone and not (State.taken and State.taken[tostring(i)]) then
                        local d = #(pos - v3(p))
                        if i == li and not State.hacked and d < 25.0 then
                            DrawMarker(2, p.x, p.y, p.z + 0.35, 0, 0, 0, 180.0, 0, 0, 0.3, 0.3, 0.3, 90, 160, 255, 220, true, true, 2, false, nil, nil, false)
                        elseif i ~= li and d < 20.0 then
                            DrawMarker(2, p.x, p.y, p.z + 0.25, 0, 0, 0, 180.0, 0, 0, 0.24, 0.24, 0.24, 61, 220, 132, 190, true, true, 2, false, nil, nil, false)
                        end
                    end
                end
            end
        end
        prompt(text)
        if action and IsControlJustReleased(0, 38) then action() Wait(400) end
        Wait(sleep)
    end
end)

-- 관리자: 자리 번호 보기
RegisterNetEvent('bnd_raid:client:toggleShow', function(p)
    Points = p
    Show = not Show
    QBCore.Functions.Notify(Show and '습격 자리 표시를 켰어요.' or '습격 자리 표시를 껐어요.', 'primary')
end)
CreateThread(function()
    while true do
        if Show and Points then
            local function label(p, s, r, g, b)
                DrawMarker(28, p.x, p.y, p.z, 0, 0, 0, 0, 0, 0, 0.25, 0.25, 0.25, r, g, b, 160, false, false, 2, false, nil, nil, false)
                if GetResourceState('bnd_label') == 'started' then exports.bnd_label:Text3D(vector3(p.x, p.y, p.z + 0.4), s) end
            end
            for _, k in ipairs({ 'street', 'inside', 'down', 'garage', 'up', 'vault' }) do if Points[k] then label(Points[k], k, 61, 220, 132) end end
            for i, p in ipairs(Points.loot or {}) do label(p, ('털기 #%d%s'):format(i, p.quest and ' · 노트북' or ''), 240, 194, 75) end
            for i, p in ipairs(Points.guards or {}) do label(p, ('경비 #%d'):format(i), 255, 91, 77) end
            for i, p in ipairs(Points.agents or {}) do label(p, ('에이전트 #%d %s'):format(i, p.name or ''), 120, 140, 255) end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    prompt(nil)
    AnimpostfxStop('HeistCelebPass')
    if Hacking then SetNuiFocus(false, false) end
    for _, ped in ipairs(Guards) do if DoesEntityExist(ped) then DeleteEntity(ped) end end
    deleteAgent()
    deleteVault()
    clearBoxes()
end)
