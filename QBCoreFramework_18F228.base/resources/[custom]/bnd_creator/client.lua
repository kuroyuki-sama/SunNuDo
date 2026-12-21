local QBCore = exports['qb-core']:GetCoreObject()
-- 서버(qb-clothing)가 보내는 저장된 모습을 받으려면 이 리소스에서도 등록해야 해요 (안 하면 옷가게 · 미용실이 기본 옷으로 시작해요)
RegisterNetEvent('qb-clothes:loadSkin')

--[[
    선누도 캐릭터 커스터마이징
    · 처음 캐릭터를 만들면 bnd_start 가 열어 줘요 (TriggerEvent('bnd_creator:client:open', true))
    · 관리자는 /creator 로 언제든 열 수 있어요
    · 저장은 qb-clothing 과 똑같은 모양이라, 접속할 때 옷 · 얼굴이 그대로 불러와져요
]]

local OPEN, FIRST = false, false
local SHOP = nil      -- 옷가게 · 미용실 { title, tabs }
local skin = nil       -- qb-clothing 모양의 데이터
local cam, camMode = nil, 'body'
local heading = 0.0

-- 기본 옷: 겹쳐 입지 않는 깔끔한 조합 (속옷 칸은 "없음")
local NONE_UNDER = { m = 15, f = 14 }
local BASE = {
    m = { arms = 0, ['t-shirt'] = 15, torso2 = 0, pants = 1, shoes = 1, vest = 0, bag = 0, accessory = 0, decals = 0, mask = 0 },
    f = { arms = 0, ['t-shirt'] = 14, torso2 = 0, pants = 0, shoes = 0, vest = 0, bag = 0, accessory = 0, decals = 0, mask = 0 },
}

local FEATURES = { 'nose_0', 'nose_1', 'nose_2', 'nose_3', 'nose_4', 'nose_5', 'eyebrown_high', 'eyebrown_forward', 'cheek_1', 'cheek_2', 'cheek_3',
    'eye_opening', 'lips_thickness', 'jaw_bone_width', 'jaw_bone_back_lenght', 'chimp_bone_lowering', 'chimp_bone_lenght', 'chimp_bone_width', 'chimp_hole', 'neck_thikness' }
local COMP = { arms = 3, ['t-shirt'] = 8, torso2 = 11, pants = 4, vest = 9, shoes = 6, bag = 5, accessory = 7, decals = 10, mask = 1, hair = 2 }
local PROP = { hat = 0, glass = 1, ear = 2, watch = 6, bracelet = 7 }
local OVER = { eyebrows = 2, beard = 1, blush = 5, lipstick = 8, makeup = 4, ageing = 3, moles = 9 }

local function e(item, texture) return { item = item, texture = texture or 0, defaultItem = item, defaultTexture = texture or 0 } end

local function newSkin(g)
    local s = {
        face = e(0, 0), face2 = e(21, 0), facemix = { shapeMix = 0.5, skinMix = 0.5, defaultShapeMix = 0.5, defaultSkinMix = 0.5 },
        hair = e(g == 'f' and 4 or 2, 0), eyebrows = e(0, 1), beard = e(-1, 1), blush = e(-1, 1), lipstick = e(-1, 1), makeup = e(-1, 1),
        ageing = e(-1, 0), moles = e(0, 0), eye_color = e(-1, 0),
        hat = e(-1, 0), glass = e(0, 0), ear = e(-1, 0), watch = e(-1, 0), bracelet = e(-1, 0),
    }
    for k, v in pairs(BASE[g]) do s[k] = e(v, 0) end
    for _, f in ipairs(FEATURES) do s[f] = e(0, 0) end
    return s
end

local function gender() return GetEntityModel(PlayerPedId()) == GetHashKey('mp_f_freemode_01') and 'f' or 'm' end
local function isFreemode()
    local ped = PlayerPedId()
    return IsPedModel(ped, GetHashKey('mp_m_freemode_01')) or IsPedModel(ped, GetHashKey('mp_f_freemode_01'))
end

-- 기본 남/여 캐릭터 모델로 바꾸기
--   (FiveM 기본 캐릭터는 마이클 같은 스토리 캐릭터라서, 그대로 두면 옷 · 얼굴 꾸미기가 안 되고 근무복도 못 입어요)
local function setFreemode(g)
    local name = g == 'f' and 'mp_f_freemode_01' or 'mp_m_freemode_01'
    local hash = GetHashKey(name)
    if IsPedModel(PlayerPedId(), hash) then return false end
    RequestModel(hash)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(10) end
    if not HasModelLoaded(hash) then return false end
    local ped = PlayerPedId()
    local hp, armor = GetEntityHealth(ped), GetPedArmour(ped)
    SetPlayerModel(PlayerId(), hash)
    SetModelAsNoLongerNeeded(hash)
    ped = PlayerPedId()
    SetPedDefaultComponentVariation(ped)
    SetPedHeadBlendData(ped, 0, 21, 0, 0, 0, 0, 0.5, 0.5, 0.0, false)
    if hp > 100 then SetEntityHealth(ped, hp) end
    SetPedArmour(ped, armor)
    return true
end

local function charGender()
    local pd = QBCore.Functions.GetPlayerData() or {}
    return ((pd.charinfo or {}).gender == 1) and 'f' or 'm'
end

-- 지금 데이터를 캐릭터에 입히기 (qb-clothing 이 불러올 때와 같은 방법)
local function apply()
    TriggerEvent('qb-clothing:client:loadPlayerClothing', skin, PlayerPedId())
end

-- 각 칸의 최대 개수 (UI 에 보내요)
local function limits()
    local ped = PlayerPedId()
    local L = {}
    for k, id in pairs(COMP) do
        local item = skin[k] and skin[k].item or 0
        L[k] = { max = GetNumberOfPedDrawableVariations(ped, id) - 1, tmax = math.max(0, GetNumberOfPedTextureVariations(ped, id, item) - 1) }
    end
    L.hair.tmax = GetNumHairColors() - 1
    for k, id in pairs(PROP) do
        local item = skin[k] and skin[k].item or -1
        L[k] = { max = GetNumberOfPedPropDrawableVariations(ped, id) - 1, tmax = item >= 0 and math.max(0, GetNumberOfPedPropTextureVariations(ped, id, item) - 1) or 0 }
    end
    for k, id in pairs(OVER) do L[k] = { max = GetNumHeadOverlayValues(id) - 1, tmax = 63 } end
    L.eye_color = { max = 31, tmax = 0 }
    return L
end

-- 머리 · 화장 색 실제 색깔 (UI 색 칸에 보여 줘요)
local function palette()
    local h, m = {}, {}
    for i = 0, GetNumHairColors() - 1 do local r, g, b = GetPedHairRgbColor(i) h[#h + 1] = ('#%02x%02x%02x'):format(r or 0, g or 0, b or 0) end
    for i = 0, GetNumMakeupColors() - 1 do local r, g, b = GetPedMakeupRgbColor(i) m[#m + 1] = ('#%02x%02x%02x'):format(r or 0, g or 0, b or 0) end
    return { hair = h, makeup = m }
end

--------------------------------------------------------------------------------
-- 카메라
--------------------------------------------------------------------------------
local VIEW = {
    body  = { bone = 0,     dist = 2.7, z = 0.15, fov = 45.0 },
    face  = { bone = 31086, dist = 0.85, z = 0.02, fov = 35.0 },
    upper = { bone = 24818, dist = 1.45, z = 0.05, fov = 42.0 },
    legs  = { bone = 0,     dist = 1.7, z = -0.55, fov = 45.0 },
}

local function camTo(mode)
    camMode = mode
    local ped = PlayerPedId()
    local v = VIEW[mode] or VIEW.body
    local at = v.bone ~= 0 and GetPedBoneCoords(ped, v.bone, 0.0, 0.0, 0.0) or GetEntityCoords(ped)
    at = vector3(at.x, at.y, at.z + v.z)
    local front = GetOffsetFromEntityInWorldCoords(ped, 0.0, v.dist, 0.0)
    local newCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(newCam, front.x, front.y, at.z + 0.05)
    PointCamAtCoord(newCam, at.x, at.y, at.z)
    SetCamFov(newCam, v.fov)
    if cam then
        SetCamActiveWithInterp(newCam, cam, 450, 1, 1)
        local old = cam
        SetTimeout(500, function() DestroyCam(old, false) end)
    else
        SetCamActive(newCam, true)
        RenderScriptCams(true, true, 600, true, true)
    end
    cam = newCam
end

--------------------------------------------------------------------------------
-- 열기 · 닫기
--------------------------------------------------------------------------------
-- 꾸미는 동안 다른 사람(과 그 사람이 탄 차)을 내 화면에서만 숨겨요 (매 프레임 불러야 해요)
local function hideOthers(isOn)
    CreateThread(function()
        local me = PlayerId()
        while isOn() do
            for _, pl in ipairs(GetActivePlayers()) do
                if pl ~= me then
                    local ped = GetPlayerPed(pl)
                    SetEntityLocallyInvisible(ped)
                    local v = GetVehiclePedIsIn(ped, false)
                    if v ~= 0 and v ~= GetVehiclePedIsIn(PlayerPedId(), false) then SetEntityLocallyInvisible(v) end
                end
            end
            Wait(0)
        end
    end)
end

local function open(first, shop)
    if OPEN then return end
    OPEN, FIRST = true, first == true
    SHOP = shop
    -- 처음 만들 때는 신분증 성별에 맞는 기본 캐릭터로, 스토리 캐릭터면 기본 캐릭터로 바꿔요
    local changed = false
    if FIRST then changed = setFreemode(charGender())
    elseif not isFreemode() then changed = setFreemode(charGender()) end
    local ped = PlayerPedId()
    local g = gender()
    if FIRST or changed or not skin then
        skin = newSkin(g)
    end
    heading = GetEntityHeading(ped)
    FreezeEntityPosition(ped, true)
    ClearPedTasksImmediately(ped)
    SetEntityInvincible(ped, true)
    apply()
    Wait(100)
    camTo('body')
    DisplayRadar(false)
    SetNuiFocus(true, true)
    hideOthers(function() return OPEN end)
    SendNUIMessage({ action = 'open', first = FIRST, gender = g, skin = skin, limits = limits(), palette = palette(),
        shop = SHOP and { title = SHOP.title, tabs = SHOP.tabs, keys = SHOP.keys, prices = Config.Prices } or nil })
end

local function close(save)
    if not OPEN then return end
    OPEN = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    RenderScriptCams(false, true, 600, true, true)
    if cam then DestroyCam(cam, false) cam = nil end
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    SetEntityInvincible(ped, false)
    DisplayRadar(true)
    local shop = SHOP
    SHOP = nil
    if save and shop then
        -- 가게: 서버가 바뀐 칸을 세서 돈을 받고 저장해요
        QBCore.Functions.TriggerCallback('bnd_creator:server:buy', function(ok, total, n)
            if ok then
                QBCore.Functions.Notify((tonumber(total) or 0) > 0 and ('%d개를 사서 입었어요. %s원'):format(n or 0, tostring(total)) or '바꾼 게 없어서 그대로 나왔어요.', 'success')
                TriggerServerEvent('qb-clothes:loadPlayerSkin')
            else
                QBCore.Functions.Notify(total or '살 수 없어요.', 'error')
                TriggerServerEvent('qb-clothes:loadPlayerSkin')   -- 원래 옷으로
            end
        end, GetEntityModel(ped), json.encode(skin), shop.keys)
    elseif save then
        TriggerServerEvent('qb-clothing:saveSkin', GetEntityModel(ped), json.encode(skin))
        QBCore.Functions.Notify('캐릭터를 저장했어요.', 'success')
    else
        -- 취소하면 저장된 모습으로 되돌려요
        TriggerServerEvent('qb-clothes:loadPlayerSkin')
    end
end

RegisterNetEvent('bnd_creator:client:open', function(first) open(first) end)

-- 옷가게 · 미용실 (bnd_clothes 가 열어 줘요)
--   kind = 'clothing' (옷 · 액세서리) / 'barber' (헤어 · 메이크업)
local SHOP_KINDS = {
    clothing = { title = '옷가게', tabs = { 'clothes', 'acc' },
        keys = { 'torso2', 't-shirt', 'arms', 'vest', 'pants', 'shoes', 'bag', 'accessory', 'mask', 'decals', 'hat', 'glass', 'ear', 'watch', 'bracelet' } },
    barber = { title = '미용실', tabs = { 'hair', 'makeup' },
        keys = { 'hair', 'eyebrows', 'beard', 'eye_color', 'makeup', 'blush', 'lipstick' } },
}
RegisterNetEvent('bnd_creator:client:shop', function(kind, title)
    if OPEN then return end
    local k = SHOP_KINDS[kind] or SHOP_KINDS.clothing
    local shop = { title = title or k.title, tabs = k.tabs, keys = k.keys }
    -- 지금 저장된 모습에서 시작해요
    local done = false
    local h = AddEventHandler('qb-clothes:loadSkin', function(_, model, data)
        if done then return end
        done = true
        local ok, d = pcall(json.decode, data or '')
        skin = newSkin(gender())
        if ok and type(d) == 'table' then for key, v in pairs(d) do skin[key] = v end end
    end)
    TriggerServerEvent('qb-clothes:loadPlayerSkin')
    local t = GetGameTimer() + 3000
    while not done and GetGameTimer() < t do Wait(50) end
    RemoveEventHandler(h)
    Wait(300)
    open(false, shop)
end)

RegisterCommand('creator', function()
    if GetResourceState('bnd_dev') ~= 'started' then return QBCore.Functions.Notify('관리자 도구(bnd_dev)가 켜져 있어야 해요.', 'error') end
    QBCore.Functions.TriggerCallback('bnd_dev:server:allowed', function(ok)
        if ok then
            -- 지금 모습에서 시작
            skin = nil
            TriggerEvent('bnd_creator:client:useCurrent')
        else
            QBCore.Functions.Notify('관리자만 쓸 수 있어요.', 'error')
        end
    end)
end, false)

-- 지금 입은 모습(qb-clothing 이 들고 있는 값)을 몰라서, 저장된 값을 서버에서 다시 받아 시작해요
AddEventHandler('bnd_creator:client:useCurrent', function()
    local done = false
    local h = AddEventHandler('qb-clothes:loadSkin', function(_, model, data)
        if done then return end
        done = true
        local ok, d = pcall(json.decode, data or '')
        if ok and type(d) == 'table' then
            skin = newSkin(gender())
            for k, v in pairs(d) do skin[k] = v end
        end
    end)
    TriggerServerEvent('qb-clothes:loadPlayerSkin')
    local t = GetGameTimer() + 3000
    while not done and GetGameTimer() < t do Wait(50) end
    RemoveEventHandler(h)
    Wait(300)
    open(false)
end)

--------------------------------------------------------------------------------
-- UI 에서 오는 것
--------------------------------------------------------------------------------
-- 상의에 맞는 팔(몸통) 자동 맞추기
--   GTA 온라인 옷가게처럼 상의마다 정해진 "같이 입어야 하는 팔" 정보를 읽어요.
--   (맞지 않는 팔을 입으면 몸통이 투명하게 비어 보여요)
local function drawableFromHash(ped, comp, nameHash)
    for dr = 0, GetNumberOfPedDrawableVariations(ped, comp) - 1 do
        if GetHashNameForComponent(ped, comp, dr, 0) == nameHash then return dr end
    end
end

local function fitArms()
    local ped = PlayerPedId()
    local item, tex = skin.torso2.item, skin.torso2.texture or 0
    local arms
    local ok = pcall(function()
        local hash = GetHashNameForComponent(ped, 11, item, tex)
        if not hash or hash == 0 then return end
        for i = 0, GetShopPedApparelForcedComponentCount(hash) - 1 do
            local nameHash, enumValue, compType = GetForcedComponent(hash, i)
            if compType == 3 then
                arms = (nameHash and nameHash ~= 0 and drawableFromHash(ped, 3, nameHash)) or enumValue
            end
        end
    end)
    if (not ok or not arms) and item == 15 then arms = 15 end      -- 상의 없음 = 맨몸 팔
    if arms and arms >= 0 and arms < GetNumberOfPedDrawableVariations(ped, 3) then
        skin.arms.item, skin.arms.texture = arms, 0
        return true
    end
end

-- 잘못된 옷 번호 · 무늬는 바로잡아요 (투명하게 보이는 것 방지)
local function sanitize()
    local ped = PlayerPedId()
    for k, id in pairs(COMP) do
        local s = skin[k]
        if s and k ~= 'hair' then
            local max = GetNumberOfPedDrawableVariations(ped, id) - 1
            if s.item > max or s.item < 0 then s.item, s.texture = 0, 0 end
            if (s.texture or 0) > math.max(0, GetNumberOfPedTextureVariations(ped, id, s.item) - 1) then s.texture = 0 end
        end
    end
end
exports('FitArms', function() fitArms() sanitize() apply() end)

RegisterNUICallback('set', function(d, cb)
    local k = d.key
    if k == 'facemix' then
        skin.facemix.shapeMix = tonumber(d.shapeMix) or skin.facemix.shapeMix
        skin.facemix.skinMix = tonumber(d.skinMix) or skin.facemix.skinMix
    elseif skin[k] then
        if d.item ~= nil then skin[k].item = math.floor(tonumber(d.item) or 0) end
        if d.texture ~= nil then skin[k].texture = tonumber(d.texture) or 0 end
        -- 옷을 바꾸면 무늬(텍스처)는 처음부터
        if d.item ~= nil and d.texture == nil and (COMP[k] or PROP[k]) and k ~= 'hair' then skin[k].texture = 0 end
        -- 상의를 바꾸면 팔도 자동으로 맞춰요
        if k == 'torso2' then fitArms() end
    end
    sanitize()
    apply()
    cb({ limits = limits(), skin = skin })
end)

RegisterNUICallback('preset', function(d, cb)
    local g = gender()
    if d.name == 'base' then
        for k, v in pairs(BASE[g]) do skin[k] = e(v, 0) end
        skin.hat, skin.glass, skin.ear, skin.watch, skin.bracelet = e(-1, 0), e(0, 0), e(-1, 0), e(-1, 0), e(-1, 0)
    elseif d.name == 'random' then
        local L = limits()
        skin.face.item, skin.face2.item = math.random(0, 45), math.random(0, 45)
        skin.face.texture, skin.face2.texture = math.random(0, 45), math.random(0, 45)
        skin.facemix.shapeMix, skin.facemix.skinMix = math.random(), math.random()
        skin.hair.item = math.random(0, math.max(0, L.hair.max))
        skin.hair.texture = math.random(0, 20)
        skin.eyebrows.item, skin.eyebrows.texture = math.random(0, 20), skin.hair.texture
        for _, f in ipairs(FEATURES) do skin[f].item = math.random(-4, 4) end
        skin.eye_color.item = math.random(0, 8)
    elseif d.name == 'noUnder' then
        skin['t-shirt'] = e(NONE_UNDER[g], 0)
    end
    apply()
    cb({ limits = limits(), skin = skin })
end)

-- 남자 · 여자 바꾸기 (처음 만들 때)
RegisterNUICallback('gender', function(d, cb)
    local g = d.g == 'f' and 'f' or 'm'
    if g ~= gender() or not isFreemode() then
        setFreemode(g)
        skin = newSkin(g)
        local ped = PlayerPedId()
        FreezeEntityPosition(ped, true)
        SetEntityHeading(ped, heading)
        apply()
        Wait(100)
        camTo(camMode)
    end
    cb({ gender = gender(), skin = skin, limits = limits() })
end)

RegisterNUICallback('camera', function(d, cb) cb('ok') if VIEW[d.mode] then camTo(d.mode) end end)

RegisterNUICallback('rotate', function(d, cb)
    cb('ok')
    heading = (heading + (tonumber(d.delta) or 0)) % 360
    SetEntityHeading(PlayerPedId(), heading)
end)

RegisterNUICallback('finish', function(d, cb) cb('ok') close(d.save ~= false) end)

-- 커스터마이징 중에는 다른 화면(HUD · 이름표)을 숨겨요
CreateThread(function()
    while true do
        if OPEN then
            HideHudAndRadarThisFrame()
            DisableAllControlActions(0)
            Wait(0)
        else
            Wait(500)
        end
    end
end)

exports('IsOpen', function() return OPEN end)

-- 예전에 스토리 캐릭터(마이클 등)로 만들어진 캐릭터는 접속하면 다시 꾸미게 해요
local function checkModel()
    SetTimeout(9000, function()
        if OPEN or not LocalPlayer.state.isLoggedIn or isFreemode() then return end
        QBCore.Functions.Notify('캐릭터가 기본 캐릭터가 아니라서 옷 · 근무복을 쓸 수 없어요. 모습을 다시 만들어 주세요.', 'primary', 8000)
        open(true)
    end)
end
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', checkModel)
CreateThread(function() Wait(3000) if LocalPlayer.state.isLoggedIn then checkModel() end end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and OPEN then
        SetNuiFocus(false, false)
        RenderScriptCams(false, false, 0, true, true)
        FreezeEntityPosition(PlayerPedId(), false)
        DisplayRadar(true)
    end
end)
