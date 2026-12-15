--[[
    선누도 NPC 대화창

    다른 모드에서 이렇게 써요 (클라이언트):
        exports.bnd_npc:Talk({
            ped = 점원Ped,
            name = '편의점 점원',
            text = '어서 오세요!',
            options = {
                { id = 'buy',  label = '물건 사기', icon = 'cart' },
                { id = 'exit', label = '나가기',    icon = 'exit' },
            },
        }, function(id)          -- 고른 메뉴 id (ESC 로 닫으면 nil)
            ...
        end)
        exports.bnd_npc:Say('이미 신분증을 소지하고 계십니다')   -- 대화창은 그대로, 대사만 바꾸기
        exports.bnd_npc:Close()                                   -- 대화창 닫기
        exports.bnd_npc:IsTalking()

    아이콘: cart · scale · donate · store · exit · chat · info · id · heal · car · money · job · back

    설명 창 (갱단 창설 · 습격 작전처럼 조건을 보여 주고 버튼으로 정하는 창):
        exports.bnd_npc:Panel({
            title = '갱단 창설', icon = 'job', desc = '설명',
            items = { { id = 'a', title = '작전 이름', meta = '보통 · 2명', desc = '...', reward = '...', rows = {...}, info = '...' } },  -- (선택) 고르는 목록
            section = '갱단 창설 조건',
            rows = { { label = '평판 -500 이하', ok = true }, { label = '창설 비용', ok = false, text = '현금 부족' } },
            info = '아래 작은 안내',
            input = { label = '갱단 이름', placeholder = '2~12글자', max = 12 },   -- (선택) 글 입력
            buttons = { { id = 'ok', label = '갱단 창설', primary = true }, { id = 'cancel', label = '취소' } },
        }, function(id, d) end)   -- d = { item = 고른 목록 id, input = 입력한 글 } · 조건(rows)이 하나라도 안 되면 primary 버튼은 못 눌러요
]]

local T = nil   -- 지금 대화 중 { ped, cb, cam }

local function camOn(ped)
    local cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    local head = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
    -- NPC 앞쪽 살짝 옆에서, 얼굴이 화면 오른쪽에 오게
    local from = GetOffsetFromEntityInWorldCoords(ped, -0.25, 1.25, 0.0)
    SetCamCoord(cam, from.x, from.y, head.z + 0.02)
    PointCamAtPedBone(cam, ped, 31086, 0.32, 0.0, -0.08, true)
    SetCamFov(cam, 38.0)
    RenderScriptCams(true, true, 600, true, true)
    return cam
end

local function camOff(cam)
    RenderScriptCams(false, true, 500, true, true)
    if cam then DestroyCam(cam, false) end
end

local function finish(id)
    if not T then return end
    local t = T
    T = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    camOff(t.cam)
    if t.ped and DoesEntityExist(t.ped) then ClearPedTasks(t.ped) end
    if t.cb then
        local ok, err = pcall(t.cb, id)
        if not ok then print('[bnd_npc] ' .. tostring(err)) end
    end
end

exports('Talk', function(opts, cb)
    if T then finish(nil) end
    opts = opts or {}
    local ped = opts.ped
    T = { ped = ped, cb = cb }
    if ped and DoesEntityExist(ped) then
        -- NPC 가 나를 보고 인사해요
        TaskTurnPedToFaceEntity(ped, PlayerPedId(), 800)
        TaskLookAtEntity(ped, PlayerPedId(), -1, 2048, 3)
        if opts.speech ~= false then PlayPedAmbientSpeechNative(ped, opts.speech or 'GENERIC_HI', 'SPEECH_PARAMS_FORCE') end
        TaskTurnPedToFaceEntity(PlayerPedId(), ped, 800)
        if opts.camera ~= false then T.cam = camOn(ped) end
    end
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', name = opts.name or '', text = opts.text or '', options = opts.options or {} })
end)

exports('Say', function(text, options)
    if not T then return end
    SendNUIMessage({ action = 'say', text = text or '', options = options })
end)

exports('Close', function() finish(nil) end)

-- 설명 창
local P = nil   -- { cb }
local function panelDone(id, d)
    if not P then return end
    local p = P
    P = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'panelClose' })
    if p.cb then
        local ok, err = pcall(p.cb, id, d or {})
        if not ok then print('[bnd_npc] ' .. tostring(err)) end
    end
end
exports('Panel', function(opts, cb)
    if T then finish(nil) end
    if P then panelDone(nil) end
    P = { cb = cb }
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'panel', data = opts or {} })
end)
exports('ClosePanel', function() panelDone(nil) end)
exports('IsPanelOpen', function() return P ~= nil end)
RegisterNUICallback('panelPick', function(d, cb)
    cb('ok')
    d = d or {}
    panelDone(d.id, { item = d.item, input = d.input })
end)
exports('IsTalking', function() return T ~= nil end)

RegisterNUICallback('pick', function(d, cb)
    cb('ok')
    if not T then return end
    if T.keep then return end
    local id = d and d.id
    -- 메뉴를 고르면 일단 알려 주고, 고른 쪽에서 Say 로 이어 가거나 Close 해요.
    -- (고른 쪽이 아무것도 안 하면 바로 닫혀요)
    local t = T
    if t.cb then
        T.picking = true
        local ok, keepOpen = pcall(t.cb, id, true)
        if T == t then
            T.picking = false
            if not ok or keepOpen ~= true then
                t.cb = nil
                finish(id)
            end
        end
    else
        finish(id)
    end
end)

RegisterNUICallback('close', function(_, cb)
    cb('ok')
    finish(nil)
end)

-- 대화 중에는 아무 데도 안 가게
CreateThread(function()
    while true do
        if P and not T then
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true)
            Wait(0)
        elseif T then
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true)   -- 무전 (말하기)
            if T.ped and (not DoesEntityExist(T.ped) or #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(T.ped)) > 6.0) then finish(nil) end
            Wait(0)
        else
            Wait(300)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and P then SetNuiFocus(false, false) end
    if res == GetCurrentResourceName() and T then
        SetNuiFocus(false, false)
        camOff(T.cam)
    end
end)
