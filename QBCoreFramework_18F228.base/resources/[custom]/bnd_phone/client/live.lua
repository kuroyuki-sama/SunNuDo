-- 뉴스 라이브
--   기자: 뉴스 앱에서 라이브를 켜면 어깨에 방송 카메라를 메고, 기자 화면(카메라)이 시청자에게 그대로 보내져요
--   시청자: 뉴스 앱 [시청하기] → 기자 카메라 화면 + 기자 목소리 (거리 상관없이 들려요) · Backspace 로 나가기
local QBCore = exports['qb-core']:GetCoreObject()
local L = Config.Live or {}

local function notify(msg, kind) QBCore.Functions.Notify(msg, kind or 'primary') end

local function loadModel(m)
    local h = type(m) == 'number' and m or GetHashKey(m)
    if not IsModelInCdimage(h) then return nil end
    RequestModel(h)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
    return HasModelLoaded(h) and h or nil
end

local function loadDict(d)
    RequestAnimDict(d)
    local t = GetGameTimer() + 5000
    while not HasAnimDictLoaded(d) and GetGameTimer() < t do Wait(10) end
    return HasAnimDictLoaded(d)
end

-- 실시간 댓글 입력창 (Enter) · 열려 있는 동안만 NUI 포커스
local chatTyping = false
local function openChatInput()
    if chatTyping or (L.Chat and L.Chat.Enabled == false) then return end
    chatTyping = true
    SetNuiFocus(true, false)
    SendNUIMessage({ action = 'live', mode = 'chatInput', on = true })
end
local function closeChatInput()
    if not chatTyping then return end
    chatTyping = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'live', mode = 'chatInput', on = false })
end
RegisterNUICallback('liveChatSend', function(d, cb)
    cb('ok')
    local t = d and tostring(d.text or '') or ''
    if t:gsub('%s', '') ~= '' then TriggerServerEvent('bnd_phone:server:liveChat', t) end
    closeChatInput()
end)
RegisterNUICallback('liveChatClose', function(_, cb) cb('ok') closeChatInput() end)
RegisterNetEvent('bnd_phone:client:liveChat', function(m) if type(m) == 'table' then SendNUIMessage({ action = 'live', mode = 'chat', msg = m }) end end)

local function phoneOpen()
    local ok, v = pcall(function() return exports[GetCurrentResourceName()]:IsOpen() end)
    return ok and v
end

--------------------------------------------------------------------------------
-- 기자 (라이브 하는 사람)
--------------------------------------------------------------------------------
local hosting = false
local camProp = nil

local function dropProp()
    if camProp and DoesEntityExist(camProp) then DeleteEntity(camProp) end
    camProp = nil
end

local function holdCamera(ped)
    if camProp and DoesEntityExist(camProp) then return end
    local h = loadModel(L.Prop or 'prop_v_cam_01')
    if not h then return end
    local c = GetEntityCoords(ped)
    camProp = CreateObject(h, c.x, c.y, c.z + 0.2, true, true, false)
    SetModelAsNoLongerNeeded(h)
    SetEntityCollision(camProp, false, false)
    AttachEntityToEntity(camProp, ped, GetPedBoneIndex(ped, 28422), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, true, true, false, true, 0, true)
end

local liveFov = 50.0

-- 시청자가 보는 화면: 걸어 다닐 땐 어깨 카메라 자리에서 기자가 바라보는 쪽 (휠로 줌), 차 안에서는 기자 화면 그대로
local function liveView()
    local ped = PlayerPedId()
    if camProp and DoesEntityExist(camProp) then
        local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
        local r = GetGameplayCamRot(2)
        local rx, rz = math.rad(r.x), math.rad(r.z)
        local dir = vector3(-math.sin(rz) * math.cos(rx), math.cos(rz) * math.cos(rx), math.sin(rx))
        return head + dir * 0.45 + vector3(0.0, 0.0, 0.04), r, liveFov
    end
    return GetFinalRenderedCamCoord(), GetFinalRenderedCamRot(2), GetFinalRenderedCamFov()
end

-- 송출 화면 보기 (뷰파인더): 우클릭으로 켜고 끄면, 시청자가 보는 화면을 기자도 그대로 봐요
local vfCam = nil
local function viewfinder(on)
    if on and not vfCam then
        local p, r, f = liveView()
        vfCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
        SetCamCoord(vfCam, p.x, p.y, p.z)
        SetCamRot(vfCam, r.x, r.y, r.z, 2)
        SetCamFov(vfCam, f)
        RenderScriptCams(true, true, 250, true, false)
        SendNUIMessage({ action = 'live', mode = 'vf', on = true, fov = f })
    elseif not on and vfCam then
        RenderScriptCams(false, true, 250, true, false)
        DestroyCam(vfCam, false)
        vfCam = nil
        SendNUIMessage({ action = 'live', mode = 'vf', on = false })
    end
end

local function stopHosting()
    if not hosting then return end
    hosting = false
    closeChatInput()
    viewfinder(false)
    dropProp()
    local ped = PlayerPedId()
    if L.AnimDict and IsEntityPlayingAnim(ped, L.AnimDict, L.Anim, 3) then StopAnimTask(ped, L.AnimDict, L.Anim, 1.0) end
    SendNUIMessage({ action = 'live', mode = 'off' })
end

local function startHosting(info)
    if hosting then return end
    hosting = true
    liveFov = 50.0
    SendNUIMessage({ action = 'live', mode = 'host', elapsed = info and info.elapsed or 0, viewers = 0, title = info and info.title or '' })
    local dictOk = loadDict(L.AnimDict or 'missfinale_c2mcs_1')

    -- 카메라 메기 · 동작 유지 · 총 못 쏘게
    CreateThread(function()
        while hosting do
            local ped = PlayerPedId()
            if IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) or IsPedSwimming(ped) then
                viewfinder(false)
                dropProp()
                Wait(300)
            else
                holdCamera(ped)
                if dictOk and not phoneOpen() and not IsEntityPlayingAnim(ped, L.AnimDict, L.Anim, 3) then
                    TaskPlayAnim(ped, L.AnimDict, L.Anim, 1.0, -1, -1, 50, 0, false, false, false)
                end
                for _, c in ipairs({ 24, 25, 37, 140, 141, 142, 257, 263, 14, 15, 16, 17 }) do DisableControlAction(0, c, true) end
                if not phoneOpen() then
                    local zoomed = false
                    if IsDisabledControlJustPressed(0, 15) then liveFov = math.max(15.0, liveFov - 5.0) zoomed = true end   -- 휠 위: 당겨 찍기
                    if IsDisabledControlJustPressed(0, 14) then liveFov = math.min(70.0, liveFov + 5.0) zoomed = true end   -- 휠 아래: 넓게
                    if IsDisabledControlJustPressed(0, 25) then viewfinder(not vfCam) end                                   -- 우클릭: 송출 화면 보기
                    if not chatTyping and IsControlJustPressed(0, 191) then openChatInput() end                            -- Enter: 댓글 쓰기
                    if zoomed and vfCam then SendNUIMessage({ action = 'live', mode = 'vf', on = true, fov = liveFov }) end
                elseif vfCam then
                    viewfinder(false)
                end
                if vfCam then
                    -- 어깨 카메라처럼 몸이 화면 방향을 따라 돌아요
                    local p, r, f = liveView()
                    if not IsPedRunning(ped) and not IsPedSprinting(ped) then SetEntityHeading(ped, r.z) end
                    SetCamCoord(vfCam, p.x, p.y, p.z)
                    SetCamRot(vfCam, r.x, r.y, r.z, 2)
                    SetCamFov(vfCam, f)
                    HideHudAndRadarThisFrame()
                end
                Wait(0)
            end
        end
    end)

    -- 기자가 보는 화면 위치를 보내요 (1초에 약 10번)
    CreateThread(function()
        local last, lastAt = nil, 0
        while hosting do
            local p, r, f = liveView()
            local moved = not last or #(p - last.p) > 0.02 or math.abs(r.z - last.r.z) > 0.3 or math.abs(r.x - last.r.x) > 0.3 or math.abs(f - last.f) > 0.2
            if moved or GetGameTimer() - lastAt > 1000 then
                TriggerServerEvent('bnd_phone:server:liveCam', { x = p.x, y = p.y, z = p.z, rx = r.x, ry = r.y, rz = r.z, fov = f })
                last, lastAt = { p = p, r = r, f = f }, GetGameTimer()
            end
            Wait(100)
        end
    end)
end

RegisterNetEvent('bnd_phone:client:liveHost', function(on, info)
    if on then
        startHosting(info)
        notify('🔴 라이브를 시작했어요. 지금 보는 화면과 목소리가 시청자에게 나가요. (끝내기: 뉴스 앱 또는 /liveend)', 'success')
    else
        local was = hosting
        stopHosting()
        if was then notify(info or '라이브가 끝났어요.', 'primary') end
    end
end)

RegisterCommand('liveend', function()
    if hosting then TriggerServerEvent('bnd_phone:server:liveStop') end
end, false)

--------------------------------------------------------------------------------
-- 시청자
--------------------------------------------------------------------------------
local watching = false
local hostSid = nil
local target = nil        -- 기자 카메라 최신 위치
local viewCam = nil
local listenCh = nil

local function angDiff(a, b)
    local d = (b - a) % 360.0
    if d > 180.0 then d = d - 360.0 end
    return d
end

local function voiceTick()
    if not hostSid then return end
    local ch = MumbleGetVoiceChannelFromServerId(hostSid)
    if ch and ch ~= -1 and ch ~= listenCh then
        if listenCh then MumbleRemoveVoiceChannelListen(listenCh) end
        MumbleAddVoiceChannelListen(ch)
        listenCh = ch
    end
    MumbleSetVolumeOverrideByServerId(hostSid, (L.Volume or 1.0) + 0.0)
end

local function stopWatching(reason, tellServer)
    if not watching then return end
    watching = false
    closeChatInput()
    if tellServer then TriggerServerEvent('bnd_phone:server:liveLeave') end
    if listenCh then MumbleRemoveVoiceChannelListen(listenCh) end
    if hostSid then MumbleSetVolumeOverrideByServerId(hostSid, -1.0) end
    listenCh, hostSid, target = nil, nil, nil
    RenderScriptCams(false, true, 500, true, false)
    if viewCam then DestroyCam(viewCam, false) end
    viewCam = nil
    ClearFocus()
    SendNUIMessage({ action = 'live', mode = 'off' })
    if reason then notify(reason, 'primary') end
end

local function startWatching(info)
    if watching then return end
    if hosting then return end
    watching = true
    hostSid = info.host
    target = info.cam
    pcall(function() exports[GetCurrentResourceName()]:Close() end)
    local phoneView = L.PhoneFrame ~= false
    SendNUIMessage({ action = 'live', mode = 'watch', title = info.title, name = info.name, elapsed = info.elapsed or 0, viewers = info.viewers or 1, phone = phoneView, chat = info.chat or {} })
    -- 가로 휴대폰 칸은 화면 가운데만 보여요 → 그만큼 화각을 넓혀서 기자 화면이 칸에 다 들어오게 해요
    local function viewFov(f)
        if not phoneView then return f end
        local w, h = GetActiveScreenResolution()
        local frac = math.min(L.PhoneWidth or 0.72, 1.8 * (h > 0 and h / w or 0.5625))
        local t = math.tan(math.rad(f) / 2) / math.max(0.3, frac)
        return math.deg(2 * math.atan(t))
    end

    CreateThread(function()
        -- 첫 화면을 기다려요 (기자가 아직 안 움직였을 때)
        local t = GetGameTimer() + 3000
        while watching and not target and GetGameTimer() < t do Wait(50) end
        if not watching then return end
        if not target then
            local ped = GetPlayerPed(GetPlayerFromServerId(hostSid))
            if ped and ped ~= 0 and DoesEntityExist(ped) then
                local c = GetEntityCoords(ped)
                target = { x = c.x, y = c.y, z = c.z + 1.6, rx = 0.0, ry = 0.0, rz = GetEntityHeading(ped), fov = 50.0 }
            else
                return stopWatching('라이브 화면을 받지 못했어요. 잠시 후 다시 해 주세요.', true)
            end
        end
        local cur = { x = target.x, y = target.y, z = target.z, rx = target.rx, ry = target.ry, rz = target.rz, fov = target.fov }
        SetFocusPosAndVel(cur.x, cur.y, cur.z, 0.0, 0.0, 0.0)
        viewCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
        SetCamCoord(viewCam, cur.x, cur.y, cur.z)
        SetCamRot(viewCam, cur.rx, cur.ry, cur.rz, 2)
        SetCamFov(viewCam, math.min(120.0, viewFov(cur.fov)))
        RenderScriptCams(true, true, 600, true, false)

        local me = PlayerPedId()
        local hp = GetEntityHealth(me)
        local focusAt, voiceAt, lastT = 0, 0, GetGameTimer()
        while watching do
            local now = GetGameTimer()
            local dt = math.min((now - lastT) / 1000.0, 0.2)
            lastT = now
            local k = 1.0 - math.exp(-dt * 10.0)
            local tg = target
            if (tg.x - cur.x) ^ 2 + (tg.y - cur.y) ^ 2 + (tg.z - cur.z) ^ 2 > 400.0 then k = 1.0 end   -- 20m 넘게 튀면 바로 옮겨요
            cur.x = cur.x + (tg.x - cur.x) * k
            cur.y = cur.y + (tg.y - cur.y) * k
            cur.z = cur.z + (tg.z - cur.z) * k
            cur.rx = cur.rx + angDiff(cur.rx, tg.rx) * k
            cur.ry = cur.ry + angDiff(cur.ry, tg.ry) * k
            cur.rz = cur.rz + angDiff(cur.rz, tg.rz) * k
            cur.fov = cur.fov + (tg.fov - cur.fov) * k
            SetCamCoord(viewCam, cur.x, cur.y, cur.z)
            SetCamRot(viewCam, cur.rx, cur.ry, cur.rz, 2)
            SetCamFov(viewCam, math.max(5.0, math.min(120.0, viewFov(cur.fov))))
            if now - focusAt > 250 then
                SetFocusPosAndVel(cur.x, cur.y, cur.z, 0.0, 0.0, 0.0)
                focusAt = now
            end
            if now - voiceAt > 1000 then
                voiceTick()
                voiceAt = now
            end
            HideHudAndRadarThisFrame()
            DisableAllControlActions(0)
            EnableControlAction(0, 245, true)   -- 채팅
            EnableControlAction(0, 249, true)   -- 말하기
            if IsDisabledControlJustPressed(0, 191) then openChatInput() end   -- Enter: 댓글 쓰기
            if IsDisabledControlJustPressed(0, 22) then   -- Space: 휴대폰 ↔ 전체 화면
                phoneView = not phoneView
                SendNUIMessage({ action = 'live', mode = 'frame', phone = phoneView })
            end
            if IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) or IsDisabledControlJustPressed(0, 202) then
                stopWatching('라이브 시청을 끝냈어요.', true)
                break
            end
            me = PlayerPedId()
            local h = GetEntityHealth(me)
            if IsEntityDead(me) or h < hp - 5 then
                stopWatching('다쳐서 라이브 시청을 멈췄어요.', true)
                break
            end
            hp = math.max(hp, h)
            Wait(0)
        end
    end)
end

RegisterNetEvent('bnd_phone:client:liveWatch', function(info)
    if type(info) == 'table' and info.host then startWatching(info) end
end)

RegisterNetEvent('bnd_phone:client:liveCam', function(c)
    if watching and type(c) == 'table' then target = c end
end)

RegisterNetEvent('bnd_phone:client:liveEnded', function(reason)
    stopWatching(reason or '라이브가 끝났어요.', false)
end)

RegisterNetEvent('bnd_phone:client:liveViewers', function(n)
    SendNUIMessage({ action = 'live', mode = 'viewers', viewers = tonumber(n) or 0 })
end)

-- 라이브 시작 · 끝 알림 (뉴스 앱 새로 고침 + 시작 알림)
RegisterNetEvent('bnd_phone:client:liveNotify', function(info)
    SendNUIMessage({ action = 'liveState', live = info })
    if info and info.host ~= GetPlayerServerId(PlayerId()) then
        pcall(function() exports[GetCurrentResourceName()]:AppNotify('news', '🔴 LIVE · 선누도 뉴스', ('%s 기자 · %s'):format(info.name or '', info.title or '')) end)
    end
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    if watching then stopWatching(nil, false) end
    viewfinder(false)
    dropProp()
end)
