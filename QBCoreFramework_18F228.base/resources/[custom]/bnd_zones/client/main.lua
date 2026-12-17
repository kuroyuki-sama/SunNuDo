local hudOn = Config.ShowHud
local overlayOn = Config.MapOverlay
local blips = {}

--------------------------------------------------------------------------------
-- 지도 색칠
--------------------------------------------------------------------------------
local function clearOverlay()
    for _, b in ipairs(blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    blips = {}
end

local function centroid(poly)
    local x, y = 0, 0
    for _, p in ipairs(poly) do x, y = x + p[1], y + p[2] end
    return x / #poly, y / #poly
end

local function buildOverlay()
    clearOverlay()
    if not overlayOn then return end
    local cell = Config.OverlayCell
    local display = Config.OverlayOnMinimap and 6 or 3
    for _, z in ipairs(Config.Zones) do
        local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
        for _, p in ipairs(z.points) do
            minX, maxX = math.min(minX, p[1]), math.max(maxX, p[1])
            minY, maxY = math.min(minY, p[2]), math.max(maxY, p[2])
        end
        local y = minY + cell / 2
        while y < maxY do
            -- 한 줄에서 구역 안에 들어가는 칸들을 이어서 긴 네모 하나로 (표시 개수 줄이기)
            local runStart = nil
            local x = minX + cell / 2
            while x < maxX + cell do
                local inZone = x < maxX and Config.Inside(z.points, x, y) and Config.ZoneAt(x, y).id == z.id
                if inZone and not runStart then runStart = x end
                if not inZone and runStart then
                    local w = x - runStart
                    local b = AddBlipForArea(runStart - cell / 2 + w / 2, y, 0.0, w, cell)
                    SetBlipColour(b, z.color)
                    SetBlipAlpha(b, Config.OverlayAlpha)
                    SetBlipDisplay(b, display)
                    SetBlipAsShortRange(b, false)
                    blips[#blips + 1] = b
                    runStart = nil
                end
                x = x + cell
            end
            y = y + cell
        end
        if Config.Labels then
            local cx, cy = centroid(z.points)
            local b = AddBlipForCoord(cx, cy, 0.0)
            SetBlipSprite(b, 1)
            SetBlipScale(b, 0.55)
            SetBlipColour(b, z.color)
            SetBlipDisplay(b, 3)
            SetBlipAsShortRange(b, false)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(z.name)
            EndTextCommandSetBlipName(b)
            blips[#blips + 1] = b
        end
    end
end

CreateThread(function()
    Wait(1500)
    buildOverlay()
end)

RegisterCommand('zonemap', function()
    overlayOn = not overlayOn
    buildOverlay()
end, false)

--------------------------------------------------------------------------------
-- 화면 위쪽: 지금 있는 구역 · 도로 · 방위
--------------------------------------------------------------------------------
local DIRS = { 'N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW' }

local function compass(h)
    -- GTA 헤딩은 반시계 방향이라 나침반 각도로 바꿔요
    local deg = (360 - h) % 360
    return DIRS[math.floor((deg + 22.5) / 45) % 8 + 1], math.floor(deg + 0.5) % 360
end

local current = nil
local lastSent = ''

CreateThread(function()
    while true do
        local loggedIn = LocalPlayer.state.isLoggedIn
        local show = hudOn and loggedIn and not IsPauseMenuActive() and not IsScreenFadedOut()
        if show then
            local ped = PlayerPedId()
            local c = GetEntityCoords(ped)
            local z = Config.ZoneAt(c.x, c.y)
            local street = ''
            if Config.ShowStreet then
                local s1 = GetStreetNameAtCoord(c.x, c.y, c.z)
                street = GetStreetNameFromHashKey(s1)
            end
            local msg = { action = 'hud', show = true, zone = z.name, en = z.en, color = z.hex, street = street,
                compass = Config.ShowCompass == true }
            if Config.EnterBanner and current and current ~= z.id then msg.enter = true end
            current = z.id
            local key = json.encode(msg)
            if key ~= lastSent then
                lastSent = key
                SendNUIMessage(msg)
            end
            Wait(250)
        else
            if lastSent ~= 'hidden' then
                lastSent = 'hidden'
                SendNUIMessage({ action = 'hud', show = false })
            end
            Wait(500)
        end
    end
end)

RegisterCommand('zonehud', function()
    hudOn = not hudOn
end, false)

-- 좌표 확인 (구역 테두리 맞출 때)
RegisterCommand('zonewhere', function()
    local c = GetEntityCoords(PlayerPedId())
    local z = Config.ZoneAt(c.x, c.y)
    local line = ('{ %d, %d },  -- 지금 구역: %s'):format(math.floor(c.x), math.floor(c.y), z.name)
    print(line)
    TriggerEvent('chat:addMessage', { args = { '구역', line } })
end, false)

exports('GetZone', function()
    local c = GetEntityCoords(PlayerPedId())
    local z = Config.ZoneAt(c.x, c.y)
    return { id = z.id, name = z.name, en = z.en }
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then clearOverlay() end
end)

-- 방위 띠: 고개(카메라)를 돌릴 때 부드럽게 움직이도록 자주 보내요 (바뀔 때만)
CreateThread(function()
    local last = -1
    while true do
        if Config.ShowCompass and hudOn and lastSent ~= 'hidden' then
            local deg = (360 - GetGameplayCamRot(2).z) % 360
            local d10 = math.floor(deg * 10 + 0.5)
            if d10 ~= last then
                last = d10
                SendNUIMessage({ action = 'heading', deg = deg })
            end
            Wait(33)
        else
            last = -1
            Wait(500)
        end
    end
end)

-- 서버 공지: 화면 위 가운데 + 알림음
RegisterNetEvent('bnd_zones:client:notice', function(text, sec)
    local s = Config.Notice and Config.Notice.Sound
    if s then PlaySoundFrontend(-1, s[1], s[2], true) end
    SendNUIMessage({ action = 'notice', text = tostring(text or ''), sec = tonumber(sec) or 10 })
end)
