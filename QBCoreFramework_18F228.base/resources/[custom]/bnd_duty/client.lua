local QBCore = exports['qb-core']:GetCoreObject()

local wearing = nil      -- 지금 입은 근무복 직업 이름 (nil = 내 옷)
local readyAt = 0        -- 접속 직후에는 원래 옷이 다 입혀질 때까지 기다려요
local lastKey = ''

local function pd() return QBCore.Functions.GetPlayerData() or {} end

--------------------------------------------------------------------------------
-- 근무복
--------------------------------------------------------------------------------
local function playChange()
    if not Config.ChangeAnim then return end
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then return end
    local dict = 'clothingshirt'
    RequestAnimDict(dict)
    local t = GetGameTimer() + 1500
    while not HasAnimDictLoaded(dict) and GetGameTimer() < t do Wait(10) end
    if HasAnimDictLoaded(dict) then
        TaskPlayAnim(ped, dict, 'try_shirt_positive_d', 4.0, 4.0, 1600, 48, 0, false, false, false)
        Wait(900)
    end
end

local function uniformFor(job)
    local u = Config.Uniforms[job]
    if not u then return nil end
    local ped = PlayerPedId()
    if IsPedModel(ped, GetHashKey('mp_m_freemode_01')) then return u.male end
    if IsPedModel(ped, GetHashKey('mp_f_freemode_01')) then return u.female end
    return nil   -- 스토리 캐릭터(마이클 등) · NPC 모델은 옷 부위 번호가 달라서 근무복을 입힐 수 없어요
end

local warned = false
local function wear(job)
    local u = uniformFor(job)
    if not u then
        if not warned then
            warned = true
            print(('[bnd_duty] 근무복을 못 입혀요: 캐릭터 모델이 기본 남/여 캐릭터가 아니에요 (모델 %s)'):format(GetEntityModel(PlayerPedId())))
            QBCore.Functions.Notify('지금 캐릭터는 기본 남/여 캐릭터가 아니라서(스토리 캐릭터 · NPC 모델) 근무복을 입을 수 없어요. 캐릭터를 기본 남/여로 다시 만들면 입을 수 있어요.', 'error', 9000)
        end
        return false
    end
    print(('[bnd_duty] %s 근무복 입기'):format(job))
    playChange()
    local ped = PlayerPedId()
    for slot, v in pairs(u.c or {}) do SetPedComponentVariation(ped, tonumber(slot), v[1], v[2] or 0, 0) end
    for slot, v in pairs(u.p or {}) do
        if v[1] < 0 then ClearPedProp(ped, tonumber(slot)) else SetPedPropIndex(ped, tonumber(slot), v[1], v[2] or 0, true) end
    end
    wearing = job
    return true
end

local function takeOff()
    if not wearing then return end
    wearing = nil
    playChange()
    -- 저장된 내 옷(캐릭터 외형)을 다시 불러와요
    TriggerServerEvent('qb-clothes:loadPlayerSkin')
end

--------------------------------------------------------------------------------
-- 상태 확인 (1초마다)
--------------------------------------------------------------------------------
local function update()
    if not LocalPlayer.state.isLoggedIn then
        if lastKey ~= '' then SendNUIMessage({ action = 'badge', show = false }) lastKey = '' end
        return
    end
    local job = pd().job or {}
    local cfg = Config.Jobs[job.name or '']
    local on = job.onduty == true

    -- 왼쪽 위 표시
    local key = ('%s|%s|%s|%s'):format(job.name or '', tostring(on), job.grade and job.grade.name or '', tostring(Config.ShowBadge))
    if key ~= lastKey then
        lastKey = key
        if cfg and Config.ShowBadge then
            SendNUIMessage({ action = 'badge', show = true, on = on, job = cfg.label, grade = job.grade and job.grade.name or '',
                color = cfg.color, dark = cfg.dark == true })
        else
            SendNUIMessage({ action = 'badge', show = false })
        end
    end

    -- 근무복
    if not Config.UseUniforms or GetGameTimer() < readyAt then return end
    if wearing and (wearing ~= job.name or not on) then
        takeOff()
    elseif on and not wearing and Config.Uniforms[job.name or ''] then
        if wear(job.name) then QBCore.Functions.Notify(('%s 근무복으로 갈아입었어요.'):format(cfg and cfg.label or ''), 'primary', 3000) end
    end
end

CreateThread(function()
    readyAt = GetGameTimer() + 6000
    while true do
        update()
        Wait(1000)
    end
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    wearing = nil
    readyAt = GetGameTimer() + 6000    -- 원래 옷이 먼저 입혀지게
end)
-- 출근 · 퇴근 · 직업이 바뀌면 바로 확인 (1초 기다리지 않게)
RegisterNetEvent('QBCore:Client:OnJobUpdate', function() SetTimeout(200, update) end)
RegisterNetEvent('QBCore:Client:SetDuty', function() SetTimeout(200, update) end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    wearing = nil
    SendNUIMessage({ action = 'badge', show = false })
    lastKey = ''
end)

-- 원래 옷을 다시 불러오면(옷 가게 · 캐릭터 다시 불러오기) 근무 중이면 근무복을 다시 입혀요
RegisterNetEvent('qb-clothes:loadSkin', function()
    if wearing then
        local job = wearing
        wearing = nil
        SetTimeout(1500, function()
            local j = pd().job or {}
            if j.name == job and j.onduty then wear(job) end
        end)
    end
end)

-- 근무복 다시 입기 / 벗기 (옷이 꼬였을 때)
RegisterCommand('uniform', function()
    local job = pd().job or {}
    local ped = PlayerPedId()
    local info = ('직업 %s · %s · 근무복 %s · 입은 상태 %s · 모델 %s'):format(tostring(job.name), job.onduty and '근무 중' or '퇴근',
        Config.Uniforms[job.name or ''] and '있음' or '없음', wearing and '근무복' or '내 옷',
        IsPedModel(ped, GetHashKey('mp_m_freemode_01')) and '기본 남자' or IsPedModel(ped, GetHashKey('mp_f_freemode_01')) and '기본 여자' or tostring(GetEntityModel(ped)))
    print('[bnd_duty] ' .. info)
    if not (job.onduty and Config.Uniforms[job.name or '']) then
        return QBCore.Functions.Notify(info, 'error', 8000)
    end
    -- 근무 중이면 근무복을 다시 입혀요 (꼬였을 때 다시 맞추기)
    wearing = nil
    warned = false
    if wear(job.name) then
        QBCore.Functions.Notify('근무복을 다시 입었어요.', 'success', 4000)
    else
        QBCore.Functions.Notify('근무복을 못 입혔어요 · ' .. info, 'error', 8000)
    end
end, false)
RegisterCommand('uniformoff', function()
    if not wearing then return QBCore.Functions.Notify('근무복을 입고 있지 않아요.', 'primary') end
    takeOff()
    QBCore.Functions.Notify('내 옷으로 갈아입었어요. (다시 입기: /uniform)', 'primary')
end, false)
TriggerEvent('chat:addSuggestion', '/uniformoff', '근무복 벗기')
TriggerEvent('chat:addSuggestion', '/uniform', '근무복 다시 입기 (출근 중일 때) · 상태 보기')
