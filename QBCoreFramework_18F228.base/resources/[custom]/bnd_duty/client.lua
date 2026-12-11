local QBCore = exports['qb-core']:GetCoreObject()

local wearingJob = nil
local readyAt = 0
local lastKey = ''
local warned = false

local function pd() return QBCore.Functions.GetPlayerData() or {} end

local function genderKey()
    local ped = PlayerPedId()
    if IsPedModel(ped, GetHashKey('mp_f_freemode_01')) then return 'female' end
    if IsPedModel(ped, GetHashKey('mp_m_freemode_01')) then return 'male' end
    return nil
end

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

local function resolveOutfit(jobName)
    local gender = genderKey()
    if not gender then return nil end
    local jobBlock = Config.Uniforms[jobName]
    if type(jobBlock) ~= 'table' then return nil end
    local block = jobBlock[gender]
    if type(block) ~= 'table' or type(block.outfitData) ~= 'table' then return nil end
    return block
end

local function applyOutfitDirect(data)
    local ped = PlayerPedId()
    local function comp(key, slot)
        local v = data[key]
        if v then SetPedComponentVariation(ped, slot, tonumber(v.item) or 0, tonumber(v.texture) or 0, 0) end
    end
    comp('mask', 1)
    comp('arms', 3)
    comp('pants', 4)
    comp('bag', 5)
    comp('shoes', 6)
    comp('accessory', 7)
    comp('t-shirt', 8)
    comp('vest', 9)
    comp('decals', 10)
    comp('torso2', 11)
    for key, prop in pairs({ hat = 0, glass = 1, ear = 2 }) do
        local v = data[key]
        if v then
            local item = tonumber(v.item) or -1
            local tex = tonumber(v.texture) or 0
            if item ~= -1 and item ~= 0 then SetPedPropIndex(ped, prop, item, tex, true) else ClearPedProp(ped, prop) end
        end
    end
end

local function outfitLooksApplied(data)
    local ped = PlayerPedId()
    local checks = {
        pants = {slot=4}, arms={slot=3}, ['t-shirt']={slot=8}, vest={slot=9}, torso2={slot=11}, shoes={slot=6},
    }
    local checked = 0
    for key, meta in pairs(checks) do
        local v = data[key]
        if v and tonumber(v.item) ~= nil then
            checked = checked + 1
            if GetPedDrawableVariation(ped, meta.slot) ~= tonumber(v.item) or GetPedTextureVariation(ped, meta.slot) ~= (tonumber(v.texture) or 0) then
                return false
            end
        end
    end
    return checked >= 2
end

local function warnModel()
    if warned then return end
    warned = true
    local model = GetEntityModel(PlayerPedId())
    print(('[bnd_duty] 근무복을 못 입혀요: 기본 남/여 freemode 모델이 아니에요 (%s)'):format(model))
    QBCore.Functions.Notify('현재 캐릭터 모델에는 직업 근무복을 적용할 수 없어요. 기본 남/여 캐릭터로 바꿔 주세요.', 'error', 8000)
end

local function wear(jobName, silent)
    local outfit = resolveOutfit(jobName)
    if not outfit then
        if not genderKey() then warnModel() end
        return false
    end

    playChange()
    local data = outfit.outfitData
    local ok, err = pcall(function()
        TriggerEvent('qb-clothing:client:loadOutfit', {
            outfitName = outfit.label,
            outfitData = data,
        })
    end)

    -- qb-clothing 적용 이벤트가 아직 초기화되지 않았거나 예외가 생긴 경우에도
    -- 같은 OutfitData를 사용해 즉시 복구해서 근무 시스템 전체가 멈추지 않게 해요.
    Wait(100)
    if not ok or not outfitLooksApplied(data) then
        print(('[bnd_duty] qb-clothing 적용 확인 실패(%s) -> 동일 OutfitData 직접 재적용'):format(err and tostring(err) or '검증 불일치'))
        applyOutfitDirect(data)
    end

    wearingJob = jobName
    local cfg = Config.Jobs[jobName]
    print(('[bnd_duty] %s 근무복 적용 (qb-clothing OutfitData)'):format(jobName))
    if not silent then
        QBCore.Functions.Notify(('%s 근무복으로 갈아입었어요.'):format(outfit.label or (cfg and cfg.label) or jobName), 'success', 3000)
    end
    return true
end

local function takeOff()
    if not wearingJob then return end
    wearingJob = nil
    playChange()
    TriggerServerEvent('qb-clothes:loadPlayerSkin')
end

local function update()
    if not LocalPlayer.state.isLoggedIn then
        if lastKey ~= '' then
            SendNUIMessage({ action = 'badge', show = false })
            lastKey = ''
        end
        return
    end

    local job = pd().job or {}
    local jobName = job.name or ''
    local cfg = Config.Jobs[jobName]
    local on = job.onduty == true

    -- 좌상단 근무 상태는 근무복 적용 여부와 완전히 독립적으로 항상 갱신해요.
    local key = ('%s|%s|%s|%s'):format(jobName, tostring(on), job.grade and job.grade.name or '', tostring(Config.ShowBadge))
    if key ~= lastKey then
        lastKey = key
        SendNUIMessage({
            action = 'badge',
            show = cfg ~= nil and Config.ShowBadge == true,
            on = on,
            job = cfg and cfg.label or '',
            grade = job.grade and job.grade.name or '',
            color = cfg and cfg.color or '#555',
            dark = cfg and cfg.dark == true or false,
        })
    end

    if not Config.UseUniforms or GetGameTimer() < readyAt then return end

    if wearingJob and (wearingJob ~= jobName or not on) then
        takeOff()
        return
    end

    if on and not wearingJob and Config.Uniforms[jobName] then
        wear(jobName, false)
    end
end

CreateThread(function()
    readyAt = GetGameTimer() + 6000
    while true do
        local ok, err = pcall(update)
        if not ok then print(('[bnd_duty] update 오류: %s'):format(tostring(err))) end
        Wait(1000)
    end
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    wearingJob = nil
    readyAt = GetGameTimer() + 6000
    lastKey = ''
end)

RegisterNetEvent('QBCore:Client:OnJobUpdate', function()
    SetTimeout(200, function() pcall(update) end)
end)
RegisterNetEvent('QBCore:Client:SetDuty', function()
    SetTimeout(200, function() pcall(update) end)
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    wearingJob = nil
    SendNUIMessage({ action = 'badge', show = false })
    lastKey = ''
end)

RegisterNetEvent('qb-clothes:loadSkin', function()
    if not wearingJob then return end
    local jobName = wearingJob
    wearingJob = nil
    SetTimeout(1500, function()
        local j = pd().job or {}
        if j.name == jobName and j.onduty then
            pcall(wear, jobName, true)
        end
    end)
end)

RegisterCommand('uniform', function()
    local job = pd().job or {}
    if not (job.onduty and Config.Uniforms[job.name or '']) then
        return QBCore.Functions.Notify(('직업 %s · %s · 근무복 %s'):format(tostring(job.name), job.onduty and '근무 중' or '퇴근', Config.Uniforms[job.name or ''] and '있음' or '없음'), 'error', 5000)
    end
    wearingJob = nil
    warned = false
    if not wear(job.name, false) then
        QBCore.Functions.Notify('근무복을 적용하지 못했어요.', 'error', 5000)
    end
end, false)

RegisterCommand('uniformoff', function()
    if not wearingJob then
        return QBCore.Functions.Notify('근무복을 입고 있지 않아요.', 'primary')
    end
    takeOff()
    QBCore.Functions.Notify('내 옷으로 갈아입었어요.', 'primary')
end, false)

TriggerEvent('chat:addSuggestion', '/uniformoff', '근무복 벗기')
TriggerEvent('chat:addSuggestion', '/uniform', '근무복 다시 입기 · 상태 보기')
