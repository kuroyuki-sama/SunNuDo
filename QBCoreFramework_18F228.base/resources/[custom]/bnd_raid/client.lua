local QBCore = exports['qb-core']:GetCoreObject()

local Points = nil
local State = nil          -- 서버가 보내는 습격 상태 (내가 크루일 때만)
local InRun = false        -- 계약을 받은 크루
local Busy = false
local Blip, HandinBlip = nil, nil
local shownText = nil
local Show = false         -- 관리자 자리 표시
local Guards = {}

local function v3(p) return vector3(p.x + 0.0, p.y + 0.0, p.z + 0.0) end
local function prompt(text)
    if shownText == text then return end
    if text then exports['qb-core']:DrawText(text, 'left') else exports['qb-core']:HideText() end
    shownText = text
end

local function clearBlip(b) if b and DoesBlipExist(b) then RemoveBlip(b) end return nil end
local function makeBlip(p, sprite, color, name)
    local b = AddBlipForCoord(p.x, p.y, p.z)
    SetBlipSprite(b, sprite) SetBlipColour(b, color) SetBlipScale(b, 0.9)
    SetBlipRoute(b, true) SetBlipRouteColour(b, color)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(name) EndTextCommandSetBlipName(b)
    return b
end

RegisterNetEvent('bnd_raid:client:points', function(p) Points = p end)
CreateThread(function() Wait(1500) TriggerServerEvent('bnd_raid:server:sync') end)

RegisterNetEvent('bnd_raid:client:brief', function(street, name)
    InRun = true
    Blip = clearBlip(Blip)
    Blip = makeBlip(street, 521, 1, name or '습격 목표')
end)
local StateFresh = false
RegisterNetEvent('bnd_raid:client:state', function(s) State = s StateFresh = true end)
RegisterNetEvent('bnd_raid:client:gotoHandin', function(p)
    Blip = clearBlip(Blip)
    HandinBlip = clearBlip(HandinBlip)
    HandinBlip = makeBlip(p, 500, 2, '장물 넘기기 (거점)')
end)
RegisterNetEvent('bnd_raid:client:ended', function()
    InRun, State, Busy = false, nil, false
    Blip = clearBlip(Blip)
    HandinBlip = clearBlip(HandinBlip)
    for _, ped in ipairs(Guards) do if DoesEntityExist(ped) and NetworkHasControlOfEntity(ped) then DeleteEntity(ped) end end
    Guards = {}
    prompt(nil)
    SendNUIMessage({ action = 'hide' })
end)

--------------------------------------------------------------------------------
-- 습격 진행 화면 (오른쪽): 단계 체크 · 진행 막대 · 남은 시간
--------------------------------------------------------------------------------
local function keyed(t, k) if not t then return nil end return t[k] or t[tostring(k)] end
CreateThread(function()
    local shown = false
    while true do
        if InRun and Points then
            local me = GetPlayerServerId(PlayerId())
            local st = State or {}
            local inside = keyed(st.inside, me)
            local carry = keyed(st.carry, me)
            local handed = keyed(st.done, me)
            -- 털 자리: 기밀 · 일반
            local questIdx, total, taken = nil, 0, 0
            for i, p in ipairs(Points.loot or {}) do
                if p.quest then questIdx = questIdx or i
                else
                    total = total + 1
                    if keyed(st.taken, i) then taken = taken + 1 end
                end
            end
            local steps = {}
            steps[#steps + 1] = { label = '건물에 잠입하기', done = st.endsAt ~= nil }
            if questIdx then steps[#steps + 1] = { label = '기밀 노트북 찾기', done = keyed(st.taken, questIdx) and true or false } end
            if total > 0 then steps[#steps + 1] = { label = '사무실 · 지하 뒤지기', count = ('%d / %d'):format(taken, total), done = taken >= total } end
            if Points.vault then
                steps[#steps + 1] = { label = '지하 금고 뚫기', done = st.vaultOpen and true or false }
                steps[#steps + 1] = { label = '금고 비우기', done = st.vaultTaken and true or false }
            end
            steps[#steps + 1] = { label = '건물에서 빠져나가기', done = (st.endsAt ~= nil and not inside and (carry or handed)) and true or false }
            steps[#steps + 1] = { label = '거점에 장물 넘기기', done = handed and true or false }
            SendNUIMessage({ action = 'hud', title = Config.Name or '습격', steps = steps, left = inside and st.left or nil, fresh = StateFresh })
            StateFresh = false
            shown = true
            Wait(1000)
        else
            if shown then SendNUIMessage({ action = 'hide' }) shown = false end
            Wait(1000)
        end
    end
end)

--------------------------------------------------------------------------------
-- 경비: 그 구역에 처음 들어간 크루원 게임이 만들어요 (크루 인스턴스 안에서만 보여요)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_raid:client:spawnGuards', function(list, _, zone)
    -- 순간이동 직후에는 건물 바닥(충돌)이 아직 없어서 경비가 바닥 아래로 떨어졌어요 → 바닥이 생길 때까지 기다려요
    local first = list[1]
    local fp = vector3(first.x + 0.0, first.y + 0.0, first.z + 0.0)
    local deadline = GetGameTimer() + 12000
    while GetGameTimer() < deadline do
        local me = PlayerPedId()
        RequestCollisionAtCoord(fp.x, fp.y, fp.z)
        if #(GetEntityCoords(me) - fp) < 150.0 and HasCollisionLoadedAroundEntity(me) and GetInteriorFromEntity(me) ~= 0 then break end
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
    local label = kind == 'vault' and ((State and State.vaultOpen) and '금고 비우는 중...' or '금고 문 뚫는 중...') or '뒤지는 중...'
    local anim = kind == 'vault' and not (State and State.vaultOpen)
        and { animDict = 'anim@heists@fleeca_bank@drilling', anim = 'drill_straight_idle', flags = 1 }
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
-- 주변 [E]
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local sleep = 600
        local text, action = nil, nil
        if InRun and Points and not Busy then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)
            local zone = State and State.inside and State.inside[tostring(GetPlayerServerId(PlayerId()))] or (State and State.inside and State.inside[GetPlayerServerId(PlayerId())])
            local function at(p, r) return p and #(pos - v3(p)) <= (r or 1.8) end
            if #(pos - v3(Points.street)) < 30.0 or zone then sleep = 0 end
            if not zone then
                if at(Points.street, 3.0) then text, action = '[E] 건물에 잠입하기', function() TriggerServerEvent('bnd_raid:server:enter') end
                elseif at(Points.handin, 3.0) then sleep = 0 text, action = '[E] 장물 넘기기', function() TriggerServerEvent('bnd_raid:server:handin') end
                elseif #(pos - v3(Points.handin)) < 25.0 then sleep = 0 end
            else
                if zone == 'office' and at(Points.inside, 1.6) then text, action = '[E] 건물 밖으로 나가기', function() TriggerServerEvent('bnd_raid:server:exit') end
                elseif zone == 'office' and at(Points.down, 1.6) then text, action = '[E] 지하로 내려가기', function() TriggerServerEvent('bnd_raid:server:move', 'garage') end
                elseif zone == 'garage' and at(Points.up, 1.6) then text, action = '[E] 위층으로 올라가기', function() TriggerServerEvent('bnd_raid:server:move', 'office') end
                elseif zone == 'garage' and at(Points.vault, 2.0) and not (State and State.vaultTaken) then
                    text = (State and State.vaultOpen) and '[E] 금고 비우기' or ('[E] 금고 문 뚫기' .. (Config.VaultItem ~= '' and ' (드릴 필요)' or ''))
                    action = function() TriggerServerEvent('bnd_raid:server:begin', 'vault') end
                else
                    for i, p in ipairs(Points.loot) do
                        if (p.zone or 'office') == zone and not (State and State.taken and (State.taken[i] or State.taken[tostring(i)])) and at(p, 1.6) then
                            text = p.quest and '[E] 기밀 자료 뒤지기' or '[E] 뒤지기'
                            action = function() TriggerServerEvent('bnd_raid:server:begin', 'loot', i) end
                            break
                        end
                    end
                end
                -- 안 털린 자리 작게 표시 (가까이 가야 보여요)
                for i, p in ipairs(Points.loot) do
                    if (p.zone or 'office') == zone and not (State and State.taken and (State.taken[i] or State.taken[tostring(i)])) and #(pos - v3(p)) < 6.0 then
                        DrawMarker(2, p.x, p.y, p.z + 0.2, 0, 0, 0, 180.0, 0, 0, 0.18, 0.18, 0.18, 61, 220, 132, 170, false, true, 2, false, nil, nil, false)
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
            for _, k in ipairs({ 'street', 'inside', 'down', 'garage', 'up', 'vault', 'handin' }) do if Points[k] then label(Points[k], k, 61, 220, 132) end end
            for i, p in ipairs(Points.loot or {}) do label(p, ('털기 #%d%s'):format(i, p.quest and ' · 기밀' or ''), 240, 194, 75) end
            for i, p in ipairs(Points.guards or {}) do label(p, ('경비 #%d'):format(i), 255, 91, 77) end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    prompt(nil)
    for _, ped in ipairs(Guards) do if DoesEntityExist(ped) then DeleteEntity(ped) end end
end)
