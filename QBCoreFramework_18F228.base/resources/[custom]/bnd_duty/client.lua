local QBCore = exports['qb-core']:GetCoreObject()

local wearingJob = nil
local wearingStyle = nil
local readyAt = 0
local lastKey = ''
local warned = false
local pickerOpen = false
local selectedStyle = {}

local function pd() return QBCore.Functions.GetPlayerData() or {} end

local function isFreemode(ped)
    return IsPedModel(ped, GetHashKey('mp_m_freemode_01')) or IsPedModel(ped, GetHashKey('mp_f_freemode_01'))
end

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

local function outfitFor(job, style)
    local g = genderKey()
    if not g then return nil end
    local block = Config.Uniforms[job]
    if not block then return nil end
    if job == 'traffic' then
        style = style or selectedStyle.traffic or Config.UniformChoiceOrder[1]
        return block[g] and block[g][style], style
    end
    return block[g], nil
end

local function applyComponent(ped, slot, v)
    slot, v = tonumber(slot), v or {}
    if not slot or type(v) ~= 'table' then return end
    local drawable = tonumber(v[1]) or 0
    local texture = tonumber(v[2]) or 0
    local maxDraw = GetNumberOfPedDrawableVariations(ped, slot)
    if maxDraw and maxDraw > 0 then
        drawable = math.max(0, math.min(drawable, maxDraw - 1))
        local maxTex = GetNumberOfPedTextureVariations(ped, slot, drawable)
        if maxTex and maxTex > 0 then texture = math.max(0, math.min(texture, maxTex - 1)) else texture = 0 end
    end
    SetPedComponentVariation(ped, slot, drawable, texture, 0)
end

local function applyProp(ped, slot, v)
    slot, v = tonumber(slot), v or {}
    if not slot then return end
    local drawable = tonumber(v[1]) or -1
    local texture = tonumber(v[2]) or 0
    if drawable < 0 then
        ClearPedProp(ped, slot)
        return
    end
    local maxDraw = GetNumberOfPedPropDrawableVariations(ped, slot)
    if maxDraw and maxDraw > 0 then
        drawable = math.max(0, math.min(drawable, maxDraw - 1))
        local maxTex = GetNumberOfPedPropTextureVariations(ped, slot, drawable)
        if maxTex and maxTex > 0 then texture = math.max(0, math.min(texture, maxTex - 1)) else texture = 0 end
    end
    SetPedPropIndex(ped, slot, drawable, texture, true)
end

local function warnModel()
    if warned then return end
    warned = true
    local model = GetEntityModel(PlayerPedId())
    print(('[bnd_duty] 근무복을 못 입혀요: 기본 남/여 freemode 모델이 아니에요 (%s)'):format(model))
    QBCore.Functions.Notify('현재 캐릭터 모델에는 근무복을 적용할 수 없어요. 기본 남/여 캐릭터로 바꿔 주세요.', 'error', 8000)
end

local function wear(job, style, silent)
    if not isFreemode(PlayerPedId()) then warnModel() return false end
    local u, resolvedStyle = outfitFor(job, style)
    if not u then return false end
    print(('[bnd_duty] %s 근무복 입기%s'):format(job, resolvedStyle and (' [' .. resolvedStyle .. ']') or ''))
    playChange()
    local ped = PlayerPedId()
    for slot, v in pairs(u.c or {}) do applyComponent(ped, slot, v) end
    for slot, v in pairs(u.p or {}) do applyProp(ped, slot, v) end
    wearingJob = job
    wearingStyle = resolvedStyle
    if job == 'traffic' and resolvedStyle and Config.RememberStyle then selectedStyle.traffic = resolvedStyle end
    if not silent then
        local cfg = Config.Jobs[job]
        local label = (u.label or cfg and cfg.label or job)
        QBCore.Functions.Notify(('%s 근무복으로 갈아입었어요.'):format(label), 'success', 3000)
    end
    return true
end

local function closePicker()
    if not pickerOpen then return end
    pickerOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function openPicker(job)
    if pickerOpen then return end
    if not Config.ShowStylePickerFor[job] then return false end
    pickerOpen = true
    SetNuiFocus(true, true)
    SendNUIMessage({
        action = 'open',
        job = job,
        title = '교통공사 근무복 선택',
        current = selectedStyle.traffic,
        options = {
            { id = 'hi_vis', title = Config.UniformChoiceLabels.hi_vis, desc = '현장 작업·정비 업무에 어울리는 형광조끼 스타일이에요.', icon = 'V' },
            { id = 'taxi', title = Config.UniformChoiceLabels.taxi, desc = '택시 운행·승객 응대에 어울리는 단정한 스타일이에요.', icon = 'T' },
        },
    })
    return true
end

local function takeOff()
    if not wearingJob then return end
    closePicker()
    wearingJob = nil
    wearingStyle = nil
    playChange()
    TriggerServerEvent('qb-clothes:loadPlayerSkin')
end

local function update()
    if not LocalPlayer.state.isLoggedIn then
        closePicker()
        if lastKey ~= '' then SendNUIMessage({ action = 'badge', show = false }) lastKey = '' end
        return
    end

    local job = pd().job or {}
    local jobName = job.name or ''
    local cfg = Config.Jobs[jobName]
    local on = job.onduty == true

    local key = ('%s|%s|%s|%s'):format(jobName, tostring(on), job.grade and job.grade.name or '', tostring(Config.ShowBadge))
    if key ~= lastKey then
        lastKey = key
        if cfg and Config.ShowBadge then
            SendNUIMessage({ action = 'badge', show = true, on = on, job = cfg.label, grade = job.grade and job.grade.name or '',
                color = cfg.color, dark = cfg.dark == true })
        else
            SendNUIMessage({ action = 'badge', show = false })
        end
    end

    if not Config.UseUniforms or GetGameTimer() < readyAt then return end

    if wearingJob and (wearingJob ~= jobName or not on) then
        takeOff()
        return
    end

    if not on or not Config.Uniforms[jobName] then return end

    if jobName == 'traffic' then
        if not wearingJob and not pickerOpen then
            local chosen = Config.RememberStyle and selectedStyle.traffic or nil
            if chosen then
                wear(jobName, chosen)
            else
                openPicker(jobName)
            end
        end
    elseif not wearingJob then
        wear(jobName)
    end
end

CreateThread(function()
    readyAt = GetGameTimer() + 6000
    while true do
        update()
        Wait(1000)
    end
end)

RegisterNUICallback('select', function(data, cb)
    cb({ ok = true })
    local job = pd().job or {}
    if job.name ~= 'traffic' or not job.onduty then closePicker() return end
    local style = tostring(data.style or '')
    if style ~= 'hi_vis' and style ~= 'taxi' then closePicker() return end
    selectedStyle.traffic = style
    closePicker()
    wear('traffic', style)
end)

RegisterNUICallback('close', function(_, cb)
    cb({ ok = true })
    closePicker()
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    wearingJob = nil
    wearingStyle = nil
    if not Config.RememberStyle then selectedStyle.traffic = nil end
    closePicker()
    readyAt = GetGameTimer() + 6000
end)

RegisterNetEvent('QBCore:Client:OnJobUpdate', function()
    if not Config.RememberStyle then selectedStyle.traffic = nil end
    SetTimeout(200, update)
end)

RegisterNetEvent('QBCore:Client:SetDuty', function()
    SetTimeout(200, update)
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    wearingJob = nil
    wearingStyle = nil
    selectedStyle = {}
    closePicker()
    SendNUIMessage({ action = 'badge', show = false })
    lastKey = ''
end)

RegisterNetEvent('qb-clothes:loadSkin', function()
    if not wearingJob then return end
    local job, style = wearingJob, wearingStyle
    wearingJob = nil
    wearingStyle = nil
    SetTimeout(1500, function()
        local j = pd().job or {}
        if j.name == job and j.onduty then wear(job, style, true) end
    end)
end)

RegisterCommand('uniform', function()
    local job = pd().job or {}
    local ped = PlayerPedId()
    local g = genderKey() or 'unknown'
    local current = wearingJob and (wearingStyle and ('근무복/' .. wearingStyle) or '근무복') or '내 옷'
    local info = ('직업 %s · %s · 현재 %s · 모델 %s'):format(tostring(job.name), job.onduty and '근무 중' or '퇴근', current,
        g == 'male' and '기본 남자' or g == 'female' and '기본 여자' or tostring(GetEntityModel(ped)))
    print('[bnd_duty] ' .. info)

    if not (job.onduty and Config.Uniforms[job.name or '']) then
        return QBCore.Functions.Notify(info, 'error', 7000)
    end

    if job.name == 'traffic' then
        if openPicker('traffic') then return end
    end

    wearingJob = nil
    wearingStyle = nil
    warned = false
    if wear(job.name, nil, false) then
        QBCore.Functions.Notify('근무복을 다시 입었어요.', 'primary', 3000)
    else
        QBCore.Functions.Notify('근무복을 못 입혔어요 · ' .. info, 'error', 8000)
    end
end, false)

RegisterCommand('uniformoff', function()
    if not wearingJob then return QBCore.Functions.Notify('근무복을 입고 있지 않아요.', 'primary') end
    takeOff()
    QBCore.Functions.Notify('내 옷으로 갈아입었어요. (다시 입기: /uniform)', 'primary')
end, false)

TriggerEvent('chat:addSuggestion', '/uniformoff', '근무복 벗기')
TriggerEvent('chat:addSuggestion', '/uniform', '근무복 다시 입기 · 교통공사 근무복 선택')
