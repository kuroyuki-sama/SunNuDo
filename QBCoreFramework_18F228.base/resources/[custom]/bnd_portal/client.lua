local QBCore = exports['qb-core']:GetCoreObject()

local PromptText = nil
local Busy = false
local ReadyAt = 0

RegisterNetEvent('QBCore:Client:UpdateObject', function()
    QBCore = exports['qb-core']:GetCoreObject()
end)

-- 다른 모드의 안내가 떠 있으면 양보해요
local function setPrompt(text)
    if PromptText == text then return end
    if text then
        local cur = exports['qb-core']:CurrentText()
        if cur ~= nil and cur ~= PromptText then return end
        exports['qb-core']:DrawText(text, 'left')
    else
        exports['qb-core']:HideText(PromptText)
    end
    PromptText = text
end

-- 받침에 맞춰 '로' / '으로' ('펜트하우스로', '카지노 앞으로', '2층 홀로')
local function ro(word)
    local last
    for _, c in utf8.codes(word) do last = c end
    if last and last >= 0xAC00 and last <= 0xD7A3 then
        local jong = (last - 0xAC00) % 28
        if jong ~= 0 and jong ~= 8 then return word .. '으로' end   -- 8 = ㄹ 받침
    end
    return word .. '로'
end

-- 안내를 숨길 때만 써요 (실제로 막는 건 서버)
local function blocked(ped)
    local md = (QBCore.Functions.GetPlayerData() or {}).metadata or {}
    return IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) or md.ishandcuffed or md.isdead or md.inlaststand
end

-- 화면을 어둡게 하고 옮긴 뒤, 바닥이 불러와지면 다시 밝게
local function teleport(dest)
    Busy = true
    local ped = PlayerPedId()
    DoScreenFadeOut(400)
    while not IsScreenFadedOut() do Wait(10) end
    RequestCollisionAtCoord(dest.x, dest.y, dest.z)
    SetEntityCoords(ped, dest.x, dest.y, dest.z - 1.0, false, false, false, false)
    SetEntityHeading(ped, dest.w or 0.0)
    local t = GetGameTimer() + 3000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < t do
        RequestCollisionAtCoord(dest.x, dest.y, dest.z)
        Wait(50)
    end
    Wait(200)
    DoScreenFadeIn(500)
    ReadyAt = GetGameTimer() + Config.Cooldown * 1000
    Busy = false
end

CreateThread(function()
    while true do
        local sleep = 800
        local want = nil
        if not Busy and LocalPlayer.state.isLoggedIn then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)
            for pi, p in ipairs(Config.Portals) do
                for _, side in ipairs({ { p.a, p.b, 'a' }, { p.b, p.a, 'b' } }) do
                    local here, there = side[1], side[2]
                    local d = #(pos - here.at)
                    if d < 15.0 then
                        sleep = 0
                        if Config.Marker then
                            DrawMarker(25, here.at.x, here.at.y, here.at.z - 0.97, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 61, 220, 132, 110, false, false, 2, false, nil, nil, false)
                        end
                    end
                    if not want and d < Config.Radius and GetGameTimer() > ReadyAt and not blocked(ped) then
                        want = { text = '[E] ' .. ro(there.name), portal = pi, side = side[3] }
                    end
                end
            end
        end
        setPrompt(want and want.text or nil)
        if want and PromptText == want.text and IsControlJustReleased(0, 38) then
            setPrompt(nil)
            Busy = true   -- 서버 답을 기다리는 동안 두 번 못 누르게
            TriggerServerEvent('bnd_portal:server:use', want.portal, want.side)
            SetTimeout(3000, function() if Busy and IsScreenFadedIn() then Busy = false end end)
        end
        Wait(sleep)
    end
end)

-- 지도 표시 (blip 이 있는 포탈만)
local Blips = {}
local function makeBlips()
    for _, b in ipairs(Blips) do RemoveBlip(b) end
    Blips = {}
    for _, p in ipairs(Config.Portals) do
        local bl = p.blip
        local here = bl and p[bl.side or 'a']
        if here then
            local b = AddBlipForCoord(here.at.x, here.at.y, here.at.z)
            SetBlipSprite(b, bl.sprite or 1)
            SetBlipColour(b, bl.color or 0)
            SetBlipScale(b, 0.8)
            SetBlipAsShortRange(b, true)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(bl.name or p.label or '')
            EndTextCommandSetBlipName(b)
            Blips[#Blips + 1] = b
        end
    end
end
CreateThread(makeBlips)
RegisterNetEvent('bnd_cfg:set', function(res) if res == GetCurrentResourceName() then SetTimeout(100, makeBlips) end end)

-- 서버가 확인하고 보내 줘요
RegisterNetEvent('bnd_portal:client:go', function(dest)
    if type(dest) ~= 'table' then Busy = false return end
    teleport(vector4(dest.x + 0.0, dest.y + 0.0, dest.z + 0.0, (dest.w or 0) + 0.0))
end)

RegisterNetEvent('bnd_portal:client:denied', function()
    Busy = false
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    setPrompt(nil)
    for _, b in ipairs(Blips) do RemoveBlip(b) end
    if not IsScreenFadedIn() then DoScreenFadeIn(0) end
end)
