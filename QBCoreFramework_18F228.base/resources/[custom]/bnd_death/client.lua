local QBCore = exports['qb-core']:GetCoreObject()

local downed = false
local cursorOn = false
local st = nil            -- 서버가 알려 준 상태 { elapsed, ems, pandora, callLeft }
local base = 0            -- st 받은 게임 시각
local calls = {}          -- [id] = blip
local debuffUntil = 0
local prompt = nil
local reviving = false

local DICT, ANIM = 'dead', 'dead_a'

local function notify(m, t) QBCore.Functions.Notify(m, t or 'primary') end
local function showPrompt(t) if prompt ~= t then prompt = t exports['qb-core']:DrawText(t, 'left') end end
local function hidePrompt() if prompt then prompt = nil exports['qb-core']:HideText() end end

local function loadDict(d)
    RequestAnimDict(d)
    local t = GetGameTimer() + 3000
    while not HasAnimDictLoaded(d) and GetGameTimer() < t do Wait(10) end
end

local function elapsed()
    if not st then return 0 end
    return st.elapsed + math.floor((GetGameTimer() - base) / 1000)
end

local function pushUi()
    if not downed then SendNUIMessage({ action = 'hide' }) return end
    local el = elapsed()
    SendNUIMessage({
        action = 'show',
        left = math.max(0, Config.RespawnAfter - el), total = Config.RespawnAfter,
        canGiveUp = el >= Config.GiveUpAfter, canRespawn = el >= Config.RespawnAfter,
        giveUpIn = math.max(0, Config.GiveUpAfter - el),
        selfEms = st and st.selfEms or false,
        canSelf = st and st.selfEms and el >= ((Config.EmsSelfRevive or {}).After or 120) or false,
        selfIn = math.max(0, ((Config.EmsSelfRevive or {}).After or 120) - el),
        pandora = st and st.pandora or false,
        callLeft = st and math.max(0, st.callLeft - math.floor((GetGameTimer() - base) / 1000)) or 0,
    })
end

--------------------------------------------------------------------------------
-- 기절하기
--------------------------------------------------------------------------------
-- 누가 나를 쓰러뜨렸는지 (사람이면 그 사람 서버 번호) · 평판 '살인' 하락용
local function killerId(ped)
    local k = GetPedSourceOfDeath(ped)
    if k and k ~= 0 and k ~= ped and DoesEntityExist(k) and IsEntityAPed(k) and IsPedAPlayer(k) then
        local pl = NetworkGetPlayerIndexFromPed(k)
        if pl and pl ~= -1 then return GetPlayerServerId(pl) end
    end
    -- 총기 밸런스(bnd_combat)가 체력을 직접 0 으로 만들면 GTA 가 범인을 모를 수 있어서, 마지막으로 쏜 사람을 봐요
    local last = LocalPlayer.state.bnd_lastHitBy
    if type(last) == 'table' and last.id and GetGameTimer() - (last.t or 0) < 10000 then return last.id end
    return nil
end

local function goDown()
    if downed then return end
    downed = true
    local ped = PlayerPedId()
    local killer = killerId(ped)
    if killer then TriggerServerEvent('bnd_death:server:killedBy', killer) end
    Wait(1200)
    local c = GetEntityCoords(ped)
    local h = GetEntityHeading(ped)
    NetworkResurrectLocalPlayer(c.x, c.y, c.z, h, true, false)
    ped = PlayerPedId()
    SetEntityHealth(ped, GetEntityMaxHealth(ped))
    SetEntityInvincible(ped, true)
    ClearPedTasksImmediately(ped)
    loadDict(DICT)
    TaskPlayAnim(ped, DICT, ANIM, 8.0, 8.0, -1, 1, 0, false, false, false)
    TriggerServerEvent('bnd_death:server:down')
    LocalPlayer.state:set('isDead', true, true)
end

local function standUp(info)
    local ped = PlayerPedId()
    downed = false
    if cursorOn then SetNuiFocusKeepInput(false) SetNuiFocus(false, false) cursorOn = false end
    st = nil
    SendNUIMessage({ action = 'hide' })
    LocalPlayer.state:set('isDead', false, true)
    if info and info.hospital then
        DoScreenFadeOut(500)
        while not IsScreenFadedOut() do Wait(10) end
        local hp = info.hospital
        SetEntityCoords(ped, hp.x, hp.y, hp.z, false, false, false, false)
        SetEntityHeading(ped, hp.w or 0.0)
    end
    ClearPedTasksImmediately(ped)
    SetEntityInvincible(ped, false)
    local maxH = GetEntityMaxHealth(ped)
    SetEntityHealth(ped, math.floor(100 + (maxH - 100) * Config.ReviveHealth))
    ClearPedBloodDamage(ped)
    if info and info.hospital then
        Wait(800)
        DoScreenFadeIn(800)
        notify(('%s 에서 깨어났어요.%s'):format(info.name or '병원', (info.fee or 0) > 0 and (' 병원비 ' .. info.fee .. '원') or ''), 'primary')
    elseif info and info.msg then
        notify(info.msg, 'success')
    elseif info and info.by then
        notify(info.by .. ' 님이 살려 줬어요.', 'success')
    end
    if info and (info.debuff or 0) > 0 then
        debuffUntil = GetGameTimer() + info.debuff * 1000
        notify(('소생 포기 디버프 %d분: 달리기 불가 · 최대 체력 감소'):format(math.floor(info.debuff / 60)), 'error')
    end
end

RegisterNetEvent('bnd_death:client:state', function(s) st = s base = GetGameTimer() pushUi() end)
RegisterNetEvent('bnd_death:client:revive', standUp)
RegisterNetEvent('bnd_death:client:forceDown', function() if not downed then SetEntityHealth(PlayerPedId(), 0) end end)
RegisterNetEvent('bnd_death:client:debuff', function(sec) debuffUntil = GetGameTimer() + sec * 1000 end)
RegisterNetEvent('hospital:client:Revive', function() if downed then standUp({ by = '관리자' }) end end)   -- 관리자 메뉴 호환

-- 죽음 감지
CreateThread(function()
    while true do
        local ped = PlayerPedId()
        if not downed and LocalPlayer.state.isLoggedIn and (IsEntityDead(ped) or IsPedFatallyInjured(ped)) then
            goDown()
        end
        Wait(250)
    end
end)

-- 기절 중: 누워 있기 + 키 (G EMS 호출 · H 판도라 호출 · E 소생 포기)
CreateThread(function()
    local lastUi = 0
    while true do
        if downed then
            local ped = PlayerPedId()
            if not IsEntityPlayingAnim(ped, DICT, ANIM, 3) then
                loadDict(DICT)
                TaskPlayAnim(ped, DICT, ANIM, 8.0, 8.0, -1, 1, 0, false, false, false)
            end
            SetEntityInvincible(ped, true)
            -- 버튼은 마우스로 눌러요 (키로 하면 다른 상호작용이랑 겹쳐서)
            -- 게임 키는 채팅(T) · 무전(N) · ESC 만 살려 둬요
            DisableAllControlActions(0)
            for _, c in ipairs({ 245, 249, 199, 200 }) do EnableControlAction(0, c, true) end
            if IsPauseMenuActive() or LocalPlayer.state.bnd_phoneOpen then
                -- 일시정지 메뉴 · 휴대폰을 쓰는 동안엔 마우스를 비켜 줘요 (닫으면 다시 기절 화면 버튼)
                if cursorOn then SetNuiFocusKeepInput(false) SetNuiFocus(false, false) cursorOn = false end
            elseif not cursorOn then
                SetNuiFocus(true, true)
                SetNuiFocusKeepInput(true)
                cursorOn = true
            end
            if GetGameTimer() - lastUi > 1000 then lastUi = GetGameTimer() pushUi() end
            Wait(0)
        else
            Wait(300)
        end
    end
end)

-- 디버프
CreateThread(function()
    while true do
        if GetGameTimer() < debuffUntil then
            local ped = PlayerPedId()
            if Config.Debuff.NoSprint then DisableControlAction(0, 21, true) end
            local maxH = 100 + math.floor((GetEntityMaxHealth(ped) - 100) * Config.Debuff.MaxHealth)
            if GetEntityHealth(ped) > maxH then SetEntityHealth(ped, maxH) end
            Wait(0)
        else
            Wait(1000)
        end
    end
end)

--------------------------------------------------------------------------------
-- EMS · 판도라: 호출 받기 + 살리기
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_death:client:call', function(c)
    if calls[c.id] then RemoveBlip(calls[c.id]) end
    local b = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(b, 153) SetBlipColour(b, 1) SetBlipScale(b, 1.0) SetBlipFlashes(b, true)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName('기절자 · ' .. (c.name or '')) EndTextCommandSetBlipName(b)
    calls[c.id] = b
    PlaySoundFrontend(-1, 'Event_Start_Text', 'GTAO_FM_Events_Soundset', false)
    notify(('🚑 구조 요청: %s (%s) · 지도에 위치를 표시했어요'):format(c.name or '?', c.zone ~= '' and c.zone or '위치 표시'), 'error')
    SetNewWaypoint(c.x, c.y)
    SetTimeout(Config.CallBlipTime * 1000, function()
        if calls[c.id] == b then RemoveBlip(b) calls[c.id] = nil end
    end)
end)

RegisterNetEvent('bnd_death:client:callClear', function(id)
    if calls[id] then RemoveBlip(calls[id]) calls[id] = nil end
end)

local function canRescue()
    local pd = QBCore.Functions.GetPlayerData() or {}
    local j, g = pd.job or {}, pd.gang or {}
    return (j.name == Config.EmsJob and j.onduty) or g.name == Config.PandoraGang
end

local function downedNear()
    local me = PlayerPedId()
    local pos = GetEntityCoords(me)
    local best, bd = nil, 2.5
    for _, pid in ipairs(GetActivePlayers()) do
        if pid ~= PlayerId() then
            local ped = GetPlayerPed(pid)
            local sid = GetPlayerServerId(pid)
            if Player(sid).state.isDead then
                local d = #(pos - GetEntityCoords(ped))
                if d < bd then best, bd = sid, d end
            end
        end
    end
    return best
end

CreateThread(function()
    while true do
        local sleep = 700
        local text = nil
        if not downed and not reviving and LocalPlayer.state.isLoggedIn and canRescue() and not IsPedInAnyVehicle(PlayerPedId(), false) then
            local target = downedNear()
            if target then
                sleep = 0
                text = '[E] 소생하기'
                if IsControlJustReleased(0, 38) then
                    reviving = true
                    hidePrompt()
                    QBCore.Functions.Progressbar('bnd_revive', '소생하는 중...', Config.ReviveSeconds * 1000, false, true,
                        { disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true },
                        { animDict = 'mini@cpr@char_a@cpr_str', anim = 'cpr_pumpchest', flags = 1 }, {}, {},
                        function() ClearPedTasks(PlayerPedId()) reviving = false TriggerServerEvent('bnd_death:server:revive', target) end,
                        function() ClearPedTasks(PlayerPedId()) reviving = false end)
                end
            end
        end
        if text then showPrompt(text) else hidePrompt() end
        Wait(sleep)
    end
end)

exports('IsDown', function() return downed end)

-- 병원 · 경찰서 지도 표시
CreateThread(function()
    for _, b in ipairs(Config.Blips or {}) do
        local bl = AddBlipForCoord(b.c.x, b.c.y, b.c.z)
        SetBlipSprite(bl, b.sprite)
        SetBlipColour(bl, b.colour)
        SetBlipScale(bl, 0.85)
        SetBlipAsShortRange(bl, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(b.name)
        EndTextCommandSetBlipName(bl)
    end
end)

-- 기절 화면 버튼 (마우스 클릭)
local lastClick = 0
RegisterNUICallback('act', function(d, cb)
    cb('ok')
    if not downed or GetGameTimer() - lastClick < 1500 then return end
    lastClick = GetGameTimer()
    if d.act == 'ems' then
        TriggerServerEvent('bnd_death:server:call', 'ems')
    elseif d.act == 'pandora' and st and st.pandora then
        TriggerServerEvent('bnd_death:server:call', 'pandora')
    elseif d.act == 'self' and st and st.selfEms then
        TriggerServerEvent('bnd_death:server:selfRevive')
    elseif d.act == 'give' and elapsed() >= Config.GiveUpAfter then
        TriggerServerEvent('bnd_death:server:respawn')
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and cursorOn then SetNuiFocusKeepInput(false) SetNuiFocus(false, false) end
end)

-- 체력 자동 회복 속도 줄이기 (죽었다 살아나면 게임이 원래대로 돌려놔서 계속 다시 걸어 줘요)
CreateThread(function()
    while true do
        local r = Config.HealthRegen
        if r then
            SetPlayerHealthRechargeMultiplier(PlayerId(), r.Rate or 0.3)
            SetPlayerHealthRechargeLimit(PlayerId(), r.Limit or 0.5)
        end
        Wait(5000)
    end
end)
