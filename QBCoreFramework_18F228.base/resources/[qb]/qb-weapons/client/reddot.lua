-- 선누도: 레드도트 조준경을 단 총으로 조준하면 화면 가운데에 조준점이 떠요 (Config.RedDot)
--   이 서버는 GTA 기본 조준점을 꺼 뒀어요 (qb-smallresources Disable.hudComponents 14) → 레드도트를 단 총만 점이 보여요
local RD = Config.RedDot or {}
if RD.Enabled == false then return end

-- 해시는 부호가 다르게 올 수 있어서 같은 꼴로 맞춰 비교해요
local function key(h) return type(h) == 'number' and (h & 0xFFFFFFFF) or h end

-- 총 해시 → 레드도트로 치는 부품들
local sights = {}
for _, item in ipairs(RD.Items or { 'smallscope_attachment' }) do
    for weapon, comp in pairs(WeaponAttachments[item] or {}) do
        local hash = key(joaat(weapon))
        sights[hash] = sights[hash] or {}
        table.insert(sights[hash], type(comp) == 'number' and comp or joaat(comp))
    end
end

local function hasRedDot(ped, weapon)
    for _, comp in ipairs(sights[key(weapon)] or {}) do
        if HasPedGotWeaponComponent(ped, weapon, comp) then return true end
    end
    return false
end

local function isAiming(ped)
    if IsPauseMenuActive() or IsEntityDead(ped) then return false end
    return IsPlayerFreeAiming(PlayerId()) or IsPedDoingDriveby(ped)   -- 차 안에서 쏠 때도
end

-- 동그라미: 가로줄을 한 픽셀씩 쌓아서 그려요 (그림 파일 없이)
local function disc(radius, w, h, r, g, b, a)
    for y = -radius, radius do
        local half = math.sqrt((radius + 0.5) ^ 2 - y * y)
        DrawRect(0.5, 0.5 + y / h, 2 * half / w, 1.0 / h, r, g, b, a)
    end
end

CreateThread(function()
    local c = RD.Color or { 255, 30, 30 }
    local nextCheck, active = 0, false
    while true do
        local ped = PlayerPedId()
        local now = GetGameTimer()
        if now >= nextCheck then   -- 부품은 0.2초마다만 확인해요
            nextCheck = now + 200
            active = hasRedDot(ped, GetSelectedPedWeapon(ped))
        end
        if active and isAiming(ped) then
            local w, h = GetActiveScreenResolution()
            local size = math.max(1, math.floor((RD.Size or 3) * h / 1080 + 0.5))
            if RD.Glow ~= false then disc(size * 2, w, h, c[1], c[2], c[3], 60) end
            disc(size, w, h, c[1], c[2], c[3], RD.Alpha or 240)
        end
        Wait(active and 0 or 200)
    end
end)
