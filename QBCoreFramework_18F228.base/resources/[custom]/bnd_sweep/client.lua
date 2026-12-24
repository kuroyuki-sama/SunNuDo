local QBCore = exports['qb-core']:GetCoreObject()

local Points, State, Site = nil, nil, nil   -- Site = 내가 하고 있는 작전 장소 (nil 이면 안 함)
local Busy, Show = false, false
local Blip, shownText = nil, nil
local Boxes, GuardBlips = {}, {}
local LeftAt = 0

local function me() return tostring(GetPlayerServerId(PlayerId())) end
local function isIn() return State and State.inside and State.inside[me()] == true end
local function v3(p) return vector3(p.x + 0.0, p.y + 0.0, p.z + 0.0) end
local function prompt(text)
    if shownText == text then return end
    if text then exports['qb-core']:DrawText(text, 'left') else exports['qb-core']:HideText() end
    shownText = text
end
local function loadModel(m)
    local h = type(m) == 'string' and GetHashKey(m) or m
    if not IsModelInCdimage(h) then return nil end
    RequestModel(h)
    local t = GetGameTimer() + 4000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(20) end
    return HasModelLoaded(h) and h or nil
end

--------------------------------------------------------------------------------
-- 실내 준비 (한 번): 창고 실내 불러오기 · 약품 제조실 설비 놓기
--------------------------------------------------------------------------------
CreateThread(function()
    Wait(4000)   -- bob74_ipl 이 기본값을 넣은 다음에
    for _, S in pairs(Config.Sites) do
        if S.Ipl and not IsIplActive(S.Ipl) then RequestIpl(S.Ipl) end
        if S.LabStyle and GetResourceState('bob74_ipl') == 'started' then
            pcall(function()
                local lab = exports.bob74_ipl:GetBikerMethLabObject()
                lab.Style.Set(lab.Style.basic, true)
            end)
        end
    end
end)

--------------------------------------------------------------------------------
-- 정리
--------------------------------------------------------------------------------
local function clearBlip() if Blip and DoesBlipExist(Blip) then RemoveBlip(Blip) end Blip = nil end
local function clearGuardBlips() for e, b in pairs(GuardBlips) do if DoesBlipExist(b) then RemoveBlip(b) end GuardBlips[e] = nil end end
local function clearBoxes() for i, o in pairs(Boxes) do if DoesEntityExist(o) then DeleteEntity(o) end Boxes[i] = nil end end
local function cleanup()
    Site, State, Busy = nil, nil, false
    clearBlip() clearGuardBlips() clearBoxes()
    prompt(nil)
    SendNUIMessage({ action = 'hide' })
end

RegisterNetEvent('bnd_sweep:client:points', function(p) Points = p clearBoxes() end)
CreateThread(function() Wait(1500) TriggerServerEvent('bnd_sweep:server:sync') end)
RegisterNetEvent('bnd_sweep:client:brief', function(id, street)
    Site = id
    clearBlip()
    Blip = AddBlipForCoord(street.x, street.y, street.z)
    SetBlipSprite(Blip, 521) SetBlipColour(Blip, 2) SetBlipScale(Blip, 0.95)
    SetBlipRoute(Blip, true) SetBlipRouteColour(Blip, 2)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(Config.Sites[id].label) EndTextCommandSetBlipName(Blip)
end)
RegisterNetEvent('bnd_sweep:client:state', function(s)
    State, Site = s, s.site
    if s.left then LeftAt = GetGameTimer() + s.left * 1000 end
end)
RegisterNetEvent('bnd_sweep:client:ended', function(ok)
    cleanup()
    if ok then PlaySoundFrontend(-1, 'Mission_Pass_Notify', 'DLC_HEISTS_GENERAL_FRONTEND_SOUNDS', true) end
end)
exports('Active', function() return Site ~= nil and Config.Sites[Site].label or nil end)   -- F5 업무 종료 (bnd_quickslot)

--------------------------------------------------------------------------------
-- 진행표 (미니맵 위)
--------------------------------------------------------------------------------
CreateThread(function()
    local last, at = nil, 0
    while true do
        if Site and State then
            local s = State
            local now = s.stage == 1 and 1 or (not s.cleared and 2) or ((s.lootTaken < s.lootTotal) and 3) or 4
            local steps = {
                { label = '건물 앞 초록 원에서 들어가기' },
                { label = '경비 모두 소탕하기', sub = s.stage == 2 and not s.cleared and ('(남은 %d명)'):format(s.guards) or nil },
                { label = '재료 상자 뒤지기', sub = ('(%d/%d)'):format(s.lootTaken, s.lootTotal) },
                { label = '들어온 자리로 나가기' },
            }
            for i, x in ipairs(steps) do x.done = i < now x.now = i == now end
            local key = json.encode(steps) .. s.lives .. s.crew
            if key ~= last or GetGameTimer() - at > 10000 then
                last, at = key, GetGameTimer()
                SendNUIMessage({ action = 'show', title = Config.Sites[Site].label, progress = ('%d/4'):format(now - 1), steps = steps,
                    left = s.stage == 2 and math.max(0, math.floor((LeftAt - GetGameTimer()) / 1000)) or nil,
                    leftLabel = '남은 시간', footer = ('크루 %d명 · 목숨 %s · F5 포기'):format(s.crew, s.lives > 0 and string.rep('♥', s.lives) or '없음') })
            end
        else
            last = nil
        end
        Wait(500)
    end
end)

--------------------------------------------------------------------------------
-- 경비 만들기 (서버가 안에 있는 크루원 한 명에게 부탁해요)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_sweep:client:spawnGuards', function(id, list)
    local S = Config.Sites[id]
    local first = v3(list[1])
    local deadline = GetGameTimer() + 10000
    while GetGameTimer() < deadline do   -- 실내 바닥이 생길 때까지
        local p = PlayerPedId()
        RequestCollisionAtCoord(first.x, first.y, first.z)
        if #(GetEntityCoords(p) - first) < 200.0 and HasCollisionLoadedAroundEntity(p) then break end
        Wait(250)
    end
    Wait(800)
    if not isIn() then return end
    local _, group = AddRelationshipGroup('BND_SWEEP_GUARDS')
    SetRelationshipBetweenGroups(5, group, GetHashKey('PLAYER'))
    SetRelationshipBetweenGroups(5, GetHashKey('PLAYER'), group)
    SetRelationshipBetweenGroups(0, group, group)
    local G, nets = S.Guard, {}
    for i, g in ipairs(list) do
        local h = loadModel(S.GuardModels[(i - 1) % #S.GuardModels + 1]) or loadModel('s_m_y_blackops_01')
        if h then
            local weapon = GetHashKey(g.weapon or S.GuardWeapons[(i - 1) % #S.GuardWeapons + 1])
            local hp = math.floor(g.health or G.Health)
            local ped = CreatePed(4, h, g.x + 0.0, g.y + 0.0, g.z - 1.0, (g.w or 0.0) + 0.0, true, true)
            SetEntityAsMissionEntity(ped, true, true)
            SetPedRelationshipGroupHash(ped, group)
            SetPedMaxHealth(ped, hp) SetEntityHealth(ped, hp)
            SetPedArmour(ped, math.floor(G.Armor))
            SetPedAccuracy(ped, math.floor(G.Accuracy))
            SetPedCombatAttributes(ped, 46, true)
            SetPedCombatAttributes(ped, 5, true)
            SetPedCombatAbility(ped, math.floor(G.Ability))
            SetPedSeeingRange(ped, G.Sight + 0.0)
            SetPedHearingRange(ped, G.Sight + 0.0)
            SetPedFleeAttributes(ped, 0, false)
            SetPedDropsWeaponsWhenDead(ped, false)
            Entity(ped).state:set('bnd_npcDmg', G.Damage + 0.0, true)   -- 주는 피해 배율 (bnd_combat)
            GiveWeaponToPed(ped, weapon, 250, false, true)
            SetCurrentPedWeapon(ped, weapon, true)
            TaskGuardCurrentPosition(ped, 6.0, 6.0, true)
            SetModelAsNoLongerNeeded(h)
            nets[#nets + 1] = NetworkGetNetworkIdFromEntity(ped)
        end
    end
    TriggerServerEvent('bnd_sweep:server:guardNets', nets)
end)

-- 남은 경비를 미니맵에 빨간 점으로 (안에 있을 때만)
CreateThread(function()
    local group = GetHashKey('BND_SWEEP_GUARDS')
    while true do
        if isIn() and not State.cleared then
            for _, ped in ipairs(GetGamePool('CPed')) do
                if not GuardBlips[ped] and not IsPedAPlayer(ped) and GetPedRelationshipGroupHash(ped) == group and not IsEntityDead(ped) then
                    local b = AddBlipForEntity(ped)
                    SetBlipSprite(b, 270) SetBlipColour(b, 1) SetBlipScale(b, 0.6)
                    GuardBlips[ped] = b
                end
            end
            for ped, b in pairs(GuardBlips) do
                if not DoesEntityExist(ped) or IsEntityDead(ped) then if DoesBlipExist(b) then RemoveBlip(b) end GuardBlips[ped] = nil end
            end
        elseif next(GuardBlips) then clearGuardBlips() end
        Wait(1000)
    end
end)

--------------------------------------------------------------------------------
-- 상자 뒤지기
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_sweep:client:progress', function(seconds)
    if Busy then return end
    Busy = true
    prompt(nil)
    QBCore.Functions.Progressbar('bnd_sweep', '재료 상자 뒤지는 중...', seconds * 1000, false, true,
        { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true },
        { animDict = 'mini@repair', anim = 'fixing_a_ped', flags = 1 }, {}, {},
        function()
            Busy = false
            ClearPedTasks(PlayerPedId())
            TriggerServerEvent('bnd_sweep:server:finish')
        end,
        function()
            Busy = false
            ClearPedTasks(PlayerPedId())
            TriggerServerEvent('bnd_sweep:server:cancel')
        end)
end)

local function syncBoxes(id)
    for i, p in ipairs(Points[id].loot) do
        local want = not State.taken[tostring(i)]
        if want and not Boxes[i] then
            for _, m in ipairs(Config.Sites[id].LootModels) do
                local h = loadModel(m)
                if h then
                    local o = CreateObject(h, p.x + 0.0, p.y + 0.0, p.z - 1.0, false, false, false)
                    SetEntityHeading(o, (p.w or 0.0) + 0.0)
                    PlaceObjectOnGroundProperly(o)
                    FreezeEntityPosition(o, true)
                    SetModelAsNoLongerNeeded(h)
                    Boxes[i] = o
                    break
                end
            end
        elseif not want and Boxes[i] then
            if DoesEntityExist(Boxes[i]) then DeleteEntity(Boxes[i]) end
            Boxes[i] = nil
        end
    end
end

--------------------------------------------------------------------------------
-- 원 표시 · [E]
--------------------------------------------------------------------------------
local function ring(p, r)
    DrawMarker(1, p.x, p.y, p.z - 1.0, 0, 0, 0, 0, 0, 0, r * 2.0, r * 2.0, 0.8, 61, 220, 132, 110, false, false, 2, false, nil, nil, false)
    DrawMarker(2, p.x, p.y, p.z + 0.9, 0, 0, 0, 180.0, 0, 0, 0.4, 0.4, 0.4, 61, 220, 132, 210, true, true, 2, false, nil, nil, false)
end

CreateThread(function()
    local boxAt = 0
    while true do
        local sleep, text, ev, arg = 600, nil, nil, nil
        if Site and State and Points and Points[Site] and not Busy then
            local P = Points[Site]
            local pos = GetEntityCoords(PlayerPedId())
            if not isIn() then
                if next(Boxes) then clearBoxes() end
                local d = #(pos - v3(P.street))
                if d < 100.0 then
                    sleep = 0
                    ring(P.street, 1.5)
                    if d < 2.4 then text, ev = ('[E] 들어가기 (%s)'):format(Config.Sites[Site].label), 'bnd_sweep:server:enter' end
                end
            else
                sleep = 0
                if GetGameTimer() > boxAt then boxAt = GetGameTimer() + 1000 syncBoxes(Site) end
                ring(P.inside, 0.8)
                if State.cleared then
                    for i, p in ipairs(P.loot) do
                        if not State.taken[tostring(i)] then
                            local d = #(pos - v3(p))
                            if d < 25.0 then DrawMarker(2, p.x, p.y, p.z + 0.2, 0, 0, 0, 180.0, 0, 0, 0.25, 0.25, 0.25, 240, 194, 75, 210, true, true, 2, false, nil, nil, false) end
                            if d < 1.8 and not text then text, ev, arg = '[E] 재료 상자 뒤지기', 'bnd_sweep:server:begin', i end
                        end
                    end
                end
                if not text and #(pos - v3(P.inside)) < 1.6 then
                    local rest = State.lootTotal - State.lootTaken
                    text, ev = '[E] 나가기' .. (State.cleared and rest > 0 and (' (안 뒤진 상자 %d개)'):format(rest) or ''), 'bnd_sweep:server:exit'
                end
            end
        end
        prompt(text)
        if ev and IsControlJustReleased(0, 38) then TriggerServerEvent(ev, arg) Wait(500) end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- 관리자: 자리 표시
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_sweep:client:show', function(p)
    Points, Show = p, not Show
    QBCore.Functions.Notify(Show and '소탕 자리 표시를 켰어요.' or '소탕 자리 표시를 껐어요.', 'primary')
end)
CreateThread(function()
    while true do
        if Show and Points then
            local pos = GetEntityCoords(PlayerPedId())
            local function label(p, s, r, g, b)
                if #(pos - v3(p)) > 80.0 then return end
                DrawMarker(28, p.x, p.y, p.z, 0, 0, 0, 0, 0, 0, 0.25, 0.25, 0.25, r, g, b, 160, false, false, 2, false, nil, nil, false)
                if GetResourceState('bnd_label') == 'started' then exports.bnd_label:Text3D(vector3(p.x, p.y, p.z + 0.4), s) end
            end
            for id, P in pairs(Points) do
                local a = Config.Sites[id] and Config.Sites[id].Alias or id
                label(P.street, a .. ' · 건물 앞', 61, 220, 132)
                label(P.inside, a .. ' · 들어오는 자리', 61, 220, 132)
                for i, p in ipairs(P.loot) do label(p, ('재료 상자 #%d'):format(i), 240, 194, 75) end
                for i, p in ipairs(P.guards) do label(p, ('경비 #%d%s%s'):format(i, p.weapon and (' · ' .. p.weapon:gsub('weapon_', '')) or '', p.health and (' · 체력 ' .. p.health) or ''), 255, 91, 77) end
            end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

AddEventHandler('onResourceStop', function(res) if res == GetCurrentResourceName() then cleanup() end end)
