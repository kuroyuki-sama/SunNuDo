local QBCore = exports['qb-core']:GetCoreObject()

local Blip = nil
local Busy = false
local Current = nil
local PromptText = nil

RegisterNetEvent('QBCore:Client:UpdateObject', function()
    QBCore = exports['qb-core']:GetCoreObject()
end)

local function setPrompt(text)
    if PromptText == text then return end
    PromptText = text
    if text then exports['qb-core']:DrawText(text, 'left') else exports['qb-core']:HideText() end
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

CreateThread(function()
    Wait(2000)
    local c = Config.Gym.coords
    Blip = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(Blip, 311)
    SetBlipColour(Blip, 7)
    SetBlipScale(Blip, 0.75)
    SetBlipAsShortRange(Blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('헬스장')
    EndTextCommandSetBlipName(Blip)
    loadGym()
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() SetTimeout(3000, loadGym) end)

--------------------------------------------------------------------------------
-- 맵의 운동 기구에서 운동
--------------------------------------------------------------------------------
local function train(eq, pos)
    Busy = true
    local ped = PlayerPedId()
    -- 맵에 정해진 기구 자리로 들어가서 그 기구 동작을 해요
    TaskUseNearestScenarioToCoordWarp(ped, pos.x, pos.y, pos.z, 2.0, 0)
    QBCore.Functions.Progressbar('bnd_gym', eq.label .. ' 하는 중...', Config.Seconds * 1000, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
    }, {}, {}, {}, function()
        ClearPedTasks(PlayerPedId())
        Busy = false
        TriggerServerEvent('bnd_gym:server:train', eq.stat, 'equipment')
    end, function()
        ClearPedTasks(PlayerPedId())
        Busy = false
    end)
end

-- 주변 기구 찾기 (0.3초마다)
CreateThread(function()
    while true do
        local found = nil
        local ped = PlayerPedId()
        if not Busy and not IsPedInAnyVehicle(ped, false) and not IsEntityDead(ped) then
            local pos = GetEntityCoords(ped)
            for _, eq in ipairs(Config.Equipment) do
                if DoesScenarioOfTypeExistInArea(pos.x, pos.y, pos.z, eq.scenario, 1.5, true) then
                    found = { eq = eq, pos = pos }
                    break
                end
            end
        end
        Current = found
        Wait(300)
    end
end)

CreateThread(function()
    while true do
        if Current and not Busy then
            local stat = Config.Stats[Current.eq.stat]
            setPrompt(('[E] %s (%s)'):format(Current.eq.label, stat.label))
            if IsControlJustReleased(0, 38) then
                local c = Current
                Current = nil
                setPrompt(nil)
                train(c.eq, c.pos)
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
    if Blip then RemoveBlip(Blip) end
    setPrompt(nil)
end)
