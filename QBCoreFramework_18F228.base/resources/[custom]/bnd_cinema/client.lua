-- 선누도 촬영 모드 (관리자 전용 · /촬영)
--   자유 카메라로 날아다니며 찍어요. 내 캐릭터는 제자리에 멈춰 있어요 (그동안 무적)
--   키는 다른 기능(퀵슬롯 1~5 · 인벤토리 · 휴대폰 등)과 겹치지 않게 골랐어요
local QBCore = exports['qb-core']:GetCoreObject()

local on = false
local cam
local pos, rot = vector3(0, 0, 0), { x = 0.0, y = 0.0, z = 0.0 }   -- x 위아래 · y 기울기 · z 좌우
local fov, speed = Config.Fov, Config.Speed
local opt = { dof = false, letterbox = false, hideMe = false, help = true, filter = 1, slow = 1 }
local keys = {}            -- 키프레임 { pos, rot, fov }
local segSec = Config.SegmentSeconds
local play                 -- 재생 중: { t0 }
local follow               -- 추적: { ent, off }
local focusDist, focusAt = 10.0, 0
local radarWasHidden = false

local function notify(m, t) QBCore.Functions.Notify(m, t or 'primary', 3500) end

-- 각도 · 벡터
local function dirOf(r)
    local p, y = math.rad(r.x), math.rad(r.z)
    return vector3(-math.sin(y) * math.cos(p), math.cos(y) * math.cos(p), math.sin(p))
end
local function rightOf(r)
    local y = math.rad(r.z)
    return vector3(math.cos(y), math.sin(y), 0.0)
end
local function lookAt(from, to)
    local d = to - from
    return { x = math.deg(math.atan(d.z, math.sqrt(d.x * d.x + d.y * d.y))), y = 0.0, z = -math.deg(math.atan(d.x, d.y)) }
end
local function wrap(a) a = (a + 180.0) % 360.0 - 180.0 return a end
local function lerpAng(a, b, t) return a + wrap(b - a) * t end
local function lerp(a, b, t) return a + (b - a) * t end
local function smooth(t) t = math.max(0.0, math.min(1.0, t)) return t * t * (3.0 - 2.0 * t) end
local function catmull(p0, p1, p2, p3, t)
    local t2, t3 = t * t, t * t * t
    return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
end

-- 화면 가운데가 맞는 곳 (거리 · 맞은 물체)
local function centerHit(maxDist)
    local to = pos + dirOf(rot) * (maxDist or 300.0)
    local ray = StartExpensiveSynchronousShapeTestLosProbe(pos.x, pos.y, pos.z, to.x, to.y, to.z, -1, PlayerPedId(), 7)
    local _, hit, coords, _, ent = GetShapeTestResult(ray)
    if hit == 1 then return #(coords - pos), ent end
    return nil, 0
end

local function text(str, x, y, scale, r, g, b, a)
    SetTextFont(0) SetTextScale(scale, scale) SetTextColour(r or 255, g or 255, b or 255, a or 230)
    SetTextOutline() SetTextEntry('STRING') AddTextComponentSubstringPlayerName(str) DrawText(x, y)
end

local HELP = {
    '~y~촬영 모드~s~ (관리자)',
    'W A S D 이동 · Space 위 · Q 아래 · Shift 빠르게',
    '마우스 둘러보기 · 휠 이동 속도',
    '↑ ↓ 줌 · ← → 기울이기',
    'R 키프레임 추가 · F 무빙 재생/정지 · C 키프레임 지우기',
    '- / = 키프레임 사이 시간',
    'V 아웃포커스 · U 필터 · X 레터박스',
    '6 슬로모션 · 7 내 캐릭터 숨기기 · 8 추적(가운데 사람/차)',
    '9 이 안내 숨기기 · Backspace 끝내기',
}

local function status()
    local f = Config.Filters[opt.filter]
    return ('속도 %.1f · 화각 %d · 키프레임 %d개 (%.1f초 간격) · 필터 %s · 슬로 x%.2f%s%s%s'):format(
        speed, math.floor(fov), #keys, segSec, f.label, Config.SlowMo[opt.slow],
        opt.dof and ' · 아웃포커스' or '', follow and ' · 추적 중' or '', play and ' · ~g~재생 중~s~' or '')
end

local function applyFilter()
    local f = Config.Filters[opt.filter]
    if f.name == '' then ClearTimecycleModifier() else SetTimecycleModifier(f.name) SetTimecycleModifierStrength(1.0) end
end

local function stop()
    if not on then return end
    on = false
    play, follow = nil, nil
    RenderScriptCams(false, true, 500, true, true)
    if cam then DestroyCam(cam, false) cam = nil end
    ClearFocus()
    ClearTimecycleModifier()
    SetTimeScale(1.0)
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, false)
    SetEntityInvincible(ped, false)
    if not radarWasHidden then DisplayRadar(true) end
    LocalPlayer.state:set('bnd_cinema', false, false)
    notify('촬영 모드를 껐어요.')
end

local function start()
    if on then return end
    on = true
    local ped = PlayerPedId()
    pos = GetGameplayCamCoord()
    local r = GetGameplayCamRot(2)
    rot = { x = r.x, y = 0.0, z = r.z }
    fov, speed = Config.Fov, Config.Speed
    play, follow = nil, nil
    cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', pos.x, pos.y, pos.z, rot.x, rot.y, rot.z, fov, true, 2)
    RenderScriptCams(true, true, 500, true, true)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    radarWasHidden = IsRadarHidden()
    DisplayRadar(false)            -- 미니맵 · 선누도 HUD 숨김
    LocalPlayer.state:set('bnd_cinema', true, false)   -- 이름표 등 숨김 (bnd_label)
    applyFilter()
    SetTimeScale(Config.SlowMo[opt.slow])
    notify('촬영 모드를 켰어요. 9 키로 조작법을 켜고 끌 수 있어요.', 'success')

    CreateThread(function()
        while on do
            local dt = GetFrameTime()
            DisableAllControlActions(0)
            HideHudAndRadarThisFrame()
            ped = PlayerPedId()
            if opt.hideMe then
                SetEntityLocallyInvisible(ped)
                local veh = GetVehiclePedIsIn(ped, false)
                if veh ~= 0 then SetEntityLocallyInvisible(veh) end
            end

            -- 끝내기
            if IsDisabledControlJustPressed(0, 177) then stop() break end

            -- 토글들
            if IsDisabledControlJustPressed(0, 163) then opt.help = not opt.help end
            if IsDisabledControlJustPressed(0, 0) then opt.dof = not opt.dof notify(opt.dof and '아웃포커스 켬 (가운데에 초점)' or '아웃포커스 끔') end
            if IsDisabledControlJustPressed(0, 303) then
                opt.filter = opt.filter % #Config.Filters + 1
                applyFilter()
                notify('필터: ' .. Config.Filters[opt.filter].label)
            end
            if IsDisabledControlJustPressed(0, 73) then opt.letterbox = not opt.letterbox end
            if IsDisabledControlJustPressed(0, 159) then
                opt.slow = opt.slow % #Config.SlowMo + 1
                SetTimeScale(Config.SlowMo[opt.slow])
                notify(('슬로모션 x%.2f (내 화면만)'):format(Config.SlowMo[opt.slow]))
            end
            if IsDisabledControlJustPressed(0, 161) then opt.hideMe = not opt.hideMe end
            if IsDisabledControlJustPressed(0, 162) then
                if follow then follow = nil notify('추적을 풀었어요.')
                else
                    local _, ent = centerHit(300.0)
                    local et = ent ~= 0 and GetEntityType(ent) or 0
                    if et == 1 or et == 2 then
                        follow = { ent = ent, off = pos - GetEntityCoords(ent) }
                        play = nil
                        notify('화면 가운데 ' .. (et == 1 and '사람' or '차') .. '을(를) 따라가요. 8 키로 풀어요.')
                    else notify('화면 가운데에 사람이나 차를 맞춰 주세요.', 'error') end
                end
            end
            if IsDisabledControlJustPressed(0, 84) then segSec = math.max(0.5, segSec - 0.5) end
            if IsDisabledControlJustPressed(0, 83) then segSec = math.min(60.0, segSec + 0.5) end

            -- 키프레임
            if IsDisabledControlJustPressed(0, 45) then
                keys[#keys + 1] = { pos = pos, rot = { x = rot.x, y = rot.y, z = rot.z }, fov = fov }
                notify(('키프레임 %d 저장'):format(#keys))
            end
            if IsDisabledControlJustPressed(0, 26) then keys = {} play = nil notify('키프레임을 모두 지웠어요.') end
            if IsDisabledControlJustPressed(0, 23) then
                if play then play = nil
                elseif #keys == 0 then notify('R 로 키프레임을 먼저 찍어 주세요.', 'error')
                elseif #keys == 1 then pos, rot, fov = keys[1].pos, { x = keys[1].rot.x, y = keys[1].rot.y, z = keys[1].rot.z }, keys[1].fov
                else follow = nil play = { t0 = GetGameTimer() } end
            end

            if play then
                -- 키프레임을 부드럽게 따라 지나가요 (처음 · 끝은 천천히)
                local n = #keys
                local total = (n - 1) * segSec * 1000.0
                local u = (GetGameTimer() - play.t0) / total
                if u >= 1.0 then u = 1.0 end
                local g = smooth(u) * (n - 1)
                local i = math.min(n - 1, math.floor(g) + 1)
                local f = g - (i - 1)
                local k0, k1, k2, k3 = keys[math.max(1, i - 1)], keys[i], keys[i + 1], keys[math.min(n, i + 2)]
                pos = catmull(k0.pos, k1.pos, k2.pos, k3.pos, f)
                rot = { x = lerp(k1.rot.x, k2.rot.x, f), y = lerp(k1.rot.y, k2.rot.y, f), z = lerpAng(k1.rot.z, k2.rot.z, f) }
                fov = lerp(k1.fov, k2.fov, f)
                if u >= 1.0 then play = nil end
            else
                -- 직접 조작
                local mul = IsDisabledControlPressed(0, 21) and Config.FastMul or 1.0
                local step = speed * mul * dt
                local fwd, right = dirOf(rot), rightOf(rot)
                local move = vector3(0, 0, 0)
                if IsDisabledControlPressed(0, 32) then move = move + fwd end
                if IsDisabledControlPressed(0, 33) then move = move - fwd end
                if IsDisabledControlPressed(0, 35) then move = move + right end
                if IsDisabledControlPressed(0, 34) then move = move - right end
                if IsDisabledControlPressed(0, 22) then move = move + vector3(0, 0, 1) end
                if IsDisabledControlPressed(0, 44) then move = move - vector3(0, 0, 1) end

                if IsDisabledControlJustPressed(0, 241) then speed = math.min(200.0, speed * 1.25) end
                if IsDisabledControlJustPressed(0, 242) then speed = math.max(0.2, speed / 1.25) end
                if IsDisabledControlPressed(0, 172) then fov = math.max(Config.FovMin, fov - 20.0 * dt) end
                if IsDisabledControlPressed(0, 173) then fov = math.min(Config.FovMax, fov + 20.0 * dt) end
                if IsDisabledControlPressed(0, 174) then rot.y = rot.y - 20.0 * dt end
                if IsDisabledControlPressed(0, 175) then rot.y = rot.y + 20.0 * dt end

                if follow then
                    if not DoesEntityExist(follow.ent) then follow = nil notify('따라가던 대상이 사라졌어요.')
                    else
                        follow.off = follow.off + move * step
                        local tp = GetEntityCoords(follow.ent)
                        pos = tp + follow.off
                        local la = lookAt(pos, tp)
                        rot.x, rot.z = la.x, la.z
                    end
                else
                    pos = pos + move * step
                    local sens = Config.Sensitivity * (fov / Config.Fov)
                    rot.z = wrap(rot.z - GetDisabledControlNormal(0, 1) * sens)
                    rot.x = math.max(-89.0, math.min(89.0, rot.x - GetDisabledControlNormal(0, 2) * sens))
                end
            end

            SetCamCoord(cam, pos.x, pos.y, pos.z)
            SetCamRot(cam, rot.x, rot.y, rot.z, 2)
            SetCamFov(cam, fov)
            SetFocusPosAndVel(pos.x, pos.y, pos.z, 0.0, 0.0, 0.0)   -- 카메라 주변 맵을 불러와요

            -- 아웃포커스: 가운데(추적 중이면 대상)에 초점
            if opt.dof then
                if GetGameTimer() > focusAt then
                    focusAt = GetGameTimer() + 120
                    if follow and DoesEntityExist(follow.ent) then focusDist = #(GetEntityCoords(follow.ent) - pos)
                    else focusDist = centerHit(500.0) or 500.0 end
                end
                SetUseHiDof()
                SetCamUseShallowDofMode(cam, true)
                SetCamNearDof(cam, math.max(0.1, focusDist * 0.75))
                SetCamFarDof(cam, focusDist * 1.35 + 1.0)
                SetCamDofStrength(cam, 1.0)
            else
                SetCamUseShallowDofMode(cam, false)
                SetCamDofStrength(cam, 0.0)
            end

            if opt.letterbox then
                local h = Config.Letterbox
                DrawRect(0.5, h / 2, 1.0, h, 0, 0, 0, 255)
                DrawRect(0.5, 1.0 - h / 2, 1.0, h, 0, 0, 0, 255)
            end
            if opt.help then
                for i, line in ipairs(HELP) do text(line, 0.015, 0.03 + (i - 1) * 0.024, 0.32) end
                text(status(), 0.015, 0.03 + #HELP * 0.024 + 0.008, 0.3, 160, 220, 255)
            end
            Wait(0)
        end
    end)
end

RegisterNetEvent('bnd_cinema:client:toggle', function()
    if on then stop() else start() end
end)

-- 죽거나 리소스를 끄면 정리
AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() then stop() end end)
CreateThread(function()
    while true do
        Wait(1000)
        if on and IsEntityDead(PlayerPedId()) then stop() end
    end
end)
