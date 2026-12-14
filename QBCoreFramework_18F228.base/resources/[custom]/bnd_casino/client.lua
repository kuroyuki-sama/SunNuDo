local QBCore = exports['qb-core']:GetCoreObject()
local Defs = {}
local Spawned = {}       -- [id] = { obj = , ped = }
local CashierPed = nil
local Open = nil         -- { kind = 'table', id = n } | { kind = 'cashier' }
local prompt = nil
local blip = nil

local function showPrompt(t) if prompt ~= t then prompt = t exports['qb-core']:DrawText(t, 'left') end end
local function hidePrompt() if prompt then prompt = nil exports['qb-core']:HideText() end end

local function loadModel(m)
    local h = type(m) == 'number' and m or joaat(m)
    if not IsModelInCdimage(h) then return nil end
    RequestModel(h)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
    return HasModelLoaded(h) and h or nil
end

local function makePed(model, x, y, z, h)
    local m = model and loadModel(model)
    if not m then return nil end
    local ped = CreatePed(4, m, x, y, z, h, false, false)
    SetEntityHeading(ped, h)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetModelAsNoLongerNeeded(m)
    return ped
end

local function despawn(id)
    local s = Spawned[id]
    if not s then return end
    if s.obj and DoesEntityExist(s.obj) then DeleteObject(s.obj) end
    if s.stool and DoesEntityExist(s.stool) then DeleteObject(s.stool) end
    if s.ped and DoesEntityExist(s.ped) then DeletePed(s.ped) end
    Spawned[id] = nil
end

local function makeObj(model, x, y, z, h)
    local m = model and loadModel(model)
    if not m then return nil end
    local o = CreateObject(m, x, y, z, false, false, false)
    SetEntityHeading(o, h)
    FreezeEntityPosition(o, true)
    SetModelAsNoLongerNeeded(m)
    return o
end

local function spawn(id, d)
    local s = {}
    local r = math.rad(d.h)
    if d.prop and Config.TableProps[d.game] then
        local model = Config.TableProps[d.game]
        if type(model) == 'table' then model = model[((id - 1) % #model) + 1] end   -- 슬롯머신은 번호마다 다른 모양
        -- 슬롯머신은 화면이 모델 -Y 쪽이라 반대로 돌려서, 놓은 사람이 서 있던 쪽을 보게
        s.obj = makeObj(model, d.x, d.y, d.z, d.game == 'slots' and (d.h + 180.0) % 360.0 or d.h)
    end
    -- 딜러: 블랙잭 · 홀덤 테이블 건너편 (슬롯은 없어요)
    if Config.DealerPed and d.game ~= 'slots' then
        s.ped = makePed(Config.DealerPed, d.x + math.sin(r) * 0.9, d.y - math.cos(r) * 0.9, d.z, d.h)
    end
    Spawned[id] = s
end

RegisterNetEvent('bnd_casino:client:tables', function(list)
    for id in pairs(Spawned) do despawn(id) end
    Defs = list or {}
end)
RegisterNetEvent('bnd_casino:client:cashierPos', function(v) Config.Cashier = vector4(v.x, v.y, v.z, v.w) end)
RegisterNetEvent('bnd_casino:client:barPos', function(v) Config.Bar.Stand = vector4(v.x, v.y, v.z, v.w) end)

CreateThread(function()
    Wait(1000)
    TriggerServerEvent('bnd_casino:server:sync')
    local b = Config.Blip
    if b and b.pos then
        blip = AddBlipForCoord(b.pos.x, b.pos.y, b.pos.z)
        SetBlipSprite(blip, b.sprite or 679)
        SetBlipColour(blip, b.colour or 4)
        SetBlipScale(blip, 0.85)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(b.name or '카지노')
        EndTextCommandSetBlipName(blip)
    end
end)

-- 가까우면 테이블 · 직원 깔기, 멀면 치우기
local cashierAt = nil
BarPed, barAt = nil, nil
CreateThread(function()
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        for id, d in ipairs(Defs) do
            local dist = #(pos - vector3(d.x, d.y, d.z))
            if dist < 120.0 and not Spawned[id] then spawn(id, d)
            elseif dist > 150.0 and Spawned[id] then despawn(id) end
        end
        for id in pairs(Spawned) do if not Defs[id] then despawn(id) end end
        local c = Config.Cashier
        local cd = #(pos - vector3(c.x, c.y, c.z))
        if Config.CashierPed and cd < 120.0 and (not CashierPed or cashierAt ~= c) then
            if CashierPed and DoesEntityExist(CashierPed) then DeletePed(CashierPed) end
    if BarPed and DoesEntityExist(BarPed) then DeletePed(BarPed) end
    if barTalking then pcall(function() exports.bnd_npc:Close() end) end
            -- 직원은 창구 너머 (바라보는 방향으로 1.2m) 에서 손님을 봐요
            local r = math.rad(c.w)
            CashierPed = makePed(Config.CashierPed, c.x - math.sin(r) * 1.2, c.y + math.cos(r) * 1.2, c.z - 1.0, (c.w + 180.0) % 360.0)
            cashierAt = c
        elseif CashierPed and cd > 150.0 then
            DeletePed(CashierPed) CashierPed, cashierAt = nil, nil
        end
        local b = Config.Bar.Stand
        local bd = #(pos - vector3(b.x, b.y, b.z))
        if Config.Bar.Ped and bd < 120.0 and (not BarPed or barAt ~= b) then
            if BarPed and DoesEntityExist(BarPed) then DeletePed(BarPed) end
            local r = math.rad(b.w)
            local dist = Config.Bar.PedDistance or 1.3
            BarPed = makePed(Config.Bar.Ped, b.x - math.sin(r) * dist, b.y + math.cos(r) * dist, b.z - 1.0, (b.w + 180.0) % 360.0)
            barAt = b
        elseif BarPed and bd > 150.0 then
            DeletePed(BarPed) BarPed, barAt = nil, nil
        end
        Wait(1500)
    end
end)

--------------------------------------------------------------------------------
-- 의자에 앉기 (서버가 정해 준 내 자리 번호의 의자)
--------------------------------------------------------------------------------
local Seated = nil   -- { id, seat, back }

-- noprop: 근처에 원래 있는 테이블 찾기
local function tableEntity(id, d)
    local s = Spawned[id]
    if s and s.obj and DoesEntityExist(s.obj) then return s.obj end
    for _, m in ipairs(Config.ExistingTables or {}) do
        local o = GetClosestObjectOfType(d.x, d.y, d.z, 3.0, joaat(m), false, false, false)
        if o and o ~= 0 then return o end
    end
end

-- 근처에서 의자처럼 생긴 물건 찾기 (모델 이름 대신 크기로: 높이 0.6~1.6m, 가로 · 세로 1.1m 이하)
--   at 에서 radius 안, 테이블 · 슬롯머신 · 우리 딜러 자리 같은 건 빼고 가장 가까운 것
local SkipModels = {}
CreateThread(function()
    for _, m in pairs(Config.TableProps) do
        if type(m) == 'table' then for _, x in ipairs(m) do SkipModels[joaat(x)] = true end else SkipModels[joaat(m)] = true end
    end
    for _, m in ipairs(Config.ExistingTables or {}) do SkipModels[joaat(m)] = true end
end)
local function chairLike(model)
    if SkipModels[model] then return false end
    local mn, mx = GetModelDimensions(model)
    local w, l, h = mx.x - mn.x, mx.y - mn.y, mx.z - mn.z
    return h >= 0.6 and h <= 1.6 and w <= 1.1 and l <= 1.1 and w >= 0.3 and l >= 0.3
end
local function nearestChair(at, radius, taken)
    local best, bd = nil, radius
    for _, o in ipairs(GetGamePool('CObject')) do
        if not taken[o] then
            local c = GetEntityCoords(o)
            local dist = #(vector2(c.x, c.y) - vector2(at.x, at.y))
            if dist < bd and math.abs(c.z - at.z) < 1.5 and chairLike(GetEntityModel(o)) then best, bd = o, dist end
        end
    end
    return best
end

-- 이 자리의 슬롯머신: 우리가 깐 기계, 없으면 2m 안의 원래 카지노 슬롯머신
local function slotMachine(id, d)
    local s = Spawned[id]
    if s and s.obj and DoesEntityExist(s.obj) then return s.obj end
    local at = vector3(d.x, d.y, d.z)
    local best, bd = nil, 2.0
    for _, m in ipairs(Config.TableProps.slots or {}) do
        local o = GetClosestObjectOfType(d.x, d.y, d.z, 2.0, joaat(m), false, false, false)
        if o and o ~= 0 then
            local dist = #(GetEntityCoords(o) - at)
            if dist < bd then best, bd = o, dist end
        end
    end
    return best
end

local function seatPoint(id, d, i)
    local S = Config.Sit
    if d.game == 'slots' then
        -- 의자는 슬롯머신 모델의 일부예요 → 기계에서 잰 자리 (기계 앞쪽 Forward, 옆 Side, 높이 Height)
        local seat = S.SlotSeat or { Forward = -0.85, Side = 0.0, Height = 0.75, Turn = 0.0 }
        local turn = seat.Turn or 0.0
        local m = slotMachine(id, d)
        if m then
            local p = GetOffsetFromEntityInWorldCoords(m, seat.Side or 0.0, seat.Forward or -0.85, 0.0)
            local mc = GetEntityCoords(m)
            return vector3(p.x, p.y, mc.z + (seat.Height or 0.75)), (GetHeadingFromVector_2d(mc.x - p.x, mc.y - p.y) + turn) % 360.0
        end
        -- 기계를 못 찾으면 놓은 자리 기준 (놓은 사람이 서 있던 쪽)
        local r = math.rad(d.h)
        local f = math.abs(seat.Forward or 0.85)
        local x, y = d.x - math.sin(r) * f, d.y + math.cos(r) * f
        return vector3(x, y, d.z + (seat.Height or 0.75)), (GetHeadingFromVector_2d(d.x - x, d.y - y) + turn) % 360.0
    end
    local obj = tableEntity(id, d)
    local c = obj and GetEntityCoords(obj) or vector3(d.x, d.y, d.z)
    if obj then
        local b = GetEntityBoneIndexByName(obj, ('Chair_Base_%02d'):format(i))
        if b and b ~= -1 then
            local p = GetWorldPositionOfEntityBone(obj, b)
            local dx, dy = p.x - c.x, p.y - c.y
            local len = math.max(0.01, math.sqrt(dx * dx + dy * dy))
            local x, y = p.x + dx / len * S.ChairBack, p.y + dy / len * S.ChairBack
            return vector3(x, y, p.z + S.ChairHeight), GetHeadingFromVector_2d(c.x - x, c.y - y)
        end
    end
    -- 의자 위치를 못 찾으면: 테이블 앞쪽 반원
    local n = (Config.Games[d.game] or {}).Seats or 4
    local a = math.rad(d.h - 60.0 + 120.0 * (i - 1) / math.max(n - 1, 1))
    local R = 1.15 + S.ChairBack
    local x, y = c.x - math.sin(a) * R, c.y + math.cos(a) * R
    local chair = nearestChair(vector3(x, y, d.z), 0.8, obj and { [obj] = true } or {})
    if chair then
        local cc = GetEntityCoords(chair)
        return vector3(cc.x, cc.y, cc.z + S.ChairHeight), GetHeadingFromVector_2d(c.x - cc.x, c.y - cc.y)
    end
    return vector3(x, y, d.z + S.ChairHeight), GetHeadingFromVector_2d(c.x - x, c.y - y)
end

local function sitDown(id, seat)
    local d = Defs[id]
    if not d then return end
    local pos, h = seatPoint(id, d, seat)
    local ped = PlayerPedId()
    local back = Seated and Seated.back or GetEntityCoords(ped)
    ClearPedTasksImmediately(ped)
    TaskStartScenarioAtPosition(ped, Config.Sit.Scenario, pos.x, pos.y, pos.z, h, 0, true, true)
    Seated = { id = id, seat = seat, back = back }
end

local function standUp()
    if not Seated then return end
    local b = Seated.back
    Seated = nil
    local ped = PlayerPedId()
    ClearPedTasksImmediately(ped)
    SetEntityCoords(ped, b.x, b.y, b.z - 1.0, false, false, false, false)
end

--------------------------------------------------------------------------------
-- 창 열기 / 닫기
--------------------------------------------------------------------------------
local function closeUI(tellServer)
    standUp()
    if not Open then return end
    local was = Open
    Open = nil
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
    if tellServer ~= false and was.kind == 'table' then TriggerServerEvent('bnd_casino:server:close') end
end

local function openTable(id)
    Open = { kind = 'table', id = id }
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', mode = 'table', quick = Config.QuickBets, games = Config.Games, sound = { slot = Config.Sound.Slot or 0, card = Config.Sound.Card or 0, table = Config.Sound.Table or 0 } })
    TriggerServerEvent('bnd_casino:server:open', id)
end

local function openCashier()
    Open = { kind = 'cashier' }
    SetNuiFocus(true, true)
    SendNUIMessage({ action = 'open', mode = 'cashier', quick = Config.QuickChips })
    TriggerServerEvent('bnd_casino:server:cashier')
end

RegisterNetEvent('bnd_casino:client:view', function(v)
    if not (Open and Open.kind == 'table' and Open.id == v.id) then return end
    SendNUIMessage({ action = 'view', view = v })
    if v.mine then
        if not Seated or Seated.id ~= v.id or Seated.seat ~= v.mine then sitDown(v.id, v.mine) end
    elseif Seated and Seated.id == v.id then
        standUp()
    end
end)
RegisterNetEvent('bnd_casino:client:cashier', function(s)
    if Open and Open.kind == 'cashier' then SendNUIMessage({ action = 'cashier', state = s }) end
end)
RegisterNetEvent('bnd_casino:client:msg', function(text)
    if Open then SendNUIMessage({ action = 'msg', text = text }) else exports['qb-core']:Notify(text, 'error') end
end)
RegisterNetEvent('bnd_casino:client:forceClose', function() closeUI(false) end)

RegisterNUICallback('close', function(_, cb) closeUI() cb({}) end)
RegisterNUICallback('sit', function(d, cb) if Open and Open.id then TriggerServerEvent('bnd_casino:server:sit', Open.id, d.buyin) end cb({}) end)
RegisterNUICallback('leave', function(_, cb) if Open and Open.id then TriggerServerEvent('bnd_casino:server:leave', Open.id) end cb({}) end)
RegisterNUICallback('bet', function(d, cb) if Open and Open.id then TriggerServerEvent('bnd_casino:server:bet', Open.id, d.side, d.amount) end cb({}) end)
RegisterNUICallback('act', function(d, cb) if Open and Open.id then TriggerServerEvent('bnd_casino:server:act', Open.id, d.action, d.amount) end cb({}) end)
RegisterNUICallback('exchange', function(d, cb) if Open and Open.kind == 'cashier' then TriggerServerEvent('bnd_casino:server:exchange', d.kind, d.amount) end cb({}) end)
RegisterNUICallback('collect', function(_, cb) if Open and Open.kind == 'cashier' then TriggerServerEvent('bnd_casino:server:collect') end cb({}) end)

--------------------------------------------------------------------------------
-- 카지노 바: 바텐더와 대화 → 메뉴 고르기 (대화창은 그대로 두고 계속 주문)
--------------------------------------------------------------------------------
local barTalking = false
local openBar
local function talkBar()
    barTalking = true
    exports.bnd_npc:Talk({ ped = BarPed, name = '바텐더', text = '어서 오세요. 뭐로 드릴까요?', options = {
        { id = 'order', label = '주문하기', icon = 'cart' },
        { id = 'exit', label = '괜찮아요', icon = 'exit' },
    } }, function(pick)
        barTalking = false
        if pick == 'order' then SetTimeout(350, openBar) end
    end)
end

-- 편의점과 같은 모양의 주문 화면
openBar = function()
    QBCore.Functions.TriggerCallback('bnd_casino:server:barWallet', function(w)
        Open = { kind = 'bar' }
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'bar', store = '다이아몬드 카지노 바', items = Config.Bar.Menu, max = Config.Bar.MaxEach, cash = w.cash, bank = w.bank })
        if BarPed then TaskLookAtEntity(BarPed, PlayerPedId(), 5000, 2048, 3) end
    end)
end

RegisterNUICallback('barBuy', function(d, cb)
    if not (Open and Open.kind == 'bar') then return cb({ ok = false }) end
    QBCore.Functions.TriggerCallback('bnd_casino:server:barBuy', function(r)
        cb(r or { ok = false, error = '잠시 뒤에 다시 해 주세요.' })
    end, d.cart or {}, d.method)
end)

--------------------------------------------------------------------------------
-- [E] 안내
--------------------------------------------------------------------------------
local nearKind, nearId = nil, nil
CreateThread(function()
    while true do
        nearKind, nearId = nil, nil
        local ped = PlayerPedId()
        if LocalPlayer.state.isLoggedIn and not IsPedInAnyVehicle(ped, false) then
            local pos = GetEntityCoords(ped)
            local c = Config.Cashier
            local b = Config.Bar.Stand
            if #(pos - vector3(c.x, c.y, c.z)) < Config.UseDistance then nearKind = 'cashier'
            elseif #(pos - vector3(b.x, b.y, b.z)) < Config.UseDistance then nearKind = 'bar'
            else
                local best = Config.UseDistance + 0.6
                for id, d in ipairs(Defs) do
                    local dist = #(pos - vector3(d.x, d.y, d.z + 1.0))
                    if dist < best then best, nearKind, nearId = dist, 'table', id end
                end
            end
        end
        -- 창을 연 채로 멀어지면 닫아요
        if Open then
            local pos = GetEntityCoords(ped)
            local far
            if Open.kind == 'table' then local d = Defs[Open.id] far = not d or #(pos - vector3(d.x, d.y, d.z + 1.0)) > 4.0
            elseif Open.kind == 'bar' then local b = Config.Bar.Stand far = #(pos - vector3(b.x, b.y, b.z)) > 4.0
            else local c = Config.Cashier far = #(pos - vector3(c.x, c.y, c.z)) > 4.0 end
            if far or IsPedDeadOrDying(ped, true) then closeUI() end
        end
        Wait(300)
    end
end)

CreateThread(function()
    while true do
        if barTalking and not exports.bnd_npc:IsTalking() then barTalking = false end
        if nearKind and not Open and not barTalking then
            if nearKind == 'cashier' then showPrompt('[E] 칩 교환소')
            elseif nearKind == 'bar' then showPrompt('[E] 바텐더에게 주문하기')
            else
                local d = Defs[nearId]
                local g = d and Config.Games[d.game]
                showPrompt(('[E] %s'):format(g and g.label or '테이블'))
            end
            if IsControlJustReleased(0, 38) then
                hidePrompt()
                if nearKind == 'cashier' then openCashier() elseif nearKind == 'bar' then talkBar() else openTable(nearId) end
            end
            Wait(0)
        else
            if prompt then hidePrompt() end
            Wait(250)
        end
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    hidePrompt()
    standUp()
    if Open then SetNuiFocus(false, false) end
    for id in pairs(Spawned) do despawn(id) end
    if CashierPed and DoesEntityExist(CashierPed) then DeletePed(CashierPed) end
    if BarPed and DoesEntityExist(BarPed) then DeletePed(BarPed) end
    if barTalking then pcall(function() exports.bnd_npc:Close() end) end
    if blip then RemoveBlip(blip) end
end)
