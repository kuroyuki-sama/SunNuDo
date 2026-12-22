local QBCore = exports['qb-core']:GetCoreObject()

local isOpen = false
local inCamera = false
local callState = nil   -- nil | 'ringing' | 'calling' | 'talking'
local speakerOn = false -- 스피커폰 켬 (전화를 귀에 안 대고 손에 들어요)
local phoneProp = nil

--------------------------------------------------------------------------------
-- 설정 (내 컴퓨터에 저장)
--------------------------------------------------------------------------------
local function loadSettings()
    local raw = GetResourceKvpString('bnd_phone_settings')
    local ok, t = pcall(json.decode, raw or '{}')
    if not ok or type(t) ~= 'table' then t = {} end
    return t
end

local function clock()
    return ('%02d:%02d'):format(GetClockHours(), GetClockMinutes())
end

--------------------------------------------------------------------------------
-- 손에 휴대폰 들기
--------------------------------------------------------------------------------
local ANIM_DICT = 'cellphone@'

local function loadDict(dict)
    RequestAnimDict(dict)
    local t = GetGameTimer() + 3000
    while not HasAnimDictLoaded(dict) and GetGameTimer() < t do Wait(10) end
end

local function removeProp()
    if phoneProp and DoesEntityExist(phoneProp) then DeleteEntity(phoneProp) end
    phoneProp = nil
end

local function isDown()
    local md = (QBCore.Functions.GetPlayerData() or {}).metadata or {}
    return md.isdead or md.inlaststand or LocalPlayer.state.isDead
end

local function holdPhone(clip)
    local ped = PlayerPedId()
    if isDown() then return end   -- 기절 중엔 누운 자세 그대로 (휴대폰 드는 동작 · 소품 없이)
    if IsPedInAnyVehicle(ped, false) then ANIM_DICT = 'anim@cellphone@in_car@ps' else ANIM_DICT = 'cellphone@' end
    loadDict(ANIM_DICT)
    if not phoneProp then
        local model = GetHashKey('prop_npc_phone_02')
        RequestModel(model)
        local t = GetGameTimer() + 3000
        while not HasModelLoaded(model) and GetGameTimer() < t do Wait(10) end
        local c = GetEntityCoords(ped)
        phoneProp = CreateObject(model, c.x, c.y, c.z + 0.2, true, true, false)
        AttachEntityToEntity(phoneProp, ped, GetPedBoneIndex(ped, 28422), 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, true, true, false, true, 1, true)
        SetModelAsNoLongerNeeded(model)
    end
    TaskPlayAnim(ped, ANIM_DICT, clip, 3.0, 3.0, -1, 50, 0, false, false, false)
end

local function putAway()
    local ped = PlayerPedId()
    if callState == 'talking' or callState == 'calling' then
        holdPhone(speakerOn and 'cellphone_text_read_base' or 'cellphone_call_listen_base')
        return
    end
    StopAnimTask(ped, ANIM_DICT, 'cellphone_text_read_base', 2.5)
    StopAnimTask(ped, ANIM_DICT, 'cellphone_call_listen_base', 2.5)
    removeProp()
end

local function refreshAnim()
    if callState == 'talking' or callState == 'calling' then
        if speakerOn then StopAnimTask(PlayerPedId(), ANIM_DICT, 'cellphone_call_listen_base', 2.5) end
        holdPhone(speakerOn and 'cellphone_text_read_base' or 'cellphone_call_listen_base')
    elseif isOpen then
        holdPhone('cellphone_text_read_base')
    else
        putAway()
    end
end

--------------------------------------------------------------------------------
-- 열기 / 닫기
--------------------------------------------------------------------------------
local function canUse()
    local pd = QBCore.Functions.GetPlayerData()
    if not pd or not pd.citizenid then return false end
    local meta = pd.metadata or {}
    -- 기절했을 때도 휴대폰은 쓸 수 있어요 (EMS 부르기 · 문자 · 전화)
    if meta.ishandcuffed or IsPedCuffed(PlayerPedId()) then return false, '수갑을 차고 있어서 휴대폰을 쓸 수 없어요.' end
    if Config.RequireItem then
        local has = false
        local ok = pcall(function() has = QBCore.Functions.HasItem(Config.ItemName) end)
        if not ok or not has then return false, '휴대폰이 없어요.' end
    end
    return true
end

-- 휴대폰을 든 채로 걸어 다닐 수 있게: 게임 입력은 살려 두고, 화면 돌리기 · 공격 · 무기 · 일시정지만 막아요.
-- 휴대폰에서 글자를 칠 때(typing)는 전부 막아요 (WASD 를 치면 걸어가지 않게)
local typing = false
-- 글자 칠 땐 게임 입력을 아예 넘기지 않아요 (KeepInput 끄기)
--   → T(채팅) · E(상호작용) · L(차 잠금) · 1~5(퀵슬롯) 같은 키 설정 명령이 같이 실행되지 않게
RegisterNUICallback('typing', function(d, cb)
    typing = d and d.on == true
    if isOpen and not inCamera then SetNuiFocusKeepInput(not typing) end
    cb('ok')
end)

local function walkLoop()
    CreateThread(function()
        while isOpen do
            if not inCamera then
                if typing then
                    DisableAllControlActions(0)
                else
                    for _, c in ipairs({ 1, 2, 24, 25, 37, 14, 15, 16, 17, 99, 100, 106, 140, 141, 142, 257, 263, 264, 199, 200, 245, 44 }) do
                        DisableControlAction(0, c, true)
                    end
                end
            end
            Wait(0)
        end
    end)
end

local function openPhone()
    if isOpen or inCamera then return end
    local ok, why = canUse()
    if not ok then
        if why then QBCore.Functions.Notify(why, 'error') end
        return
    end
    -- 손에 총 · 물건을 들고 있으면 먼저 넣어요 (휴대폰이랑 같이 들리지 않게)
    local ped = PlayerPedId()
    if GetSelectedPedWeapon(ped) ~= GetHashKey('WEAPON_UNARMED') then
        if GetResourceState('qb-weapons') == 'started' then TriggerEvent('qb-weapons:client:Holster') end
        SetCurrentPedWeapon(ped, GetHashKey('WEAPON_UNARMED'), true)
    end
    isOpen = true
    typing = false
    LocalPlayer.state:set('bnd_phoneOpen', true, false)   -- 기절 화면(bnd_death)이 마우스를 비켜 줘요
    SetNuiFocus(true, true)
    SetNuiFocusKeepInput(true)
    walkLoop()
    SendNUIMessage({ action = 'open', time = clock(), settings = loadSettings(), wallpapers = Config.Wallpapers, services = Config.Services, radio = Config.Radio,
        library = Config.Music.Library, speakerOn = Config.Music.Speaker ~= false })
    refreshAnim()
end

local function closePhone()
    if not isOpen then return end
    isOpen = false
    typing = false
    LocalPlayer.state:set('bnd_phoneOpen', false, false)
    SetNuiFocusKeepInput(false)
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    refreshAnim()
end

RegisterCommand('phone', function()
    if isOpen and typing then return end   -- 휴대폰에 글자 치다가 M 을 눌러도 안 닫혀요
    if isOpen then closePhone() else openPhone() end
end, false)
RegisterKeyMapping('phone', '휴대폰 열기 (선누도)', 'keyboard', Config.OpenKey)

-- 휴대폰을 닫은 채로 X: 통화 끊기 · 오는 전화 거절 (작은 통화 카드). X 는 이모트 멈추기(bnd_start)와 같이 눌려요
RegisterCommand('+bnd_phone_hangup', function()
    if not isOpen and callState then SendNUIMessage({ action = 'hangup' }) end
end, false)
RegisterCommand('-bnd_phone_hangup', function() end, false)
RegisterKeyMapping('+bnd_phone_hangup', '통화 끊기 · 거절 (휴대폰 닫혀 있을 때, 선누도)', 'keyboard', 'X')

exports('IsOpen', function() return isOpen end)
exports('Open', openPhone)
exports('Close', closePhone)

-- 휴대폰이 열려 있는 동안 시계를 맞춰 줘요
CreateThread(function()
    while true do
        if isOpen then SendNUIMessage({ action = 'time', time = clock() }) end
        Wait(5000)
    end
end)

-- 죽거나 수갑을 차거나 휴대폰을 잃어버리면 닫기
CreateThread(function()
    while true do
        Wait(1000)
        if isOpen and not canUse() then closePhone() end
    end
end)

--------------------------------------------------------------------------------
-- 휴대폰 화면 ↔ 게임
--------------------------------------------------------------------------------
RegisterNUICallback('close', function(_, cb)
    closePhone()
    cb('ok')
end)

-- 경찰 앱: 위치를 도로 이름 · 동네 · 내 거리로, 차 모델을 이름으로 바꿔요 (게임 쪽에서만 알 수 있어요)
local function placeOf(x, y, z)
    local s1, s2 = GetStreetNameAtCoord(x, y, z)
    local st = GetStreetNameFromHashKey(s1)
    if s2 ~= 0 then st = st .. ' / ' .. GetStreetNameFromHashKey(s2) end
    local zone = GetLabelText(GetNameOfZone(x, y, z))
    if zone == 'NULL' then zone = '' end
    return st, zone
end
function annotatePolice(res)
    local my = GetEntityCoords(PlayerPedId())
    local function fill(o)
        if not (o and o.x and o.y) then return end
        o.street, o.zone = placeOf(o.x, o.y, o.z or 0.0)
        o.dist = math.floor(#(my - vector3(o.x, o.y, o.z or my.z)) + 0.5)
        if o.vmodel then
            local m = GetDisplayNameFromVehicleModel(o.vmodel)
            local l = GetLabelText(m)
            o.vehicle = (l ~= 'NULL' and l) or m
            o.vmodel = nil
        end
    end
    for _, i in ipairs(res.incidents or {}) do fill(i) end
    for _, o in ipairs(res.roster or {}) do fill(o) end
    for _, o in ipairs(res.wanted or {}) do fill(o) end
end

-- 휴대폰 요청은 번호를 붙여서 따로 보내요
--   (QBCore 콜백은 같은 이름 요청이 동시에 두 개면 앞의 답이 사라져서, 앱 화면이 빈 채로 멈췄어요)
local rpcSeq, rpcWait = 0, {}
local function phoneRpc(name, data, cb)
    rpcSeq = rpcSeq + 1
    local id = rpcSeq
    rpcWait[id] = cb
    TriggerServerEvent('bnd_phone:server:rpcReq', id, name, data or {})
    SetTimeout(15000, function()
        local f = rpcWait[id]
        if f then rpcWait[id] = nil f({ ok = false, error = '응답이 없어요. 잠시 후 다시 해 주세요.' }) end
    end)
end
RegisterNetEvent('bnd_phone:client:rpcRes', function(id, res)
    local f = rpcWait[id]
    if f then rpcWait[id] = nil f(res) end
end)

RegisterNUICallback('rpc', function(data, cb)
    if type(data) ~= 'table' or type(data.name) ~= 'string' then return cb({ ok = false, error = '잘못된 요청이에요.' }) end
    phoneRpc(data.name, data.data or {}, function(res)
        -- 전화 상태는 게임 쪽에서도 알아야 애니메이션을 바꿀 수 있어요
        -- (거는 중 상태는 서버가 보내는 'outgoing' 알림으로 바꿔요: 순서가 꼬이지 않게)
        if data.name == 'call.end' then callState = nil speakerOn = false refreshAnim() end
        if data.name == 'call.speaker' and res and res.ok then speakerOn = res.on == true refreshAnim() end
        if (data.name == 'call.start' or data.name == 'service.callAgency') and res and res.code == 'busy' then
            PlaySoundFrontend(-1, 'Hang_Up', 'Phone_SoundSet_Michael', true)
        end
        if (data.name == 'police.home' or data.name == 'police.wanted') and res and res.ok then annotatePolice(res) end
        cb(res or { ok = false, error = '응답이 없어요.' })
    end)
end)

RegisterNUICallback('saveSettings', function(data, cb)
    if type(data) == 'table' then
        local t = { wallpaper = tostring(data.wallpaper or 'mint'):sub(1, 20), silent = data.silent == true, lastNews = math.floor(tonumber(data.lastNews) or 0),
            musicVol = math.max(0, math.min(100, math.floor(tonumber(data.musicVol) or 50))), hearOthers = data.hearOthers ~= false, dark = data.dark == true }
        -- 벨소리: 선포티파이 곡 (서버 곡 music/… 또는 https 주소)
        local rt = type(data.ringtone) == 'table' and data.ringtone or nil
        local url = rt and tostring(rt.url or '') or ''
        if #url <= 400 and (url:sub(1, 6) == 'music/' or url:sub(1, 8) == 'https://' or url:match('^up:%x+%.%w+$')) then
            t.ringtone = { title = tostring(rt.title or ''):sub(1, 60), url = url }
        end
        SetResourceKvp('bnd_phone_settings', json.encode(t))
    end
    cb('ok')
end)

RegisterNUICallback('waypoint', function(data, cb)
    local x, y = tonumber(data and data.x), tonumber(data and data.y)
    if x and y then
        SetNewWaypoint(x, y)
        QBCore.Functions.Notify('지도에 위치를 표시했어요.', 'success')
    end
    cb('ok')
end)

--------------------------------------------------------------------------------
-- 선포티파이: GTA 라디오를 걸어 다니면서 듣기 (나만 들려요)
--------------------------------------------------------------------------------
local radioStation = nil

local function radioOff()
    radioStation = nil
    SetMobileRadioEnabledDuringGameplay(false)
    SetMobilePhoneRadioState(false)
end

local function nowPlaying()
    if not radioStation then return { station = false } end
    local id = GetAudibleMusicTrackTextId()
    local artist, song = '', ''
    if id and id ~= 0 and id ~= 1 then
        artist = GetLabelText(tostring(id) .. 'A')
        song = GetLabelText(tostring(id) .. 'S')
        if artist == 'NULL' then artist = '' end
        if song == 'NULL' then song = '' end
    end
    return { station = radioStation, artist = artist, song = song }
end

RegisterNUICallback('radio', function(data, cb)
    data = type(data) == 'table' and data or {}
    if data.action == 'play' and type(data.station) == 'string' then
        local okStation = false
        for _, s in ipairs(Config.Radio) do if s.id == data.station then okStation = true end end
        if okStation then
            radioStation = data.station
            SetAudioFlag('MobileRadioInGame', true)
            SetMobileRadioEnabledDuringGameplay(true)
            SetMobilePhoneRadioState(true)
            SetRadioToStationName(radioStation)
            local veh = GetVehiclePedIsIn(PlayerPedId(), false)
            if veh ~= 0 then SetVehRadioStation(veh, radioStation) end
        end
    elseif data.action == 'stop' then
        radioOff()
    elseif data.action == 'skip' and radioStation then
        SkipRadioForward()
    end
    Wait(300)
    cb(nowPlaying())
end)

-- 라디오를 켜 두면 다른 소리(차 문 등)에 끊기지 않게 계속 맞춰 줘요
CreateThread(function()
    while true do
        if radioStation then
            if not IsMobilePhoneRadioActive() then
                SetMobileRadioEnabledDuringGameplay(true)
                SetMobilePhoneRadioState(true)
                SetRadioToStationName(radioStation)
            end
            if isOpen then SendNUIMessage({ action = 'nowPlaying', data = nowPlaying() }) end
            Wait(2000)
        else
            Wait(1000)
        end
    end
end)

RegisterNUICallback('place', function(_, cb)
    local c = GetEntityCoords(PlayerPedId())
    local s1, s2 = GetStreetNameAtCoord(c.x, c.y, c.z)
    local name = GetStreetNameFromHashKey(s1)
    if s2 and s2 ~= 0 then name = name .. ' / ' .. GetStreetNameFromHashKey(s2) end
    cb({ place = name })
end)

--------------------------------------------------------------------------------
-- 서버에서 오는 알림 (문자, 톡톡, 전화 등)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_phone:client:push', function(kind, data)
    if GetResourceState('bnd_mdt') == 'started' then
        if kind == 'svcNew' then TriggerEvent('bnd_mdt:client:serviceCall', data)
        elseif kind == 'svcUpdate' and data and data.worker then TriggerEvent('bnd_mdt:client:serviceUpdate', data)
        elseif kind == 'policeNew' then TriggerEvent('bnd_mdt:client:serviceCall', { service = 'police', reasonLabel = data and (data.title or '새 출동') or '새 출동', body = data and data.msg or '', icon = '🚨' })
        elseif kind == 'policeInfo' then TriggerEvent('bnd_mdt:client:policeInfo', data)
        elseif kind == 'trafficMsg' then TriggerEvent('bnd_mdt:client:trafficMsg', data) end
    end
    if kind == 'incoming' then
        callState = 'ringing'
    elseif kind == 'outgoing' then
        callState = 'calling'
        refreshAnim()
    elseif kind == 'callStarted' then
        callState = 'talking'
        speakerOn = false
        refreshAnim()
    elseif kind == 'callEnded' then
        callState = nil
        speakerOn = false
        refreshAnim()
        PlaySoundFrontend(-1, 'Hang_Up', 'Phone_SoundSet_Michael', true)
    elseif kind == 'speakerNear' then
        if data and data.on then QBCore.Functions.Notify('옆 사람 스피커폰 통화가 들려요. 말하면 상대에게도 들려요.', 'primary', 4000) end
    end
    local silent = loadSettings().silent == true
    if not silent and (kind == 'sms' or kind == 'talk' or kind == 'talkInvite' or kind == 'service' or kind == 'svcNew' or kind == 'svcUpdate' or kind == 'bank' or kind == 'insta') then
        PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true)
    end
    SendNUIMessage({ action = 'push', kind = kind, data = data, open = isOpen, settings = kind == 'incoming' and loadSettings() or nil })
end)

-- 벨소리 (받는 사람) · 신호음 (거는 사람)
--   소리마다 번호를 받아서, 상태가 바뀌면 바로 멈춰요 (예전엔 2.5초마다 새로 틀어서 소리가 겹치고 안 멈췄어요)
local tone = { id = nil, kind = nil }
local function stopTone()
    if tone.id then
        StopSound(tone.id)
        ReleaseSoundId(tone.id)
    end
    tone.id, tone.kind = nil, nil
end
local function playTone(kind)
    stopTone()
    tone.id = GetSoundId()
    tone.kind = kind
    if kind == 'ring' then
        PlaySoundFrontend(tone.id, 'Remote_Ring', 'Phone_SoundSet_Michael', true)
    else
        PlaySoundFrontend(tone.id, 'Dial_and_Remote_Ring', 'Phone_SoundSet_Default', true)
    end
end

CreateThread(function()
    while true do
        local want = nil
        -- 받는 쪽 벨소리는 휴대폰 화면(NUI)이 틀어요 (기본 · 선포티파이 곡). 여기서는 거는 쪽 신호음만
        if callState == 'calling' then want = 'dial' end
        if want ~= tone.kind then
            if want then playTone(want) else stopTone() end
        elseif want and tone.id and HasSoundFinished(tone.id) then
            playTone(want)           -- 한 번 끝나면 다시 (겹치지 않게)
        end
        Wait(200)
    end
end)

AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() then stopTone() end end)

--------------------------------------------------------------------------------
-- 카메라
--------------------------------------------------------------------------------
local function upload(cfg, done)
    if GetResourceState('screenshot-basic') ~= 'started' then
        QBCore.Functions.Notify('screenshot-basic 모드가 꺼져 있어서 사진을 저장할 수 없어요.', 'error')
        return done(nil)
    end
    exports['screenshot-basic']:requestScreenshotUpload(cfg.url, cfg.field, { headers = cfg.headers or {}, encoding = 'jpg' }, function(raw)
        local ok, res = pcall(json.decode, raw or '')
        if not ok or type(res) ~= 'table' then return done(nil) end
        local url = res.url
        if not url and type(res.attachments) == 'table' and res.attachments[1] then url = res.attachments[1].url end
        if not url and type(res.data) == 'table' then url = res.data.url end
        done(url)
    end)
end

-- 미리보기가 안 될 때만 쓰는 예전 방식 (screenshot-basic 으로 전체 화면 찍기)
local function fallbackShot(cfg)
    SendNUIMessage({ action = 'cameraHint', hide = true })
    Wait(50)
    upload(cfg, function(url)
        if url then
            phoneRpc('gallery.add', { url = url }, function(res)
                if res and res.ok then QBCore.Functions.Notify('갤러리에 사진을 저장했어요.', 'success')
                else QBCore.Functions.Notify((res and res.error) or '사진을 저장하지 못했어요.', 'error') end
            end)
        else
            QBCore.Functions.Notify('사진을 올리지 못했어요. 저장소 설정을 확인해 주세요.', 'error')
        end
        SendNUIMessage({ action = 'cameraHint', hide = false })
    end)
    PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_Soundset_Franklin', true)
end

local camCfg, selfie, camCursor, openGalleryAfter = nil, false, false, false
local camPan, nextAim = { x = 0.0, y = 0.0 }, 0

local function setCamCursor(on)
    camCursor = on
    SetNuiFocus(on, on)
    SetNuiFocusKeepInput(on)
    SendNUIMessage({ action = 'camCursor', on = on })
end

local function flipCam()
    selfie = not selfie
    Citizen.InvokeNative(0x2491A93618B7D838, selfie)
end

local function cameraLoop()
    QBCore.Functions.TriggerCallback('bnd_phone:server:camera', function(cfg)
        if not cfg then
            QBCore.Functions.Notify('사진 저장소가 설정되지 않았어요. (bnd_phone/config.lua 의 Config.Camera)', 'error', 8000)
            SendNUIMessage({ action = 'camera', on = false })
            SetNuiFocus(true, true)
            SetNuiFocusKeepInput(true)
            inCamera = false
            return
        end
        camCfg, selfie, camCursor, openGalleryAfter = cfg, false, false, false
        camPan = { x = 0.0, y = 0.0 }
        DestroyMobilePhone()
        CreateMobilePhone(0)
        CellCamActivate(true, true)
        removeProp()
        SendNUIMessage({ action = 'camera', on = true, cfg = { image = cfg.image, video = cfg.video }, max = Config.Camera.VideoSeconds or 15 })
        local wasTalking = nil
        while inCamera do
            Wait(0)
            -- 게임에서 말하는 중일 때만 동영상에 목소리를 담아요 (디스코드 등 게임 밖 대화는 안 담기게)
            local talking = NetworkIsPlayerTalking(PlayerId())
            if talking ~= wasTalking then
                wasTalking = talking
                SendNUIMessage({ action = 'camTalk', on = talking })
            end
            HideHudComponentThisFrame(7) HideHudComponentThisFrame(8) HideHudComponentThisFrame(9)
            HideHudComponentThisFrame(6) HideHudComponentThisFrame(19)
            HideHudAndRadarThisFrame()
            DisableControlAction(0, 199, true) -- 일시정지 메뉴 막기
            DisableControlAction(0, 200, true)
            -- 마우스 휠은 무기 바꾸기 대신 확대/축소
            for _, c in ipairs({ 14, 15, 16, 17, 37, 99, 100, 261, 262 }) do DisableControlAction(0, c, true) end
            DisableControlAction(0, 19, true)   -- ALT (커서 전환에 써요)
            -- 휴대폰 기본 입력(Enter · 마우스 클릭 · 오른쪽 클릭 · 방향키)은 꺼요.
            -- 클릭할 때마다 사진이 찍히거나 나가지는 문제 때문에, 키보드 키만 따로 읽어요.
            for _, c in ipairs({ 172, 173, 174, 175, 176, 177, 178, 179, 180, 181 }) do DisableControlAction(0, c, true) end
            local rmb = not camCursor and IsDisabledControlPressed(0, 25)
            DisableControlAction(0, 24, true) DisableControlAction(0, 25, true)
            if camCursor or rmb then
                DisableControlAction(0, 1, true) DisableControlAction(0, 2, true)   -- 화면 안 돌아가게
            end
            -- 오른쪽 마우스를 누른 채 움직이면: 찍히는 구도(화면 안 위치)를 옮겨요
            if rmb then
                local dx, dy = GetDisabledControlNormal(0, 1), GetDisabledControlNormal(0, 2)
                if dx ~= 0.0 or dy ~= 0.0 then
                    camPan.x = math.max(-1.0, math.min(1.0, camPan.x + dx * 1.6))
                    camPan.y = math.max(-1.0, math.min(1.0, camPan.y + dy * 1.6))
                    SendNUIMessage({ action = 'camPan', x = camPan.x, y = camPan.y })
                end
            end
            -- 셀카일 때는 얼굴이 가운데 오게 따라가요
            if GetGameTimer() > nextAim then
                nextAim = GetGameTimer() + 40
                if selfie then
                    local hp = GetPedBoneCoords(PlayerPedId(), 31086, 0.0, 0.0, 0.0)
                    local on, sx, sy = GetScreenCoordFromWorldCoord(hp.x, hp.y, hp.z)
                    if on then SendNUIMessage({ action = 'camAim', x = sx, y = sy + 0.12 }) end
                else
                    SendNUIMessage({ action = 'camAim', x = 0.5, y = 0.5 })
                end
            end
            if IsDisabledControlJustPressed(0, 19) then
                setCamCursor(not camCursor)
            elseif IsDisabledControlJustPressed(0, 191) or IsDisabledControlJustPressed(0, 201) then   -- Enter: 찍기 / 녹화
                SendNUIMessage({ action = 'camKey', k = 'shoot' })
                Wait(250)
            elseif IsDisabledControlJustPressed(0, 188) then         -- ↑: 사진 / 동영상
                SendNUIMessage({ action = 'camKey', k = 'mode' })
            elseif IsDisabledControlJustPressed(0, 189) then         -- ←: 가로 / 세로
                SendNUIMessage({ action = 'camKey', k = 'land' })
            elseif IsDisabledControlJustPressed(0, 190) then         -- →: 셀카 / 뒤 카메라
                flipCam()
            elseif IsControlJustPressed(0, 45) then                  -- R: 구도 가운데로
                camPan = { x = 0.0, y = 0.0 }
                SendNUIMessage({ action = 'camPan', x = 0.0, y = 0.0 })
            elseif IsDisabledControlJustPressed(0, 15) or IsDisabledControlJustPressed(0, 17) or IsDisabledControlJustPressed(0, 261) then
                SendNUIMessage({ action = 'camKey', k = 'zoomIn' })
            elseif IsDisabledControlJustPressed(0, 14) or IsDisabledControlJustPressed(0, 16) or IsDisabledControlJustPressed(0, 262) then
                SendNUIMessage({ action = 'camKey', k = 'zoomOut' })
            elseif IsDisabledControlJustPressed(0, 194) or IsDisabledControlJustPressed(0, 200) or IsDisabledControlJustPressed(0, 202) then -- Backspace / ESC: 나가기
                inCamera = false
            end
        end
        if camCursor then SetNuiFocusKeepInput(false) camCursor = false end
        CellCamActivate(false, false)
        DestroyMobilePhone()
        SendNUIMessage({ action = 'camera', on = false })   -- 녹화 중이었으면 거기까지 저장돼요
        if isOpen then
            SetNuiFocus(true, true)
            SetNuiFocusKeepInput(true)
            refreshAnim()
            if openGalleryAfter then SendNUIMessage({ action = 'openApp', app = 'gallery' }) end
        else
            SetNuiFocus(false, false)
        end
    end)
end

-- 휴대폰 화면 안 버튼 (ALT 로 커서를 켜고 눌러요)
RegisterNUICallback('camAction', function(d, cb)
    cb('ok')
    if not inCamera then return end
    if d.act == 'flip' then flipCam()
    elseif d.act == 'gallery' then openGalleryAfter = true inCamera = false
    elseif d.act == 'exit' then inCamera = false end
end)

RegisterNUICallback('camFallbackShot', function(_, cb)
    cb('ok')
    if inCamera and camCfg then CreateThread(function() fallbackShot(camCfg) end) end
end)

RegisterNUICallback('camSound', function(d, cb)
    cb('ok')
    if d.k == 'shot' then PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_Soundset_Franklin', true)
    else PlaySoundFrontend(-1, 'Start', 'DLC_HEIST_HACKING_SNAKE_SOUNDS', true) end
end)

-- 방송국 앱 (기자만 보여요): 휴대폰을 닫고 신문 창(bnd_press)을 열어요
-- 끼임 탈출: 차 · 벽 · 물건에 끼었을 때 가까운 안전한 자리로 빼 줘요
local function safeSpotNear(p)
    local ok, c = GetSafeCoordForPed(p.x, p.y, p.z, true, 16)
    if ok and #(c - p) < 60.0 then return c end
    ok, c = GetSafeCoordForPed(p.x, p.y, p.z, false, 0)
    if ok and #(c - p) < 60.0 then return c end
    local ok2, node = GetClosestVehicleNode(p.x, p.y, p.z, 1, 3.0, 0)
    if ok2 and #(node - p) < 80.0 then return node + vector3(1.5, 1.5, 0.0) end
    return p + vector3(0.0, 0.0, 1.0)
end

RegisterNUICallback('unstuck', function(d, cb)
    cb('ok')
    closePhone()
    local waitS = tonumber(d.wait) or 3
    CreateThread(function()
        local ped = PlayerPedId()
        local start = GetEntityCoords(ped)
        local hp = GetEntityHealth(ped)
        QBCore.Functions.Notify(('%d초 동안 움직이지 마세요. 끼인 곳에서 빼 드릴게요.'):format(waitS), 'primary', waitS * 1000)
        local untilAt = GetGameTimer() + waitS * 1000
        while GetGameTimer() < untilAt do
            Wait(100)
            ped = PlayerPedId()
            if IsEntityDead(ped) or GetEntityHealth(ped) < hp - 5 or #(GetEntityCoords(ped) - start) > 2.5 then
                return QBCore.Functions.Notify('움직이거나 다쳐서 끼임 탈출을 멈췄어요.', 'error')
            end
        end
        ped = PlayerPedId()
        -- 안전벨트 풀기
        local belt = false
        pcall(function() belt = exports['qb-smallresources']:HasSeatbeltOn() end)
        if belt then ExecuteCommand('toggleseatbelt') end
        local veh = GetVehiclePedIsIn(ped, false)
        if veh ~= 0 then
            TaskLeaveVehicle(ped, veh, 16)
            Wait(300)
        end
        ClearPedTasksImmediately(ped)
        DetachEntity(ped, true, false)
        FreezeEntityPosition(ped, false)
        local p = safeSpotNear(GetEntityCoords(ped))
        DoScreenFadeOut(250)
        while not IsScreenFadedOut() do Wait(10) end
        SetEntityCoords(ped, p.x, p.y, p.z, false, false, false, false)
        local t = GetGameTimer() + 3000
        while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < t do Wait(20) end
        Wait(200)
        DoScreenFadeIn(300)
        QBCore.Functions.Notify('빠져나왔어요.', 'success')
    end)
end)

RegisterNUICallback('openPress', function(_, cb)
    cb('ok')
    closePhone()
    Wait(150)
    if GetResourceState('bnd_mdt') == 'started' then
        TriggerEvent('bnd_mdt:client:open', 'press')
        return
    end
    if GetResourceState('bnd_press') ~= 'started' then return QBCore.Functions.Notify('방송국 모드(bnd_press)가 꺼져 있어요.', 'error') end
    TriggerEvent('bnd_press:client:open')
end)

RegisterNUICallback('openMdt', function(data, cb)
    cb('ok')
    closePhone()
    Wait(150)
    if GetResourceState('bnd_mdt') ~= 'started' then return QBCore.Functions.Notify('MDT 모드(bnd_mdt)가 꺼져 있어요.', 'error') end
    TriggerEvent('bnd_mdt:client:open', data and data.app or nil)
end)

RegisterNUICallback('mdtPush', function(data, cb)
    cb('ok')
    if GetResourceState('bnd_mdt') ~= 'started' then return end
    local kind = data and data.kind
    local payload = data and data.data or {}
    if kind == 'svcNew' then
        TriggerEvent('bnd_mdt:client:serviceCall', payload)
    elseif kind == 'svcUpdate' then
        TriggerEvent('bnd_mdt:client:serviceUpdate', payload)
    elseif kind == 'policeInfo' then
        TriggerEvent('bnd_mdt:client:policeInfo', payload)
    elseif kind == 'policeNew' then
        TriggerEvent('bnd_mdt:client:serviceCall', { service = 'police', reasonLabel = payload.title or '새 출동', body = payload.msg or '', icon = '🚨' })
    end
end)

RegisterNUICallback('camera', function(_, cb)
    cb('ok')
    if inCamera then return end
    inCamera = true
    SetNuiFocus(false, false)
    CreateThread(cameraLoop)
end)

--------------------------------------------------------------------------------
-- 정리
--------------------------------------------------------------------------------
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if isOpen then SetNuiFocus(false, false) end
    if inCamera then CellCamActivate(false, false) DestroyMobilePhone() end
    if radioStation then radioOff() end
    removeProp()
    ClearPedTasks(PlayerPedId())
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    closePhone()
    radioOff()
    SendNUIMessage({ action = 'stopMusic' })
    callState = nil
    speakerOn = false
    removeProp()
end)

-- 모든 알림(QBCore 알림)을 휴대폰 알림으로: qb-core 의 Notify 가 여기로 보내요
exports('Notify', function(text, ntype, length)
    local title, body = nil, text
    if type(text) == 'table' then title, body = text.caption, text.text end
    SendNUIMessage({ action = 'sysNotify', text = tostring(body or ''), title = title and tostring(title) or nil, type = ntype or 'primary', length = tonumber(length) or 5000 })
end)

-- 다른 모드가 휴대폰 앱 알림을 띄울 때 (예: 신문 새 기사 → 뉴스 앱 알림)
--   exports.bnd_phone:AppNotify('news', '선누도 일보 · 새 기사', '기사 제목')
exports('AppNotify', function(app, title, body)
    if not loadSettings().silent then PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true) end
    SendNUIMessage({ action = 'appNotify', app = tostring(app or ''), title = tostring(title or ''), body = tostring(body or '') })
end)


--------------------------------------------------------------------------------
-- 📢 다른 사람이 주변에 트는 음악 (거리에 따라 소리 크기)
--------------------------------------------------------------------------------
local speakers = {}   -- [서버 번호] = true
local spkVol = {}

RegisterNUICallback('speaker', function(d, cb)
    cb('ok')
    TriggerServerEvent('bnd_phone:server:speaker', type(d) == 'table' and d or {})
end)

RegisterNUICallback('speakerVol', function(d, cb)
    cb('ok')
    TriggerServerEvent('bnd_phone:server:speakerVol', type(d) == 'table' and tonumber(d.vol) or nil)
end)
RegisterNetEvent('bnd_phone:client:speakerVol', function(id, vol)
    if id == GetPlayerServerId(PlayerId()) then return end
    SendNUIMessage({ action = 'spkOwnerVol', id = id, vol = vol })
end)

RegisterNetEvent('bnd_phone:client:speaker', function(id, data)
    if id == GetPlayerServerId(PlayerId()) then return end   -- 내 음악은 내 휴대폰에서 이미 들려요
    speakers[id] = data and true or nil
    if not data then spkVol[id] = nil end
    SendNUIMessage({ action = 'spk', id = id, data = data })
end)

CreateThread(function()
    Wait(3000)
    TriggerServerEvent('bnd_phone:server:speakerSync')
end)

CreateThread(function()
    local hear, hearAt = true, 0
    while true do
        if next(speakers) then
            local now = GetGameTimer()
            if now - hearAt > 2000 then hear = loadSettings().hearOthers ~= false hearAt = now end
            local me = PlayerPedId()
            local myPos = GetEntityCoords(me)
            local myVeh = GetVehiclePedIsIn(me, false)
            local range = (Config.Music.SpeakerRange or 20.0) + 0.0
            local out, changed = {}, false
            for id in pairs(speakers) do
                local v = 0.0
                local pl = GetPlayerFromServerId(id)
                if hear and pl ~= -1 then
                    local ped = GetPlayerPed(pl)
                    if ped ~= 0 and DoesEntityExist(ped) then
                        local d = #(myPos - GetEntityCoords(ped))
                        local veh = GetVehiclePedIsIn(ped, false)
                        if veh ~= 0 and veh == myVeh then
                            v = 1.0                                  -- 같은 차 안
                        elseif d < range then
                            v = (1.0 - d / range) ^ 1.5
                            if veh ~= 0 or myVeh ~= 0 then v = v * 0.35 end   -- 차 안팎은 작게 (먹먹하게)
                        end
                    end
                end
                if math.abs((spkVol[id] or -1) - v) > 0.02 then changed = true end
                spkVol[id] = v
                out[tostring(id)] = v
            end
            if changed then SendNUIMessage({ action = 'spkVol', vols = out }) end
            Wait(200)
        else
            Wait(1000)
        end
    end
end)


--------------------------------------------------------------------------------
-- 선포티파이 올린 곡 ('up:<파일>'): 서버에서 게임 연결로 받아 휴대폰 화면에 넘겨요 (화면이 이 PC 에 저장해 둬요)
--------------------------------------------------------------------------------
local B64C = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local B64T = {}
for i = 0, 63 do B64T[i] = B64C:sub(i + 1, i + 1) end
local function b64(s)
    local out, n, len = {}, 0, #s
    for i = 1, len - 2, 3 do
        local a, b, c = s:byte(i, i + 2)
        local v = (a << 16) | (b << 8) | c
        n = n + 1
        out[n] = B64T[(v >> 18) & 63] .. B64T[(v >> 12) & 63] .. B64T[(v >> 6) & 63] .. B64T[v & 63]
    end
    local rest = len % 3
    if rest == 1 then
        local v = s:byte(len) << 16
        out[n + 1] = B64T[(v >> 18) & 63] .. B64T[(v >> 12) & 63] .. '=='
    elseif rest == 2 then
        local a, b = s:byte(len - 1, len)
        local v = (a << 16) | (b << 8)
        out[n + 1] = B64T[(v >> 18) & 63] .. B64T[(v >> 12) & 63] .. B64T[(v >> 6) & 63] .. '='
    end
    return table.concat(out)
end

RegisterNUICallback('upGet', function(d, cb)
    cb('ok')
    local name = type(d) == 'table' and type(d.name) == 'string' and d.name:match('^(%x+%.%w+)$')
    if name then TriggerServerEvent('bnd_phone:server:upGet', name) end
end)
RegisterNetEvent('bnd_phone:client:upPart', function(name, i, n, raw)
    SendNUIMessage({ action = 'upChunk', name = name, i = i, n = n, b64 = b64(raw or '') })
end)
RegisterNetEvent('bnd_phone:client:upFail', function(name, why)
    SendNUIMessage({ action = 'upFail', name = name, why = why })
end)
-- 올리기 페이지 주소용: 내가 접속한 서버 (IP:포트)
RegisterNUICallback('endpoint', function(_, cb) cb({ ep = GetCurrentServerEndpoint() }) end)
