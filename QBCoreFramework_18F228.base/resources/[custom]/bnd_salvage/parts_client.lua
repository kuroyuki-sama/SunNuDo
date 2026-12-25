-- 차량 부품 상점 (직원 NPC · 팝업창) + 큰 부품을 양손으로 들고 다니기
local QBCore = exports['qb-core']:GetCoreObject()
local T = Config.Tire
local Peds, Blips, Shown = {}, {}, false
BndShops = {}               -- 관리자가 정한 상점 자리 (서버가 보내 줘요) { id, name, pos }

function BndTires()   -- 가방의 폐타이어 · 새 타이어 · 뺀 타이어 수
    local old, new, used = 0, 0, 0
    for _, it in pairs((QBCore.Functions.GetPlayerData() or {}).items or {}) do
        if it and it.name == T.OldItem then old = old + (it.amount or 1) elseif it and it.name == T.NewItem then new = new + (it.amount or 1)
        elseif it and it.name == T.UsedItem then used = used + (it.amount or 1) end
    end
    return old, new, used
end

function BndCount(name)   -- 가방에 있는 물건 수
    local n = 0
    for _, it in pairs((QBCore.Functions.GetPlayerData() or {}).items or {}) do if it and it.name == name then n = n + (it.amount or 1) end end
    return n
end
function BndDoors() return Config.Door.Item and BndCount(Config.Door.Item) or 0 end

function BndHasStand()
    if not Config.StandItem then return true end
    for _, it in pairs((QBCore.Functions.GetPlayerData() or {}).items or {}) do if it and it.name == Config.StandItem then return true end end
    return false
end

local function load(model)
    local h = joaat(model)
    if not IsModelInCdimage(h) then return nil end
    RequestModel(h)
    local t = GetGameTimer() + 4000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
    return HasModelLoaded(h) and h or nil
end
BndLoadModel = load

local function dropPed(i) if Peds[i] and DoesEntityExist(Peds[i]) then DeleteEntity(Peds[i]) end Peds[i] = nil end
local function refresh()
    for i in pairs(Peds) do dropPed(i) end
    for _, b in ipairs(Blips) do RemoveBlip(b) end
    Blips = {}
    for i, s in ipairs(BndShops) do
        local b = AddBlipForCoord(s.pos.x, s.pos.y, s.pos.z)
        SetBlipSprite(b, 402) SetBlipColour(b, 47) SetBlipScale(b, 0.7) SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName('차량 부품 상점') EndTextCommandSetBlipName(b)
        Blips[i] = b
    end
end
RegisterNetEvent('bnd_salvage:client:shops', function(list)
    BndShops = {}
    for i, s in ipairs(list or {}) do BndShops[i] = { id = s.id, name = Config.PartsName, pos = vector4(s.x, s.y, s.z, s.h) } end
    refresh()
end)
CreateThread(function() Wait(2000) TriggerServerEvent('bnd_salvage:server:shops') end)

local function spawn(i, s)
    local h = load(Config.PartsPed)
    if not h or Peds[i] then return end
    local ok, gz = GetGroundZFor_3dCoord(s.pos.x, s.pos.y, s.pos.z + 1.0, false)
    local ped = CreatePed(4, h, s.pos.x, s.pos.y, ok and gz or s.pos.z - 1.0, s.pos.w, false, true)
    SetEntityHeading(ped, s.pos.w)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetModelAsNoLongerNeeded(h)
    Peds[i] = ped
end

-- 상점 팝업창 (html/shop.js)
local Open = false
local function ask(act, data, cb) QBCore.Functions.TriggerCallback('bnd_salvage:server:shop', cb, act, data) end
local function closeShop()
    if not Open then return end
    Open = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'shopClose' })
end
local function openShop()
    ask('info', nil, function(r)
        if not r or not r.ok then return QBCore.Functions.Notify(r and r.msg or '지금은 열 수 없어요.', 'error') end
        local list, need = {}, BndNeeds()
        for i, c in ipairs(BndCatalog()) do
            local it = QBCore.Shared.Items[c.item] or {}
            list[i] = { item = c.item, label = it.label or c.item, image = it.image or '', kg = (it.weight or 0) / 1000, price = c.price, max = c.max, cat = c.cat, desc = c.desc, tire = c.tire, need = need[c.item] or 0 }
        end
        Open = true
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'shop', name = Config.PartsName, list = list, status = r, maxTires = T.MaxTires, old = T.OldItem, used = T.UsedItem, new = T.NewItem,
            sell = { price = T.SellPrice, label = (QBCore.Shared.Items[T.OldItem] or {}).label or '폐타이어', image = (QBCore.Shared.Items[T.OldItem] or {}).image or '' } })
    end)
end
RegisterNUICallback('shopAct', function(d, cb) ask(d.act, d.cart, function(r) cb(r or { ok = false }) end) end)
RegisterNUICallback('shopClose', function(_, cb) cb('ok') closeShop() end)
CreateThread(function()   -- 쓰러지거나 멀어지면 창을 닫아요
    while true do
        Wait(500)
        if Open then
            local ped, near = PlayerPedId(), false
            local pos = GetEntityCoords(ped)
            for _, s in ipairs(BndShops) do if #(pos - vector3(s.pos.x, s.pos.y, s.pos.z)) < 6.0 then near = true end end
            if not near or IsEntityDead(ped) then closeShop() end
        end
    end
end)

local function hint(on)
    if on == Shown then return end
    Shown = on
    if on then exports['qb-core']:DrawText('[E] 차량 부품 상점', 'left') else exports['qb-core']:HideText() end
end
CreateThread(function()
    while true do
        local sleep, near = 1000, nil
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        for i, s in ipairs(BndShops) do
            local d = #(pos - vector3(s.pos.x, s.pos.y, s.pos.z))
            if d < 60.0 then if not Peds[i] then spawn(i, s) end elseif d > 80.0 and Peds[i] then dropPed(i) end
            if d < 15.0 then sleep = 200 end
            if d < 2.6 then near = i end
        end
        if near and not IsPedInAnyVehicle(ped, false) and not IsEntityDead(ped) and not IsNuiFocused() then
            sleep = 0
            hint(true)
            if IsControlJustReleased(0, 38) then hint(false) openShop() Wait(700) end
        else
            hint(false)
        end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- 양손으로 들기: 타이어가 새로 들어오면 들어요 · [G] 로 가방에 넣고, 가방에서 타이어를 사용하면 다시 들어요
--------------------------------------------------------------------------------
BndTireBusy = false          -- 수리 동작 중에는 잠깐 안 들어요
local Held, HeldItem = nil, nil
local Stowed, Pick, Last = false, nil, nil   -- 가방에 넣어 둠 · 사용해서 고른 타이어 · 지난번 타이어 수
RegisterNetEvent('bnd_salvage:client:holdTire', function(item)
    if Held and HeldItem == item then Stowed = true else Stowed, Pick = false, item end
end)
local DICT = 'anim@heists@box_carry@'
local function letGo()
    if not Held then return end
    if DoesEntityExist(Held) then DetachEntity(Held, true, true) DeleteEntity(Held) end
    Held, HeldItem = nil, nil
    StopAnimTask(PlayerPedId(), DICT, 'idle', 3.0)
end
CreateThread(function()
    while true do
        local sleep = 500
        local ped = PlayerPedId()
        local old, new, used = BndTires()
        local count = { [T.NewItem] = new, [T.UsedItem] = used, [T.OldItem] = old }
        local door = Config.Door.Item
        if door then count[door] = BndDoors() end
        local block = Config.Engine.HoldItem
        count[block] = BndCount(block)
        if Last then
            for item, n in pairs(count) do
                if n > (Last[item] or 0) then   -- 새로 들어온 부품은 손에 들어요
                    Stowed, Pick = false, item
                    QBCore.Functions.Notify('[G] 를 누르면 가방에 넣어요.', 'primary', 5000)
                end
            end
        else
            Stowed = true   -- 접속하자마자 들고 있지 않게
        end
        Last = (QBCore.Functions.GetPlayerData() or {}).citizenid and count or nil   -- 캐릭터를 고르기 전에는 세지 않아요
        if Pick and count[Pick] < 1 then Pick = nil end
        local want = not Stowed and (Pick or count[block] > 0 and block or door and count[door] > 0 and door or new > 0 and T.NewItem or used > 0 and T.UsedItem or old > 0 and T.OldItem) or nil
        local md = (QBCore.Functions.GetPlayerData() or {}).metadata or {}
        if want and (BndTireBusy or IsPedInAnyVehicle(ped, true) or IsEntityDead(ped) or md.isdead or md.inlaststand or md.ishandcuffed or IsPedSwimming(ped)) then want = nil end
        if HeldItem ~= want then letGo() end
        if want and not Held then
            local h = load(want == block and Config.Engine.Prop or want == door and Config.Door.Prop or want == T.OldItem and T.OldProp or T.NewProp) or load(want == door and 'prop_car_door_02' or T.FallbackProp)
            if h then
                SetCurrentPedWeapon(ped, joaat('WEAPON_UNARMED'), true)
                local c = GetEntityCoords(ped)
                local o = CreateObject(h, c.x, c.y, c.z + 0.2, true, true, false)
                SetEntityCollision(o, false, false)
                local p = T.CarryOffset
                if want == door or want == block then   -- 문 · 엔진은 모델마다 기준점이 달라서 한가운데를 손에 맞추고, 긴 쪽이 몸 앞에 가로로 오게 돌려요
                    local lo, hi = GetModelDimensions(h)
                    local m, d = { (lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2 }, (want == block and Config.Engine or Config.Door).CarryOffset
                    if hi.y - lo.y > hi.x - lo.x then p = { d[1] + m[2], d[2] - m[1], d[3] - m[3], 0.0, 0.0, 90.0 }
                    else p = { d[1] - m[1], d[2] - m[2], d[3] - m[3], 0.0, 0.0, 0.0 } end
                end
                AttachEntityToEntity(o, ped, GetPedBoneIndex(ped, 28422), p[1], p[2], p[3], p[4], p[5], p[6], true, true, false, true, 1, true)
                SetModelAsNoLongerNeeded(h)
                Held, HeldItem = o, want
            end
        end
        if Held then
            sleep = 0
            if not IsEntityPlayingAnim(ped, DICT, 'idle', 3) and not IsPedRagdoll(ped) then
                RequestAnimDict(DICT)
                if HasAnimDictLoaded(DICT) then TaskPlayAnim(ped, DICT, 'idle', 5.0, -5.0, -1, 49, 0.0, false, false, false) end
            end
            if IsControlJustPressed(0, 47) and not IsNuiFocused() then Stowed = true end   -- G: 가방에 넣기
            -- 두 손이 바빠요: 달리기 · 점프 · 공격 · 무기 꺼내기 막기
            for _, c in ipairs({ 21, 22, 24, 25, 37, 44, 140, 141, 142, 257, 263 }) do DisableControlAction(0, c, true) end
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    for i in pairs(Peds) do dropPed(i) end
    letGo()
    hint(false)
    closeShop()
end)
