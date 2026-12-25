-- 선누도 튜닝샵 (게임 쪽): 고르면 차에 바로 보이고, 결제하면 남고, 닫으면 원래대로
local QBCore = exports['qb-core']:GetCoreObject()

local Blips, shown = {}, false
local S = nil   -- 지금 튜닝 중 { veh, net, plate, price, orig(옷처럼 원래 상태), cart }

local function prompt(on) if on and not shown then exports['qb-core']:DrawText('[E] 튜닝하기', 'left') shown = true elseif not on and shown then exports['qb-core']:HideText() shown = false end end

local function makeBlips()
    for _, b in pairs(Blips) do RemoveBlip(b) end
    Blips = {}
    for i, s in ipairs(Config.Shops) do
        local b = AddBlipForCoord(s.pos.x, s.pos.y, s.pos.z)
        SetBlipSprite(b, Config.Blip.sprite) SetBlipColour(b, Config.Blip.color) SetBlipScale(b, Config.Blip.scale) SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(s.name) EndTextCommandSetBlipName(b)
        Blips[i] = b
    end
end
CreateThread(makeBlips)
RegisterNetEvent('bnd_tuning:client:moved', function(n, pos) if Config.Shops[n] then Config.Shops[n].pos = pos makeBlips() end end)
local function resync(res) if res == GetCurrentResourceName() then SetTimeout(200, makeBlips) end end
AddEventHandler('bnd_cfg:set', resync)
AddEventHandler('bnd_cfg:all', resync)

--------------------------------------------------------------------------------
-- 차에 입히기 (한 가지)
--------------------------------------------------------------------------------
local function apply(veh, key, v)
    local p = BndTuningPart(key)
    if not p then return end
    SetVehicleModKit(veh, 0)
    if p.kind == 'level' then SetVehicleMod(veh, p.mod, v, false)
    elseif p.kind == 'toggle' then ToggleVehicleMod(veh, p.mod, v)
    elseif p.kind == 'tint' then SetVehicleWindowTint(veh, v)
    elseif p.kind == 'color' then
        local c1, c2 = GetVehicleColours(veh)
        if key == 'color1' then ClearVehicleCustomPrimaryColour(veh) SetVehicleColours(veh, v, c2)
        else ClearVehicleCustomSecondaryColour(veh) SetVehicleColours(veh, c1, v) end
    end
end

-- 켜기 부품(터보 · 제논)이 켜져 있는지: 게임이 1 을 줄 때도 있어서 true/false 로 맞춰요 (화면은 true/false 로 비교해요)
local function toggled(veh, mod)
    local on = IsToggleModOn(veh, mod)
    return on == true or on == 1
end

-- 지금 차의 값
local function current(veh, p)
    if p.kind == 'level' then return GetVehicleMod(veh, p.mod)
    elseif p.kind == 'toggle' then return toggled(veh, p.mod)
    elseif p.kind == 'tint' then return GetVehicleWindowTint(veh)
    elseif p.kind == 'color' then local c1, c2 = GetVehicleColours(veh) return p.key == 'color1' and c1 or c2 end
end

-- 화면에 보낼 목록 (이 차에 있는 단계만 · 고를 것마다 값)
local function menuOf(veh, price)
    local out = {}
    for _, p in ipairs(Config.Parts) do
        local opts = {}
        if p.kind == 'level' then
            local n = math.min(GetNumVehicleMods(veh, p.mod), #p.rate)
            if n > 0 then
                opts[#opts + 1] = { v = -1, label = '순정', cost = 0 }
                for i = 0, n - 1 do opts[#opts + 1] = { v = i, label = ('%d단계'):format(i + 1), cost = BndTuningPartCost(price, p.key, i) } end
            end
        elseif p.kind == 'toggle' then
            opts = { { v = false, label = '없음', cost = 0 }, { v = true, label = '달기', cost = BndTuningPartCost(price, p.key, true) } }
        elseif p.kind == 'tint' then
            for _, t in ipairs(Config.Tints) do opts[#opts + 1] = { v = t.id, label = t.name, cost = p.price } end
        elseif p.kind == 'color' then
            for _, c in ipairs(Config.Colors) do opts[#opts + 1] = { v = c.id, label = c.name, hex = c.hex, cost = p.price } end
        end
        if #opts > 0 then out[#out + 1] = { key = p.key, label = p.label, kind = p.kind, now = current(veh, p), opts = opts } end
    end
    return out
end

-- 꾸미는 동안 다른 사람(과 그 사람이 탄 차)을 내 화면에서만 숨겨요 (매 프레임 불러야 해요)
local function hideOthers(isOn)
    CreateThread(function()
        local me = PlayerId()
        while isOn() do
            for _, pl in ipairs(GetActivePlayers()) do
                if pl ~= me then
                    local ped = GetPlayerPed(pl)
                    SetEntityLocallyInvisible(ped)
                    local v = GetVehiclePedIsIn(ped, false)
                    if v ~= 0 and v ~= GetVehiclePedIsIn(PlayerPedId(), false) then SetEntityLocallyInvisible(v) end
                end
            end
            Wait(0)
        end
    end)
end

local function close(keep)
    if not S then return end
    local s = S
    S = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    if DoesEntityExist(s.veh) then
        if not keep then
            QBCore.Functions.SetVehicleProperties(s.veh, s.orig)
            -- QBCore 는 켜기 부품을 켜기만 하고 끄지는 않아서, 미리 본 터보 · 제논을 직접 원래대로 돌려요
            SetVehicleModKit(s.veh, 0)
            for _, p in ipairs(Config.Parts) do
                if p.kind == 'toggle' then ToggleVehicleMod(s.veh, p.mod, s.toggles[p.key] == true) end
            end
        end
        FreezeEntityPosition(s.veh, false)
    end
end

local function open(veh)
    local net = VehToNet(veh)
    QBCore.Functions.TriggerCallback('bnd_tuning:server:open', function(r)
        if not r or not r.ok then return QBCore.Functions.Notify((r and r.error) or '지금은 할 수 없어요.', 'error') end
        SetVehicleModKit(veh, 0)
        S = { veh = veh, net = net, plate = r.plate, price = r.price, orig = QBCore.Functions.GetVehicleProperties(veh), toggles = {} }
        for _, p in ipairs(Config.Parts) do if p.kind == 'toggle' then S.toggles[p.key] = toggled(veh, p.mod) end end
        FreezeEntityPosition(veh, true)
        SetNuiFocus(true, true)
        hideOthers(function() return S ~= nil end)
        local m = (QBCore.Functions.GetPlayerData() or {}).money or {}
        SendNUIMessage({ action = 'open', parts = menuOf(veh, r.price), bank = m.bank or 0, cash = m.cash or 0 })
    end, net)
end

RegisterNUICallback('preview', function(d, cb)
    cb('ok')
    if S and d and d.key then apply(S.veh, d.key, d.v) end
end)

RegisterNUICallback('pay', function(d, cb)
    if not S then return cb({ ok = false }) end
    local s = S
    QBCore.Functions.TriggerCallback('bnd_tuning:server:pay', function(r)
        cb(r or { ok = false })
        if not r or not r.ok or S ~= s then return end
        for key, v in pairs(d.cart or {}) do apply(s.veh, key, v) end
        -- 차고 저장과 같은 길로 겉모습 저장 (내 차만 · qb-garages)
        local props = QBCore.Functions.GetVehicleProperties(s.veh)
        if props and props.plate == r.plate then TriggerServerEvent('qb-garages:server:saveLook', r.plate, props) end
        close(true)
    end, s.net, d.cart or {})
end)

RegisterNUICallback('close', function(_, cb) cb('ok') close(false) end)

--------------------------------------------------------------------------------
-- 자리에 들어가면 [E]
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local sleep = 800
        local ped = PlayerPedId()
        local veh = GetVehiclePedIsIn(ped, false)
        local near = false
        if S then
            if not DoesEntityExist(S.veh) or GetVehiclePedIsIn(ped, false) ~= S.veh then close(false) end
        elseif veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped and not Entity(veh).state.salvageOwner then   -- 폐차 수리 차는 튜닝 안내를 안 띄워요
            local pos = GetEntityCoords(veh)
            for _, s in ipairs(Config.Shops) do
                local d = #(pos - vector3(s.pos.x, s.pos.y, s.pos.z))
                if d < 25.0 then
                    sleep = 0
                    DrawMarker(36, s.pos.x, s.pos.y, s.pos.z + 0.4, 0, 0, 0, 0, 0, 0, 1.2, 1.2, 1.2, 61, 220, 132, 170, true, true, 2, false, nil, nil, false)
                    if d < Config.Range then near = true end
                end
            end
        end
        prompt(near and not S)
        if near and not S and IsControlJustReleased(0, 38) then prompt(false) open(veh) end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    close(false)
    prompt(false)
end)
