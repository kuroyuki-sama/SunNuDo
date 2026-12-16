-- 선누도 지도
-- 번호 지도 그림이 미니맵의 GPS 보라색 길을 가려서, 길을 직접 다시 그려 줘요.
--   1) GTA 가 계산한 웨이포인트 길을 몇 미터마다 읽어 와서
--   2) 미니맵에만 보이는 작은 보라색 점(블립)을 촘촘히 찍고
--   3) 같은 길을 "사용자 경로"로도 한 번 더 그려요 (이게 그림 위로 보이는 서버도 있어요)
-- 게임 안에서 /gpsmode 로 바꿔 볼 수 있어요: 1 = 점만, 2 = 사용자 경로만, 3 = 둘 다, 0 = 끄기

local Cfg = {
    Mode = 4,            -- 처음 방식: 4 = 목표 지점 방식 (트럭 운송 · 습격 목적지처럼 굵은 길 + 목표 표시 · 보라색)
                         --            2 = 사용자 경로(선)만 (예전 방식)
    TargetColour = 27,   -- 4번 방식: 목표 지점 · 길 색 (27 = 보라 · 트럭 운송은 5 노랑 · 습격은 1 빨강)
    TargetSprite = 1,    -- 4번 방식: 목표 지점 모양 (1 = 동그라미, 미션 목적지와 같은 모양)
    Step = 6.0,          -- 점 간격 (m) — 작을수록 선처럼 보여요
    Range = 480.0,       -- 내 앞으로 몇 m 까지 그릴지
    Scale = 0.38,        -- 점 크기
    Colour = 27,         -- 블립 색 (27 = 보라)
    RouteColour = 142,   -- 사용자 경로 색 (142 = GTA 웨이포인트 보라색)
    RouteWidth = 14,     -- 사용자 경로 굵기 (미니맵)
    Refresh = 800,       -- 다시 계산하는 간격 (ms)
}

local USE_POSTAL_ZOOM = false
if USE_POSTAL_ZOOM then
    CreateThread(function()
        SetMapZoomDataLevel(0, 0.96, 0.9, 0.08, 0.0, 0.0)
        SetMapZoomDataLevel(1, 1.6, 0.9, 0.08, 0.0, 0.0)
        SetMapZoomDataLevel(2, 8.6, 0.9, 0.08, 0.0, 0.0)
        SetMapZoomDataLevel(3, 12.3, 0.9, 0.08, 0.0, 0.0)
        SetMapZoomDataLevel(4, 22.3, 0.9, 0.08, 0.0, 0.0)
        while true do
            SetRadarZoom(1100)
            Wait(0)
        end
    end)
end

--------------------------------------------------------------------------------
local Dots = {}          -- 미리 만들어 둔 점 블립
local maxDots = math.floor(Cfg.Range / Cfg.Step) + 1
local customOn = false
local routeSlot = nil    -- 웨이포인트 길이 몇 번 슬롯에 있는지 (서버마다 달라서 찾아요)

local function dot(i)
    local b = Dots[i]
    if b and DoesBlipExist(b) then return b end
    b = AddBlipForCoord(0.0, 0.0, 0.0)
    SetBlipSprite(b, 1)
    SetBlipScale(b, Cfg.Scale)
    SetBlipColour(b, Cfg.Colour)
    SetBlipAsShortRange(b, false)
    SetBlipHiddenOnLegend(b, true)
    SetBlipPriority(b, 1)
    SetBlipDisplay(b, 0)
    Dots[i] = b
    return b
end

local function hideDots(from)
    for i = from, #Dots do
        if Dots[i] and DoesBlipExist(Dots[i]) then SetBlipDisplay(Dots[i], 0) end
    end
end

local function clearCustom()
    if customOn then
        ClearGpsCustomRoute()
        SetGpsCustomRouteRender(false, 0, 0)
        customOn = false
    end
end

local function posAlong(dist, slot)
    local ok, p = GetPosAlongGpsTypeRoute(true, dist, slot)
    if ok and p and (p.x ~= 0.0 or p.y ~= 0.0) then return p end
end

local function findSlot()
    if routeSlot and posAlong(Cfg.Step * 2, routeSlot) then return routeSlot end
    for s = 0, 2 do
        if posAlong(Cfg.Step * 2, s) then routeSlot = s return s end
    end
end

-- 길 전체(출발점부터)를 읽어 온 다음, 내 위치에서 가장 가까운 점부터 앞쪽만 남겨요.
-- (GTA 가 주는 길은 웨이포인트를 찍은 자리부터라, 그냥 쓰면 지나온 길이 계속 남아요)
local SEARCH = 3000.0     -- 이만큼(m)까지 읽어서 내 위치를 찾아요
local function samplePoints()
    local slot = findSlot()
    if not slot then return nil end
    local all, last = {}, nil
    local d, step = 0.0, Cfg.Step
    while d <= SEARCH do
        local p = posAlong(d, slot)
        if not p then break end
        if last and #(p - last) < 0.5 then break end   -- 길 끝
        all[#all + 1] = p
        last = p
        d = d + step
    end
    if #all < 2 then return nil end
    local me = GetEntityCoords(PlayerPedId())
    local best, bd = 1, math.huge
    for i, p in ipairs(all) do
        local dd = #(p - me)
        if dd < bd then best, bd = i, dd end
    end
    local pts = { me }
    for i = best + 1, #all do
        pts[#pts + 1] = all[i]
        if #pts >= maxDots then break end
    end
    return pts
end

local function draw(pts)
    local mode = Cfg.Mode
    -- 점
    if mode == 1 or mode == 3 then
        for i, p in ipairs(pts) do
            local b = dot(i)
            SetBlipCoords(b, p.x, p.y, p.z)
            SetBlipDisplay(b, 5)   -- 5 = 미니맵에만
        end
        hideDots(#pts + 1)
    else
        hideDots(1)
    end
    -- 사용자 경로
    if (mode == 2 or mode == 3) and #pts > 1 then
        ClearGpsCustomRoute()
        StartGpsCustomRoute(Cfg.RouteColour, true, true)
        for _, p in ipairs(pts) do AddPointToGpsCustomRoute(p.x, p.y, p.z) end
        SetGpsCustomRouteRender(true, Cfg.RouteWidth, 0)
        customOn = true
    else
        clearCustom()
    end
end

-- 4번 방식: 웨이포인트 자리에 미션처럼 '길 안내 블립' 을 하나 세워요 (GTA 가 굵은 길로 그려 줘요)
local targetBlip, targetAt = nil, nil
local function clearTarget()
    if targetBlip and DoesBlipExist(targetBlip) then SetBlipRoute(targetBlip, false) RemoveBlip(targetBlip) end
    targetBlip, targetAt = nil, nil
end
local function updateTarget()
    if Cfg.Mode ~= 4 or not IsWaypointActive() then return clearTarget() end
    local wb = GetFirstBlipInfoId(8)
    if not DoesBlipExist(wb) then return clearTarget() end
    local c = GetBlipInfoIdCoord(wb)
    if targetBlip and DoesBlipExist(targetBlip) and targetAt and #(vector2(c.x, c.y) - vector2(targetAt.x, targetAt.y)) < 1.0 then return end
    clearTarget()
    local b = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(b, Cfg.TargetSprite)
    SetBlipColour(b, Cfg.TargetColour)
    SetBlipScale(b, 0.9)
    SetBlipAsShortRange(b, false)
    SetBlipRoute(b, true)
    SetBlipRouteColour(b, Cfg.TargetColour)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('목적지')
    EndTextCommandSetBlipName(b)
    targetBlip, targetAt = b, c
end

CreateThread(function()
    while true do
        updateTarget()
        local pts = (Cfg.Mode ~= 0 and Cfg.Mode ~= 4 and IsWaypointActive()) and samplePoints() or nil
        if pts and #pts > 1 then
            draw(pts)
        else
            hideDots(1)
            clearCustom()
        end
        Wait(Cfg.Refresh)
    end
end)

RegisterCommand('gpsmode', function(_, args)
    local m = tonumber(args[1])
    if not m or m < 0 or m > 4 then
        TriggerEvent('chat:addMessage', { args = { '선누도', '/gpsmode 4 = 목표 지점 (미션처럼), 1 = 점, 2 = 사용자 경로, 3 = 둘 다, 0 = 끄기 (지금: ' .. Cfg.Mode .. ')' } })
        return
    end
    Cfg.Mode = m
    if m ~= 4 then clearTarget() end
    TriggerEvent('chat:addMessage', { args = { '선누도', 'GPS 길 표시 방식: ' .. ({ [0] = '끄기', '점', '사용자 경로', '둘 다', '목표 지점 (미션처럼)' })[m] } })
end, false)

RegisterCommand('gpsdot', function(_, args)
    local s, g = tonumber(args[1]), tonumber(args[2])
    if s then
        Cfg.Scale = math.max(0.15, math.min(1.0, s))
        for _, b in ipairs(Dots) do if DoesBlipExist(b) then SetBlipScale(b, Cfg.Scale) end end
    end
    if g then Cfg.Step = math.max(2.0, math.min(30.0, g)) maxDots = math.floor(Cfg.Range / Cfg.Step) + 1 end
    TriggerEvent('chat:addMessage', { args = { '선누도', ('점 크기 %.2f · 간격 %.0fm  (/gpsdot 크기 간격)'):format(Cfg.Scale, Cfg.Step) } })
end, false)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, b in ipairs(Dots) do if DoesBlipExist(b) then RemoveBlip(b) end end
    clearCustom()
    clearTarget()
end)


--------------------------------------------------------------------------------
-- 미니맵에 웨이포인트까지 남은 거리 표시 (예: ↑ 1.48km)
--------------------------------------------------------------------------------
local Dist = {
    Enabled = true,
    X = 0.022, Y = 0.905,   -- 화면 위치 (0~1). 미니맵 왼쪽 아래 안쪽. 미니맵 위치가 다르면 바꾸세요
    Scale = 0.42,
}

local function fmtDist(m)
    if m >= 1000 then return ('%.2fkm'):format(m / 1000.0) end
    return ('%dm'):format(math.floor(m / 10 + 0.5) * 10)
end

-- 길 안내 중인 목적지 찾기: 웨이포인트가 있으면 그것, 없으면 일(트럭 운송 등)이 켜 둔 길 안내 표시
local routeBlip, nextScan = nil, 0
local function routeTarget()
    if IsWaypointActive() then
        local b = GetFirstBlipInfoId(8)
        if DoesBlipExist(b) then return GetBlipInfoIdCoord(b) end
    end
    if GetGameTimer() > nextScan or (routeBlip and not DoesBlipExist(routeBlip)) then
        nextScan = GetGameTimer() + 2000
        if not (routeBlip and DoesBlipExist(routeBlip) and DoesBlipHaveGpsRoute(routeBlip)) then
            routeBlip = nil
            for sprite = 1, 880 do
                local b = GetFirstBlipInfoId(sprite)
                while DoesBlipExist(b) do
                    if DoesBlipHaveGpsRoute(b) then routeBlip = b break end
                    b = GetNextBlipInfoId(sprite)
                end
                if routeBlip then break end
            end
        end
    end
    if routeBlip and DoesBlipExist(routeBlip) then return GetBlipInfoIdCoord(routeBlip) end
end

-- 실제 도로를 따라간 남은 거리 (GTA 가 그린 길의 길이 - 이미 지나온 만큼)
local function roadDistance(target)
    local slot = findSlot()
    if not slot then return nil end
    -- 길 끝까지의 길이를 반씩 나눠 찾아요
    -- (길 끝을 넘으면 GTA 는 끝 점을 계속 주거나, 아예 안 줘요. 둘 다 처리)
    local endP = posAlong(60000.0, slot)
    local lo, hi = 0.0, 60000.0
    for _ = 1, 18 do
        local mid = (lo + hi) / 2
        local p = posAlong(mid, slot)
        if p and (not endP or #(p - endP) > 2.0) then lo = mid else hi = mid end
    end
    local total = endP and hi or lo
    endP = endP or posAlong(total, slot)
    if not endP or total < 1.0 then return nil end
    -- 내 위치가 길의 어디쯤인지 (가까운 점)
    local me = GetEntityCoords(PlayerPedId())
    local bestD, bestDist = 0.0, math.huge
    local step = 20.0
    local d = 0.0
    while d <= math.min(total, 6000.0) do
        local p = posAlong(d, slot)
        if p then
            local dd = #(p - me)
            if dd < bestDist then bestD, bestDist = d, dd end
        end
        d = d + step
    end
    local left = total - bestD + #(vector2(endP.x, endP.y) - vector2(target.x, target.y))
    if left < 0 then left = 0 end
    return left
end

CreateThread(function()
    local txt, nextCalc = nil, 0
    while true do
        local target = (Dist.Enabled and not IsPauseMenuActive() and not IsRadarHidden()) and routeTarget() or nil
        if target then
            if GetGameTimer() > nextCalc then
                nextCalc = GetGameTimer() + 700
                local m = roadDistance(target)
                if not m then
                    local c = GetEntityCoords(PlayerPedId())
                    m = #(vector2(target.x, target.y) - vector2(c.x, c.y))
                end
                txt = fmtDist(m)
            end
            -- 위쪽 화살표 (게임 글꼴에 ↑ 가 없을 수 있어서 그림으로)
            if not HasStreamedTextureDictLoaded('commonmenu') then RequestStreamedTextureDict('commonmenu', true) end
            DrawSprite('commonmenu', 'arrowright', Dist.X + 0.006, Dist.Y + 0.017, 0.012, 0.021, -90.0, 255, 255, 255, 235)
            SetTextFont(4)
            SetTextScale(Dist.Scale, Dist.Scale)
            SetTextColour(255, 255, 255, 235)
            SetTextOutline()
            SetTextDropShadow()
            BeginTextCommandDisplayText('STRING')
            AddTextComponentSubstringPlayerName(txt or '')
            EndTextCommandDisplayText(Dist.X + 0.014, Dist.Y)
            Wait(0)
        else
            txt = nil
            Wait(300)
        end
    end
end)

RegisterCommand('gpsdist', function(_, args)
    local x, y = tonumber(args[1]), tonumber(args[2])
    if x and y then Dist.X, Dist.Y = x, y else Dist.Enabled = not Dist.Enabled end
    TriggerEvent('chat:addMessage', { args = { '선누도', ('남은 거리 표시: %s (위치 %.3f, %.3f)  /gpsdist 0.022 0.905 처럼 위치를 바꿀 수 있어요'):format(Dist.Enabled and '켜짐' or '꺼짐', Dist.X, Dist.Y) } })
end, false)
