-- 선누도 유치장 구금 (게임 쪽)
local QBCore = exports['qb-core']:GetCoreObject()
local J = Config.Jail
local jailed = nil        -- { cell = vector4, endsAt = 게임시간 }
local formOpen = false
local shown = nil

local function prompt(t) if shown ~= t then exports['qb-core']:DrawText(t, 'left') shown = t end end
local function hide() if shown then exports['qb-core']:HideText() shown = nil end end

RegisterNetEvent('bnd_police:client:jailPoint', function(kind, n, v)
    local vv = v.w and vector4(v.x, v.y, v.z, v.w) or vector3(v.x, v.y, v.z)
    if kind == 'other' then J.OtherBookings[n] = vv elseif kind == 'booking' then J.Booking = vv elseif kind == 'release' then J.Release = vv else J.Cells[n] = vv end
end)

local function tp(p, h)
    local ped = PlayerPedId()
    DoScreenFadeOut(400)
    local t = GetGameTimer() + 1000
    while not IsScreenFadedOut() and GetGameTimer() < t do Wait(10) end
    RequestCollisionAtCoord(p.x, p.y, p.z)
    SetEntityCoords(ped, p.x, p.y, p.z - 0.95, false, false, false, false)
    if h then SetEntityHeading(ped, h) end
    local t2 = GetGameTimer() + 2000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < t2 do Wait(10) end
    Wait(200)
    DoScreenFadeIn(500)
end

--------------------------------------------------------------------------------
-- 경찰: 접수 데스크에서 [E] → 구금 화면
--------------------------------------------------------------------------------
-- 경찰: 구금된 사람 풀어 주기 (접수 데스크에서 목록 → 고르기)
local function openRelease()
    QBCore.Functions.TriggerCallback('bnd_police:server:jailedList', function(r)
        if not r or not r.ok then return QBCore.Functions.Notify((r and r.error) or '지금은 할 수 없어요.', 'error') end
        if #r.list == 0 then return QBCore.Functions.Notify('지금 구금된 사람이 없어요.', 'primary') end
        local opts = {}
        for i, p in ipairs(r.list) do
            opts[#opts + 1] = { id = 'p' .. i, label = ('%s · %d분 남음 (%s)'):format(p.name, math.ceil(p.left / 60), p.reason ~= '' and p.reason or '사유 없음'), icon = 'id' }
        end
        opts[#opts + 1] = { id = 'exit', label = '나가기', icon = 'exit' }
        exports.bnd_npc:Talk({ name = '유치장 접수 데스크', text = '누구를 풀어 줄까요? 풀려나면 경찰서 밖으로 나가요.', options = opts }, function(id)
            local p = id and id:sub(1, 1) == 'p' and r.list[tonumber(id:sub(2))]
            if p then TriggerServerEvent('bnd_police:server:unjail', p.src) end
        end)
    end)
end

local openForm
local function deskMenu()
    exports.bnd_npc:Talk({ name = '유치장 접수 데스크', text = '무엇을 할까요?', options = {
        { id = 'jail', label = '용의자 구금하기', icon = 'scale' },
        { id = 'release', label = '구금된 사람 풀어 주기', icon = 'id' },
        { id = 'exit', label = '나가기', icon = 'exit' },
    } }, function(id)
        if id == 'jail' then openForm() elseif id == 'release' then openRelease() end
    end)
end

openForm = function()
    QBCore.Functions.TriggerCallback('bnd_police:server:jailCandidates', function(r)
        if not r or not r.ok then return QBCore.Functions.Notify((r and r.error) or '지금은 할 수 없어요.', 'error') end
        if #r.list == 0 then return QBCore.Functions.Notify('접수 데스크 근처에 수갑 찬 용의자가 없어요. 데려와 주세요.', 'error') end
        formOpen = true
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'jailForm', list = r.list, min = r.min, max = r.max })
    end)
end

RegisterNUICallback('jailSubmit', function(d, cb)
    cb('ok')
    formOpen = false
    SetNuiFocus(false, false)
    if d and d.target then TriggerServerEvent('bnd_police:server:jail', d.target, d.minutes, d.reason) end
end)
RegisterNUICallback('jailClose', function(_, cb) cb('ok') formOpen = false SetNuiFocus(false, false) end)

CreateThread(function()
    while true do
        local sleep = 1000
        local pd = QBCore.Functions.GetPlayerData() or {}
        local j = pd.job or {}
        if J.Enabled and j.name == Config.Job and j.onduty and not formOpen and not jailed then
            local pos = GetEntityCoords(PlayerPedId())
            local spots = { J.Booking }
            for _, o in ipairs(J.OtherBookings or {}) do spots[#spots + 1] = o end
            local close = false
            for i, b in ipairs(spots) do
                local d = #(pos - vector3(b.x, b.y, b.z))
                if d < 20.0 then
                    sleep = 0
                    DrawMarker(27, b.x, b.y, b.z - 0.97, 0, 0, 0, 0, 0, 0, 1.6, 1.6, 1.0, 230, 70, 60, 150, false, false, 2, true, nil, nil, false)
                    DrawMarker(20, b.x, b.y, b.z + 0.25, 0, 0, 0, 0, 180.0, 0, 0.55, 0.55, 0.4, 230, 70, 60, 210, true, true, 2, false, nil, nil, false)
                    if d < 1.8 then
                        close = true
                        prompt(i == 1 and '[E] 유치장 접수 (구금 · 풀어 주기)' or '[E] 유치장 접수 (미션로우 유치장 구금 · 풀어 주기)')
                        if IsControlJustPressed(0, 38) and not exports.bnd_npc:IsTalking() then hide() deskMenu() Wait(500) end
                    end
                end
            end
            if not close then hide() end
        else hide() end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- 구금된 사람
--------------------------------------------------------------------------------
local function wearPrison()
    if not J.UseUniform or not J.Uniform then return end
    local ped = PlayerPedId()
    local g = IsPedModel(ped, `mp_f_freemode_01`) and 'female' or IsPedModel(ped, `mp_m_freemode_01`) and 'male'
    local o = g and J.Uniform[g]
    if o then TriggerEvent('qb-clothing:client:loadOutfit', { outfitName = '죄수복', outfitData = o }) end
end

-- 구금 중에 옷이 다시 불러와지면 (다시 접속 · 옷가게 화면 닫기 등) 죄수복을 다시 입혀요
RegisterNetEvent('qb-clothes:loadSkin', function() if jailed then SetTimeout(1500, function() if jailed then wearPrison() end end) end end)

RegisterNetEvent('bnd_police:client:jail', function(d)
    local c = J.Cells[d.cell] or J.Cells[1]
    jailed = { cell = c, endsAt = GetGameTimer() + d.left * 1000 }
    SetCurrentPedWeapon(PlayerPedId(), GetHashKey('WEAPON_UNARMED'), true)
    tp(c, c.w)
    wearPrison()
    SendNUIMessage({ action = 'jailTimer', left = d.left, reason = d.reason, officer = d.officer, minutes = d.minutes })
    QBCore.Functions.Notify(('%d분 동안 구금돼요. 시간이 끝나면 경찰서 밖으로 풀려나요.'):format(d.minutes or math.ceil(d.left / 60)), 'error', 8000)
    LocalPlayer.state:set('jailed', true, true)
end)

RegisterNetEvent('bnd_police:client:release', function(by)
    local was = jailed ~= nil
    jailed = nil
    SendNUIMessage({ action = 'jailEnd' })
    LocalPlayer.state:set('jailed', false, true)
    local r = J.Release
    tp(r, r.w)
    if J.UseUniform then TriggerServerEvent('qb-clothes:loadPlayerSkin') end   -- 원래 옷으로
    if by then QBCore.Functions.Notify(('%s 경관이 일찍 풀어 줬어요. 자유예요!'):format(by), 'success', 7000)
    elseif was then QBCore.Functions.Notify('구금 시간이 끝났어요. 이제 자유예요!', 'success', 7000)
    else QBCore.Functions.Notify('구금 시간이 끝나서 경찰서 밖으로 나왔어요.', 'success', 7000) end
end)

-- 구금 중 싸움 · 무기 막기 (유치장 밖으로 나가도 자동으로 되돌리지 않아요 · 문 · 경찰이 막아요)
CreateThread(function()
    while true do
        if jailed then
            DisableControlAction(0, 24, true) DisableControlAction(0, 25, true) DisableControlAction(0, 37, true)
            DisableControlAction(0, 140, true) DisableControlAction(0, 141, true) DisableControlAction(0, 142, true) DisableControlAction(0, 263, true)
            Wait(0)
        else
            Wait(1000)
        end
    end
end)

-- 모드를 다시 켰을 때 이어서
AddEventHandler('onClientResourceStart', function(r)
    if r == GetCurrentResourceName() then SetTimeout(3000, function() if LocalPlayer.state.isLoggedIn then TriggerServerEvent('bnd_police:server:jailResume') end end) end
end)
AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() then hide() if formOpen then SetNuiFocus(false, false) end end end)
