local QBCore = exports['qb-core']:GetCoreObject()

local Blips = {}
local Busy = false
local Current = nil     -- 지금 [E] 로 할 수 있는 운동
local Nearby = {}       -- 동그라미를 그릴 운동 자리 (가까운 헬스장만)
local Ground = {}       -- [gi][si] = 땅 높이에 맞춘 자리
local Mats = {}         -- [gi][si] = 매트 오브젝트
local PromptText = nil

RegisterNetEvent('QBCore:Client:UpdateObject', function()
    QBCore = exports['qb-core']:GetCoreObject()
end)

-- 다른 모드의 안내가 떠 있으면 양보해요
local function promptFree()
    local cur = exports['qb-core']:CurrentText()
    return cur == nil or cur == PromptText
end

local function setPrompt(text)
    if PromptText == text then return end
    if text then
        if not promptFree() then return end
        exports['qb-core']:DrawText(text, 'left')
    else
        exports['qb-core']:HideText(PromptText)
    end
    PromptText = text
end

--------------------------------------------------------------------------------
-- 능력치를 GTA 에 적용
--------------------------------------------------------------------------------
local function applyStats(stats)
    for key, def in pairs(Config.Stats) do
        local value = math.max(0, math.min(Config.Max, tonumber(stats[key]) or 0))
        StatSetInt(joaat('MP0_' .. def.gta), value, true)
        StatSetInt(joaat('MP1_' .. def.gta), value, true)
    end
end

RegisterNetEvent('bnd_gym:client:stats', applyStats)

local function loadGym()
    QBCore.Functions.TriggerCallback('bnd_gym:server:info', function(info)
        local stats = {}
        for key, v in pairs(info.stats or {}) do stats[key] = v.value end
        applyStats(stats)
    end)
end

--------------------------------------------------------------------------------
-- 지도 표시 · 매트
--------------------------------------------------------------------------------
local function deleteMats()
    for _, list in pairs(Mats) do
        for _, obj in pairs(list) do
            if DoesEntityExist(obj) then DeleteEntity(obj) end
        end
    end
    Mats = {}
end

local function makeBlips()
    for _, b in ipairs(Blips) do RemoveBlip(b) end
    Blips = {}
    for _, gym in ipairs(Config.Gyms) do
        local c = gym.blip
        if gym.hideBlip then goto continue end
        local b = AddBlipForCoord(c.x, c.y, c.z)
        SetBlipSprite(b, 311)
        SetBlipColour(b, 7)
        SetBlipScale(b, 0.75)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(gym.label or '헬스장')
        EndTextCommandSetBlipName(b)
        Blips[#Blips + 1] = b
        ::continue::
    end
end

-- 관리자가 /gympoint 로 자리를 바꾸면 다시 그려요 (Config 는 cfgsync 가 먼저 바꿔 둬요)
local function refresh(res)
    if res ~= GetCurrentResourceName() then return end
    Ground = {}
    deleteMats()
    makeBlips()
end
RegisterNetEvent('bnd_cfg:set', refresh)
RegisterNetEvent('bnd_cfg:all', refresh)

CreateThread(function()
    Wait(2000)
    makeBlips()
    loadGym()
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() SetTimeout(3000, loadGym) end)

--------------------------------------------------------------------------------
-- 운동 자리: 땅 높이 맞추기 (좌표가 추정값이어도 바닥에 서게)
--------------------------------------------------------------------------------
local function standPos(gi, si, st)
    Ground[gi] = Ground[gi] or {}
    local g = Ground[gi][si]
    if g then return g end
    local p = st.pos
    local found, gz = GetGroundZFor_3dCoord(p.x, p.y, p.z + 3.0, false)
    if found and math.abs(gz - (p.z - 1.0)) < 5.0 then
        g = vector4(p.x, p.y, gz + 1.0, p.w)
        Ground[gi][si] = g
        return g
    end
    return p -- 아직 주변이 안 불러와졌으면 다음에 다시 맞춰요
end

local function spawnMat(gi, si, pos)
    if Config.MatModel == '' then return end
    Mats[gi] = Mats[gi] or {}
    if Mats[gi][si] then return end
    local model = joaat(Config.MatModel)
    if not IsModelInCdimage(model) then return end
    RequestModel(model)
    local timeout = GetGameTimer() + 3000
    while not HasModelLoaded(model) and GetGameTimer() < timeout do Wait(10) end
    if not HasModelLoaded(model) then return end
    local obj = CreateObjectNoOffset(model, pos.x, pos.y, pos.z - 1.0, false, false, false)
    SetEntityHeading(obj, pos.w)
    PlaceObjectOnGroundProperly(obj)
    FreezeEntityPosition(obj, true)
    SetEntityCollision(obj, false, false)
    SetModelAsNoLongerNeeded(model)
    Mats[gi][si] = obj
end

--------------------------------------------------------------------------------
-- 운동하기
--------------------------------------------------------------------------------
-- 미니게임: 화면(html)이 고리를 그리고 판정 · 여기서는 E 를 읽어서 넘겨줘요 (진행 바의 X 취소가 그대로 되게 화면에 포커스 안 줌)
local Mini = nil   -- { hits } (끝나면) · 운동 중이면 {}
RegisterNUICallback('result', function(d, cb) if Mini then Mini.hits = tonumber(d.hits) or 0 end cb(1) end)

local function miniStart()
    local M = Config.Minigame
    Mini = {}
    local span = Config.Seconds * 1000 - 1500 - M.ShrinkMs - M.GoodMs   -- 운동 시간 안에 다 끝나게
    SendNUIMessage({ action = 'start', rounds = M.Rounds, need = M.Need, shrink = M.ShrinkMs, perfect = M.PerfectMs, good = M.GoodMs,
        first = 1500, gap = math.floor(span / math.max(M.Rounds - 1, 1)) })
    CreateThread(function()
        while Busy and Mini do
            DisableControlAction(0, 38, true)   -- E 가 다른 상호작용을 안 누르게
            if IsDisabledControlJustPressed(0, 38) then SendNUIMessage({ action = 'press' }) end
            Wait(0)
        end
    end)
end

local function finishTraining(ok, payload)
    ClearPedTasks(PlayerPedId())
    Busy = false
    SendNUIMessage({ action = 'stop' })
    local good = Mini and (Mini.hits or 0) >= Config.Minigame.Need
    Mini = nil
    if ok then
        payload[5] = good   -- (stat, kind, gi, si, good)
        TriggerServerEvent('bnd_gym:server:train', table.unpack(payload, 1, 5))
    end
end

local function progress(label, payload)
    miniStart()
    QBCore.Functions.Progressbar('bnd_gym', label .. ' 하는 중...', Config.Seconds * 1000, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
    }, {}, {}, {}, function() finishTraining(true, payload) end, function() finishTraining(false) end)
end

-- 운동 동작이 캐릭터를 순간이동시키면 게임이 '건물 안 방'을 잊어서 실내(헬스장 맵)가 안 보여요
--   → 운동 시작 전 방을 기억해 두고 운동하는 동안 그 방에 다시 넣어 줘요
local function keepRoom()
    local ped = PlayerPedId()
    local int, room = GetInteriorFromEntity(ped), GetRoomKeyFromEntity(ped)
    if int == 0 or room == 0 then return end
    CreateThread(function()
        local untilAt = GetGameTimer() + 1500
        while Busy and GetGameTimer() < untilAt do
            ForceRoomForEntity(ped, int, room)
            ForceRoomForGameViewport(int, room)
            Wait(100)
        end
    end)
end

-- 맵에 원래 있는 기구 (머슬 비치 등)
local function trainEquipment(eq, pos)
    Busy = true
    keepRoom()
    TaskUseNearestScenarioToCoordWarp(PlayerPedId(), pos.x, pos.y, pos.z, 2.0, 0)
    progress(eq.label, { eq.stat, 'equipment' })
end

-- 헬스장 운동 자리
local function trainStation(c)
    Busy = true
    local p = c.pos
    keepRoom()
    TaskStartScenarioAtPosition(PlayerPedId(), c.def.scenario, p.x, p.y, p.z, p.w, 0, false, true)
    progress(c.def.label, { c.def.stat, 'station', c.gi, c.si })
end

--------------------------------------------------------------------------------
-- 주변 찾기 (0.3초마다)
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local found, near = nil, {}
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local alive = not IsEntityDead(ped) and not IsPedInAnyVehicle(ped, false)

        for gi, gym in ipairs(Config.Gyms) do
            local b = gym.blip
            local d = #(pos - vector3(b.x, b.y, b.z))
            if d < 60.0 then
                for si, st in ipairs(gym.stations or {}) do
                    local def = Config.StationTypes[st.type]
                    if def then
                        local sp = standPos(gi, si, st)
                        near[#near + 1] = sp
                        if def.mat and gym.mats ~= false then spawnMat(gi, si, sp) end
                        if alive and not Busy and not found and #(pos - vector3(sp.x, sp.y, sp.z)) < Config.StationRadius then
                            found = { kind = 'station', def = def, gi = gi, si = si, pos = sp, label = def.label, stat = def.stat }
                        end
                    end
                end
            elseif d > 90.0 and Mats[gi] then
                for _, obj in pairs(Mats[gi]) do if DoesEntityExist(obj) then DeleteEntity(obj) end end
                Mats[gi] = nil
            end
        end

        if alive and not Busy and not found then
            for _, eq in ipairs(Config.Equipment) do
                if DoesScenarioOfTypeExistInArea(pos.x, pos.y, pos.z, eq.scenario, 1.5, true) then
                    found = { kind = 'equipment', eq = eq, pos = pos, label = eq.label, stat = eq.stat }
                    break
                end
            end
        end

        Current, Nearby = found, near
        Wait(300)
    end
end)

-- 바닥 동그라미
CreateThread(function()
    while true do
        if #Nearby > 0 and not Busy then
            for _, p in ipairs(Nearby) do
                DrawMarker(25, p.x, p.y, p.z - 0.97, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.2, 1.2, 1.0, 255, 140, 0, 120, false, false, 2, false, nil, nil, false)
            end
            Wait(0)
        else
            Wait(500)
        end
    end
end)

-- [E] 안내
CreateThread(function()
    while true do
        if Current and not Busy then
            local stat = Config.Stats[Current.stat]
            setPrompt(('[E] %s (%s)'):format(Current.label, stat and stat.label or ''))
            if PromptText and IsControlJustReleased(0, 38) then
                local c = Current
                Current = nil
                setPrompt(nil)
                if c.kind == 'station' then trainStation(c) else trainEquipment(c.eq, c.pos) end
                Wait(500)
            end
            Wait(0)
        else
            setPrompt(nil)
            Wait(250)
        end
    end
end)

-- 폐활량: 물속 잠수
CreateThread(function()
    local under = 0
    while true do
        Wait(1000)
        if IsPedSwimmingUnderWater(PlayerPedId()) then
            under = under + 1
            if under >= Config.SwimSeconds then
                under = 0
                TriggerServerEvent('bnd_gym:server:train', 'lung', 'swim')
            end
        end
    end
end)

--------------------------------------------------------------------------------
-- /gym : 내 능력치 보기
--------------------------------------------------------------------------------
RegisterCommand('gym', function()
    QBCore.Functions.TriggerCallback('bnd_gym:server:info', function(info)
        local parts = {}
        for key, def in pairs(Config.Stats) do
            local v = (info.stats or {})[key] or { value = 0, today = 0 }
            parts[#parts + 1] = ('%s %d (오늘 +%d)'):format(def.label, v.value, v.today)
        end
        table.sort(parts)
        QBCore.Functions.Notify(table.concat(parts, ' · '), 'primary', 8000)
    end)
end, false)

CreateThread(function()
    TriggerEvent('chat:addSuggestion', '/gym', '내 체력 · 근력 · 폐활량 보기')
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    for _, b in ipairs(Blips) do RemoveBlip(b) end
    deleteMats()
    setPrompt(nil)
end)
