-- 선누도 식당 사기 (게임 쪽): 카운터 [E] → 사기 · 주인 메뉴 · 손님 메뉴 (bnd_npc 대화창)
local QBCore = exports['qb-core']:GetCoreObject()
local shown, open = false, false

local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end
local function prompt(on, text)
    if on and shown ~= text then exports['qb-core']:DrawText(text, 'left') shown = text
    elseif not on and shown then exports['qb-core']:HideText() shown = false end
end

-- NPC 식당 직원 (카운터 자리에 서 있어요 · /cookcounter 로 옮기면 따라 옮겨요)
local Peds = {}
local function spawnPed(ri)
    local r = Config.Restaurants[ri]
    if Peds[ri] and DoesEntityExist(Peds[ri]) then DeleteEntity(Peds[ri]) end
    Peds[ri] = nil
    if not r or not r.npc or not r.counter then return end
    local hash = GetHashKey(r.npc.model or 's_m_y_chef_01')
    if not IsModelInCdimage(hash) then return end
    RequestModel(hash)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < t do Wait(10) end
    if not HasModelLoaded(hash) then return end
    local c = r.counter
    local ped = CreatePed(4, hash, c.x, c.y, c.z - 1.0, c.w or 0.0, false, true)
    SetModelAsNoLongerNeeded(hash)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    Peds[ri] = ped
end
CreateThread(function() for ri in ipairs(Config.Restaurants or {}) do spawnPed(ri) end end)

RegisterNetEvent('bnd_cook:client:counter', function(ri, c) if Config.Restaurants[ri] then Config.Restaurants[ri].counter = c CreateThread(function() spawnPed(ri) end) end end)
AddEventHandler('bnd_cfg:all', function(res) if res == GetCurrentResourceName() then SetTimeout(300, function() for ri in ipairs(Config.Restaurants or {}) do spawnPed(ri) end end) end end)
AddEventHandler('bnd_cfg:set', function(res) if res == GetCurrentResourceName() then SetTimeout(300, function() for ri in ipairs(Config.Restaurants or {}) do spawnPed(ri) end end) end end)

-- NPC 식당: 메뉴 고르기 → 1개 사기 (계속 사려면 다시 열려요)
local function npcMenu(ri)
    local r = Config.Restaurants[ri]
    local opts = {}
    for i, m in ipairs(r.npc.menu or {}) do
        local def = QBCore.Shared.Items[m.item]
        if def then opts[#opts + 1] = { id = 'm' .. i, label = ('%s · %s'):format(def.label, won(m.price)), icon = 'cart' } end
    end
    opts[#opts + 1] = { id = 'exit', label = '나가기', icon = 'exit' }
    open = true
    exports.bnd_npc:Talk({ ped = Peds[ri], name = r.label, text = '어서 오세요! 뭘 드릴까요?', options = opts }, function(p)
        open = false
        local i = p and p:sub(1, 1) == 'm' and tonumber(p:sub(2))
        if i then TriggerServerEvent('bnd_cook:server:buyNpc', ri, i) SetTimeout(600, function() npcMenu(ri) end) end
    end)
end

local counter
local function talk(name, text, options, cb)
    open = true
    exports.bnd_npc:Talk({ name = name, text = text, options = options }, function(p) open = false cb(p) end)
end

-- 주인: 진열하기 (가방에 있는 식당 음식 → 개수 · 값)
local function stockMenu(ri, d)
    if #d.have == 0 then return QBCore.Functions.Notify('가방에 진열할 식당 음식이 없어요. 주방에서 먼저 요리해 주세요.', 'error') end
    local opts = {}
    for i, h in ipairs(d.have) do opts[#opts + 1] = { id = 'h' .. i, label = ('%s (가방 %d개)'):format(h.label, h.count), icon = 'store' } end
    opts[#opts + 1] = { id = 'back', label = '돌아가기', icon = 'back' }
    talk(d.label, '어떤 음식을 진열할까요?', opts, function(p)
        if p == 'back' then return counter(ri) end
        local h = p and d.have[tonumber(p:sub(2))]
        if not h then return end
        local r = exports['qb-input']:ShowInput({
            header = h.label .. ' 진열하기', submitText = '진열하기',
            inputs = {
                { text = ('개수 (가방 %d개)'):format(h.count), name = 'n', type = 'number', isRequired = true, default = h.count },
                { text = '1개 값 (원)', name = 'price', type = 'number', isRequired = true },
            },
        })
        if r and tonumber(r.n) and tonumber(r.price) then TriggerServerEvent('bnd_cook:server:stock', ri, h.item, tonumber(r.n), tonumber(r.price)) end
    end)
end

local function unstockMenu(ri, d)
    if #d.stock == 0 then return QBCore.Functions.Notify('진열한 음식이 없어요.', 'error') end
    local opts = {}
    for i, s in ipairs(d.stock) do opts[#opts + 1] = { id = 's' .. i, label = ('%s %d개 빼기'):format(s.label, s.count), icon = 'back' } end
    opts[#opts + 1] = { id = 'back', label = '돌아가기', icon = 'back' }
    talk(d.label, '어떤 음식을 뺄까요? 전부 가방으로 돌아와요.', opts, function(p)
        if p == 'back' then return counter(ri) end
        local s = p and d.stock[tonumber(p:sub(2))]
        if s then TriggerServerEvent('bnd_cook:server:unstock', ri, s.item) end
    end)
end

local function menuText(d)
    if #d.stock == 0 then return '지금 파는 음식이 없어요.' end
    local t = {}
    for _, s in ipairs(d.stock) do t[#t + 1] = ('%s %s (%d개)'):format(s.label, won(s.price), s.count) end
    return '오늘의 메뉴: ' .. table.concat(t, ' · ')
end

counter = function(ri)
    QBCore.Functions.TriggerCallback('bnd_cook:server:counter', function(d)
        if not d then return end
        if d.business and not d.owned then
            return talk(d.label, '아직 주인이 없는 가게예요. 가게 앞 관리인에게 말을 걸면 사업장으로 인수할 수 있어요.', {
                { id = 'exit', label = '나가기', icon = 'exit' },
            }, function() end)
        end
        if d.business and d.mine then
            return TriggerEvent('bnd_mdt:client:openTab', 'business', 'cook')
        end
        if not d.owned then
            return talk(d.label, ('주인이 없는 식당이에요. %s에 살 수 있어요. 사면 주방에서 요리하고, 카운터에 진열해서 팔 수 있어요.'):format(won(d.price)), {
                { id = 'buy', label = ('%s에 식당 사기'):format(won(d.price)), icon = 'money' },
                { id = 'exit', label = '나가기', icon = 'exit' },
            }, function(p) if p == 'buy' then TriggerServerEvent('bnd_cook:server:buyPlace', ri) end end)
        end
        if d.mine then
            return talk(d.label .. ' · 주인', ('금고 %s · %s'):format(won(d.safe), menuText(d)), {
                { id = 'stock', label = '음식 진열하기', icon = 'store' },
                { id = 'unstock', label = '진열 빼기', icon = 'back' },
                { id = 'collect', label = ('금고 받기 (%s)'):format(won(d.safe)), icon = 'money', disabled = d.safe <= 0 },
                { id = 'sell', label = ('식당 팔기 (%s + 금고)'):format(won(d.sellBack)), icon = 'donate' },
                { id = 'exit', label = '나가기', icon = 'exit' },
            }, function(p)
                if p == 'stock' then stockMenu(ri, d)
                elseif p == 'unstock' then unstockMenu(ri, d)
                elseif p == 'collect' then TriggerServerEvent('bnd_cook:server:collect', ri)
                elseif p == 'sell' then
                    talk(d.label, ('정말 파시겠어요? %s + 금고 돈을 받아요. 되돌릴 수 없어요.'):format(won(d.sellBack)), {
                        { id = 'yes', label = '식당 팔기', icon = 'money' }, { id = 'back', label = '안 팔래요', icon = 'back' },
                    }, function(q) if q == 'yes' then TriggerServerEvent('bnd_cook:server:sellPlace', ri) elseif q == 'back' then counter(ri) end end)
                end
            end)
        end
        -- 손님
        local opts = {}
        for i, s in ipairs(d.stock) do opts[#opts + 1] = { id = 's' .. i, label = ('%s · %s (%d개 남음)'):format(s.label, won(s.price), s.count), icon = 'cart' } end
        opts[#opts + 1] = { id = 'exit', label = '나가기', icon = 'exit' }
        talk(d.label, d.business and ('%s 에 어서 오세요! %s'):format(d.label, menuText(d)) or ('%s 님의 식당이에요. %s'):format(d.ownerName or '', menuText(d)), opts, function(p)
            local s = p and p:sub(1, 1) == 's' and d.stock[tonumber(p:sub(2))]
            if s then TriggerServerEvent('bnd_cook:server:buyFood', ri, s.item) SetTimeout(600, function() counter(ri) end) end
        end)
    end, ri)
end

-- 키오스크: 손님 구매 화면 (진열된 음식 사기만)
local function kiosk(ri)
    QBCore.Functions.TriggerCallback('bnd_cook:server:counter', function(d)
        if not d then return end
        if d.business and not d.owned then return QBCore.Functions.Notify('아직 문을 열지 않은 가게예요.', 'error') end
        local opts = {}
        for i, s in ipairs(d.stock) do opts[#opts + 1] = { id = 's' .. i, label = ('%s · %s (%d개 남음)'):format(s.label, won(s.price), s.count), icon = 'cart' } end
        opts[#opts + 1] = { id = 'exit', label = '나가기', icon = 'exit' }
        talk(d.label .. ' · 키오스크', menuText(d), opts, function(p)
            local s = p and p:sub(1, 1) == 's' and d.stock[tonumber(p:sub(2))]
            if s then TriggerServerEvent('bnd_cook:server:buyFood', ri, s.item) SetTimeout(600, function() kiosk(ri) end) end
        end)
    end, ri)
end

local deliv, dBlip = nil, nil

local bikeBlips = {}
local function endDelivery()
    deliv = nil
    if dBlip then RemoveBlip(dBlip) dBlip = nil end
    for _, b in ipairs(bikeBlips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    bikeBlips = {}
end

-- 배달 오토바이 자리 (배달 중일 때만 지도에)
local function showBikeSpots()
    for _, sp in ipairs(((Config.Delivery or {}).Bike or {}).Spawns or {}) do
        local b = AddBlipForCoord(sp.x, sp.y, sp.z)
        SetBlipSprite(b, 226) SetBlipColour(b, 5) SetBlipScale(b, 0.7) SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING') AddTextComponentString('배달 오토바이') EndTextCommandSetBlipName(b)
        bikeBlips[#bikeBlips + 1] = b
    end
end
local function bikeSpotNear()
    if not deliv then return nil end
    local B = (Config.Delivery or {}).Bike or {}
    local pos = GetEntityCoords(PlayerPedId())
    for i, sp in ipairs(B.Spawns or {}) do
        local d = #(pos - vector3(sp.x, sp.y, sp.z))
        if d < 30.0 then
            DrawMarker(36, sp.x, sp.y, sp.z + 0.3, 0, 0, 0, 0, 0, sp.w, 0.8, 0.8, 0.8, 255, 200, 60, 190, true, false, 2, false, nil, nil, false)
            if d < (B.Range or 3.0) then return i end
        end
    end
end
RegisterNetEvent('bnd_cook:client:deliveryBike', function(net, plate)
    local t = GetGameTimer() + 4000
    while not NetworkDoesNetworkIdExist(net) and GetGameTimer() < t do Wait(20) end
    local veh = NetworkDoesNetworkIdExist(net) and NetworkGetEntityFromNetworkId(net) or 0
    if veh == 0 then return end
    SetVehicleNumberPlateText(veh, plate)
    pcall(function() exports['bnd_fuel']:SetFuel(veh, 100.0) end)
    SetVehicleEngineOn(veh, true, true, false)
    TaskWarpPedIntoVehicle(PlayerPedId(), veh, -1)
    QBCore.Functions.Notify('배달 오토바이를 꺼냈어요. 배달이 끝나면 사라져요.', 'success')
end)

RegisterNetEvent('bnd_cook:client:delivery', function(o)
    endDelivery()
    deliv = o
    local b = (Config.Delivery or {}).Blip or {}
    dBlip = AddBlipForCoord(o.x, o.y, o.z)
    SetBlipSprite(dBlip, b.sprite or 1)
    SetBlipColour(dBlip, b.colour or 5)
    SetBlipScale(dBlip, b.scale or 0.9)
    SetBlipRoute(dBlip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString(b.name or '배달 목적지')
    EndTextCommandSetBlipName(dBlip)
    SetNewWaypoint(o.x, o.y)
    showBikeSpots()
    QBCore.Functions.Notify(('배달 시작! %s 님에게 가져다 주세요. 지도에 표시했어요. (배달 오토바이는 지도의 오토바이 자리에서 [E])'):format(o.who or '손님'), 'success', 9000)
end)
RegisterNetEvent('bnd_cook:client:deliveryEnd', endDelivery)

local function deliveryNear()
    if not deliv then return false end
    return #(GetEntityCoords(PlayerPedId()) - vector3(deliv.x, deliv.y, deliv.z)) < ((Config.Delivery or {}).DeliverRange or 4.0)
end

CreateThread(function()
    while true do
        local sleep = 800
        local near, fac = nil, nil
        if LocalPlayer.state.isLoggedIn and not open and not IsPedInAnyVehicle(PlayerPedId(), false) then
            local pos = GetEntityCoords(PlayerPedId())
            for ri, r in ipairs(Config.Restaurants or {}) do
                local c = (r.price or r.npc) and r.counter
                if c then
                    local d = #(pos - vector3(c.x, c.y, c.z))
                    if d < 15.0 then
                        sleep = 0
                        if not r.npc then DrawMarker(20, c.x, c.y, c.z + 0.1, 0, 0, 0, 0, 180.0, 0, 0.35, 0.35, 0.3, 61, 220, 132, 190, true, true, 2, false, nil, nil, false) end
                        if d < (r.npc and 2.5 or Config.CounterDistance) then near = ri end
                    end
                end
                if r.price and not r.npc then
                    for _, kind in ipairs({ 'fridge', 'kiosk' }) do
                        local f = r[kind]
                        if f then
                            local d = #(pos - vector3(f.x, f.y, f.z))
                            if d < 15.0 then sleep = 0 end
                            if d < (Config.FacilityDistance or 1.8) then fac = { ri = ri, kind = kind } end
                        end
                    end
                end
            end
            -- 배달 목적지 표시 (40m 안에서)
            if deliv then
                local dd = #(pos - vector3(deliv.x, deliv.y, deliv.z))
                if dd < 40.0 then
                    sleep = 0
                    DrawMarker(1, deliv.x, deliv.y, deliv.z - 0.95, 0, 0, 0, 0, 0, 0, 1.6, 1.6, 0.4, 255, 200, 60, 150, false, false, 2, false, nil, nil, false)
                end
            end
        end
        if open and not exports.bnd_npc:IsTalking() then open = false end

        local isNpc = near and Config.Restaurants[near].npc
        local atDest = deliveryNear()
        local bikeAt = (not near and not fac and not atDest and not IsPedInAnyVehicle(PlayerPedId(), false)) and bikeSpotNear() or nil
        if deliv then sleep = math.min(sleep, 0) end
        local text = near and (isNpc and '[E] 음식 주문하기' or '[E] 카운터')
            or (fac and (fac.kind == 'fridge' and '[E] 냉장고' or '[E] 키오스크'))
            or (atDest and '[E] 배달 전달하기') or (bikeAt and '[E] 배달 오토바이 꺼내기') or nil
        prompt(text ~= nil, text)

        if IsControlJustReleased(0, 38) then
            if near then
                prompt(false)
                if isNpc then npcMenu(near) else counter(near) end
            elseif fac then
                prompt(false)
                if fac.kind == 'fridge' then TriggerServerEvent('bnd_cook:server:openFridge', fac.ri) else kiosk(fac.ri) end
            elseif atDest then
                prompt(false)
                TriggerServerEvent('bnd_cook:server:deliverDone', deliv.id)
            elseif bikeAt then
                prompt(false)
                TriggerServerEvent('bnd_cook:server:deliveryBike', bikeAt)
            end
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then endDelivery() end
end)
--------------------------------------------------------------------------------
-- 시설 프롭 (내 화면에서만 만들어요 · 가까이 가면 생기고 멀어지면 사라져요)
--------------------------------------------------------------------------------
local FacProps, FacModel = {}, {}

local function pickModel(kind)
    if FacModel[kind] ~= nil then return FacModel[kind] or nil end
    for _, name in ipairs((Config.FacilityModels or {})[kind] or {}) do
        local h = joaat(name)
        if IsModelValid(h) then FacModel[kind] = h return h end
    end
    FacModel[kind] = false
    print(('[bnd_cook] %s 프롭 모델을 찾지 못했어요. Config.FacilityModels 를 확인하세요.'):format(kind))
    return nil
end

local function dropProp(k)
    if FacProps[k] and DoesEntityExist(FacProps[k]) then DeleteEntity(FacProps[k]) end
    FacProps[k] = nil
end

CreateThread(function()
    while true do
        if LocalPlayer.state.isLoggedIn then
            local pos = GetEntityCoords(PlayerPedId())
            for ri, r in ipairs(Config.Restaurants or {}) do
                if r.price and not r.npc then
                    for _, kind in ipairs({ 'fridge', 'kiosk' }) do
                        local f, k = r[kind], ri .. ':' .. kind
                        local want = f and #(pos - vector3(f.x, f.y, f.z)) < 60.0
                        if want and not (FacProps[k] and DoesEntityExist(FacProps[k])) then
                            local h = pickModel(kind)
                            if h then
                                RequestModel(h)
                                local t = GetGameTimer() + 3000
                                while not HasModelLoaded(h) and GetGameTimer() < t do Wait(50) end
                                if HasModelLoaded(h) then
                                    local o = CreateObject(h, f.x, f.y, f.z + (Config.FacilityZOffset or -1.0), false, false, false)
                                    SetEntityHeading(o, f.w)
                                    FreezeEntityPosition(o, true)
                                    FacProps[k] = o
                                end
                            end
                        elseif not want and FacProps[k] then
                            dropProp(k)
                        end
                    end
                end
            end
        end
        Wait(2000)
    end
end)

-- 위치를 바꾸면 프롭을 지워서 새 자리에 다시 만들어요
RegisterNetEvent('bnd_cook:client:facility', function(ri, kind, v)
    if Config.Restaurants[ri] then Config.Restaurants[ri][kind] = v end
    for k in pairs(FacProps) do dropProp(k) end
end)
AddEventHandler('bnd_cfg:set', function(res)
    if res == GetCurrentResourceName() then SetTimeout(300, function() for k in pairs(FacProps) do dropProp(k) end end) end
end)
AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then for k in pairs(FacProps) do dropProp(k) end end
end)