local QBCore = exports['qb-core']:GetCoreObject()

local Points = nil
local props = {}      -- { obj, seat, label, w }
local placed = false
local prompt = nil
local blip = nil
local sitting = nil

local function showPrompt(t) if prompt ~= t then prompt = t exports['qb-core']:DrawText(t, 'left') end end
local function hidePrompt() if prompt then prompt = nil exports['qb-core']:HideText() end end
local function v3(p) return vector3(p.x, p.y, p.z) end

local function loadModel(m)
    local h = GetHashKey(m)
    if not IsModelValid(h) then return nil end
    RequestModel(h)
    local t = GetGameTimer() + 4000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
    return HasModelLoaded(h) and h or nil
end

local function clearProps()
    for _, p in ipairs(props) do if DoesEntityExist(p.obj) then DeleteEntity(p.obj) end end
    props = {}
    placed = false
end

local function placeProps()
    clearProps()
    placed = true
    for _, f in ipairs(Config.Furniture) do
        local h = loadModel(f.m)
        if h then
            local w = Config.ToWorld(Points.anchor, f)
            local o = CreateObject(h, w.x, w.y, w.z, false, false, false)
            SetEntityHeading(o, w.w)
            PlaceObjectOnGroundProperly(o)
            FreezeEntityPosition(o, true)
            props[#props + 1] = { obj = o, seat = f.seat, label = f.label, w = w }
        end
    end
end

local function teleport(p)
    local ped = PlayerPedId()
    DoScreenFadeOut(400)
    while not IsScreenFadedOut() do Wait(10) end
    if Config.Ipl and not IsIplActive(Config.Ipl) then RequestIpl(Config.Ipl) end
    RequestCollisionAtCoord(p.x, p.y, p.z)
    local interior = GetInteriorAtCoords(p.x, p.y, p.z)
    if interior ~= 0 then PinInteriorInMemory(interior) end
    SetEntityCoords(ped, p.x, p.y, p.z, false, false, false, false)
    SetEntityHeading(ped, p.w or 0.0)
    local t = GetGameTimer() + 5000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < t do Wait(10) end
    Wait(300)
    DoScreenFadeIn(500)
end

RegisterNetEvent('bnd_ch:client:points', function(p)
    Points = p
    if blip then RemoveBlip(blip) end
    blip = AddBlipForCoord(p.entrance.x, p.entrance.y, p.entrance.z)
    SetBlipSprite(blip, Config.Blip.sprite) SetBlipColour(blip, Config.Blip.colour) SetBlipScale(blip, Config.Blip.scale) SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(Config.Blip.name) EndTextCommandSetBlipName(blip)
    clearProps()
end)

CreateThread(function()
    Wait(1500)
    if Config.Ipl then RequestIpl(Config.Ipl) end
    TriggerServerEvent('bnd_ch:server:points')
end)

local function sit(p)
    local ped = PlayerPedId()
    local w = p.w
    sitting = p
    TaskStartScenarioAtPosition(ped, 'PROP_HUMAN_SEAT_CHAIR_MP_PLAYER', w.x, w.y, w.z + Config.SeatZ, w.w + Config.SeatTurn, 0, true, true)
end

local function stand()
    ClearPedTasks(PlayerPedId())
    sitting = nil
end

CreateThread(function()
    while true do
        local sleep = 600
        local text = nil
        if Points and LocalPlayer.state.isLoggedIn then
            local ped = PlayerPedId()
            local pos = GetEntityCoords(ped)
            local onFoot = not IsPedInAnyVehicle(ped, false)
            local ent = v3(Points.entrance)
            if #(pos - ent) < 20.0 then
                sleep = 0
                DrawMarker(21, ent.x, ent.y, ent.z, 0, 0, 0, 0, 0, 0, 0.6, 0.6, 0.6, 120, 200, 255, 170, true, true, 2, false, nil, nil, false)
                if #(pos - ent) < 1.6 and onFoot then
                    text = '[E] 선누도 시청 들어가기'
                    if IsControlJustReleased(0, 38) then hidePrompt() teleport(Points.inside) end
                end
            end
            local ins = v3(Points.inside)
            local anc = v3(Points.anchor)
            if #(pos - ins) < 40.0 or #(pos - anc) < 40.0 then
                sleep = 0
                if not placed then placeProps() end
                DrawMarker(21, ins.x, ins.y, ins.z, 0, 0, 0, 0, 0, 0, 0.6, 0.6, 0.6, 120, 200, 255, 170, true, true, 2, false, nil, nil, false)
                if sitting then
                    text = '[E] 일어나기 (' .. (sitting.label or '의자') .. ')'
                    if IsControlJustReleased(0, 38) then stand() end
                elseif #(pos - ins) < 1.6 and onFoot then
                    text = '[E] 밖으로 나가기'
                    if IsControlJustReleased(0, 38) then hidePrompt() teleport(Points.entrance) end
                else
                    local best, bd = nil, 1.3
                    for _, p in ipairs(props) do
                        if p.seat then
                            local d = #(pos - vector3(p.w.x, p.w.y, p.w.z))
                            if d < bd then best, bd = p, d end
                        end
                    end
                    if best and onFoot and GetResourceState('bnd_sit') ~= 'started' then
                        text = '[E] 앉기 (' .. (best.label or '의자') .. ')'
                        if IsControlJustReleased(0, 38) then sit(best) end
                    end
                end
            elseif placed then
                clearProps()
            end
        end
        if text then showPrompt(text) else hidePrompt() end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    hidePrompt() clearProps()
    if sitting then stand() end
end)
