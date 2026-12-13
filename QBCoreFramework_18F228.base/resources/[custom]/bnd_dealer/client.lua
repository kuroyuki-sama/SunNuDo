local QBCore = exports['qb-core']:GetCoreObject()

local Peds, Blips = {}, {}
local talking, shown = false, false
local Catalog = nil

local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end

local function loadModel(m)
    local h = GetHashKey(m)
    RequestModel(h)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
    return HasModelLoaded(h) and h or nil
end

-- 딜러 NPC (내 화면에만 있는 고정 NPC)
local function spawnPed(id)
    local d = Config.Dealers[id]
    local h = loadModel(Config.PedModel)
    if not h then return end
    local c = d.pos
    local ok, gz = GetGroundZFor_3dCoord(c.x, c.y, c.z + 1.0, false)
    local ped = CreatePed(4, h, c.x, c.y, (ok and gz or c.z - 1.0), c.w, false, true)
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityHeading(ped, c.w)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_CLIPBOARD', 0, true)
    SetModelAsNoLongerNeeded(h)
    Peds[id] = ped
end

local function removePed(id)
    if Peds[id] and DoesEntityExist(Peds[id]) then DeleteEntity(Peds[id]) end
    Peds[id] = nil
end

local function makeBlips()
    for _, b in pairs(Blips) do RemoveBlip(b) end
    Blips = {}
    for id, d in pairs(Config.Dealers) do
        local b = AddBlipForCoord(d.pos.x, d.pos.y, d.pos.z)
        SetBlipSprite(b, Config.Blip.sprite)
        SetBlipColour(b, Config.Blip.color)
        SetBlipScale(b, Config.Blip.scale)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(d.name)
        EndTextCommandSetBlipName(b)
        Blips[id] = b
    end
end
CreateThread(makeBlips)

-- 관리자가 자리를 옮기면 바로 반영 (bnd_dev 저장은 설정 동기화로 와요)
local function moved(id)
    removePed(id)
    makeBlips()
end
RegisterNetEvent('bnd_dealer:client:moved', function(id, pos)
    if Config.Dealers[id] then Config.Dealers[id].pos = pos moved(id) end
end)
-- 설정 동기화(cfgsync)가 값을 바꾼 뒤에 다시 그려요
local function resync(res)
    if res ~= GetCurrentResourceName() then return end
    SetTimeout(200, function() for id in pairs(Config.Dealers) do moved(id) end end)
end
AddEventHandler('bnd_cfg:set', resync)
AddEventHandler('bnd_cfg:all', resync)

--------------------------------------------------------------------------------
-- 딜러와 대화: 종류 고르기 → 차 고르기 → 사기 (경찰서 · 시청과 같은 대화창)
--------------------------------------------------------------------------------
local function pageOf(list, page)
    local per = Config.PageSize
    local pages = math.max(1, math.ceil(#list / per))
    page = math.max(1, math.min(page, pages))
    local out = {}
    for i = (page - 1) * per + 1, math.min(#list, page * per) do out[#out + 1] = list[i] end
    return out, page, pages
end

local function talk(id)
    local d = Config.Dealers[id]
    local ped = Peds[id]
    if shown then exports['qb-core']:HideText() shown = false end
    talking = true

    local view = { kind = 'main' }   -- main · cats · cars · confirm

    local function render()
        if view.kind == 'main' then
            return '어서 오세요! 새 차 보러 오셨어요? 사신 차는 ' .. d.garageName .. '으로 바로 보내 드려요.', {
                { id = 'browse', label = '차 둘러보기', icon = 'car' },
                { id = 'exit', label = '나가기', icon = 'exit' },
            }
        elseif view.kind == 'cats' then
            local items, page, pages = pageOf(Catalog, view.page or 1)
            view.page = page
            local opts = {}
            for _, c in ipairs(items) do opts[#opts + 1] = { id = 'cat:' .. c.id, label = ('%s (%d대)'):format(c.label, #c.cars), icon = 'car' } end
            if page < pages then opts[#opts + 1] = { id = 'next', label = '다음 쪽 →', icon = 'info' } end
            if page > 1 then opts[#opts + 1] = { id = 'prev', label = '← 이전 쪽', icon = 'back' } end
            opts[#opts + 1] = { id = 'exit', label = '나가기', icon = 'exit' }
            return ('어떤 종류를 보여 드릴까요? (%d / %d쪽)'):format(page, pages), opts
        elseif view.kind == 'cars' then
            local cat = view.cat
            local items, page, pages = pageOf(cat.cars, view.page or 1)
            view.page = page
            local opts = {}
            for _, car in ipairs(items) do
                opts[#opts + 1] = { id = 'car:' .. car.model, label = ('%s %s · %s'):format(car.brand, car.name, won(car.price)), icon = 'money' }
            end
            if page < pages then opts[#opts + 1] = { id = 'next', label = '다음 쪽 →', icon = 'info' } end
            if page > 1 then opts[#opts + 1] = { id = 'prev', label = '← 이전 쪽', icon = 'back' } end
            opts[#opts + 1] = { id = 'back', label = '다른 종류 보기', icon = 'back' }
            return ('%s예요. 싼 차부터 보여 드릴게요. (%d / %d쪽)'):format(cat.label, page, pages), opts
        else
            local car = view.car
            return ('%s %s, %s이에요. 은행에서 결제하고 (모자라면 현금) 차는 %s으로 보내 드려요. 살까요?'):format(car.brand, car.name, won(car.price), d.garageName), {
                { id = 'buy', label = '네, 살게요', icon = 'cart' },
                { id = 'back', label = '다시 고를게요', icon = 'back' },
                { id = 'exit', label = '나가기', icon = 'exit' },
            }
        end
    end

    local function onPick(pick)
        if not pick or pick == 'exit' then talking = false return false end
        if pick == 'browse' then view = { kind = 'cats', page = 1 }
        elseif pick == 'next' then view.page = (view.page or 1) + 1
        elseif pick == 'prev' then view.page = (view.page or 1) - 1
        elseif pick == 'back' then
            if view.kind == 'confirm' then view = { kind = 'cars', cat = view.cat, page = view.backPage }
            else view = { kind = 'cats', page = view.catPage or 1 } end
        elseif pick:sub(1, 4) == 'cat:' then
            local cid = pick:sub(5)
            for _, c in ipairs(Catalog) do if c.id == cid then view = { kind = 'cars', cat = c, page = 1, catPage = view.page } break end end
        elseif pick:sub(1, 4) == 'car:' then
            local m = pick:sub(5)
            for _, car in ipairs(view.cat.cars) do
                if car.model == m then view = { kind = 'confirm', car = car, cat = view.cat, backPage = view.page, catPage = view.catPage } break end
            end
        elseif pick == 'buy' then
            TriggerServerEvent('bnd_dealer:server:buy', id, view.car.model)
            talking = false
            return false
        end
        local text, opts = render()
        exports.bnd_npc:Say(text, opts)
        return true
    end

    local function start()
        local text, opts = render()
        exports.bnd_npc:Talk({ ped = ped, name = d.name .. ' · 딜러', text = text, options = opts }, function(pick)
            local ok, keep = pcall(onPick, pick)
            if not ok then talking = false return false end
            return keep
        end)
    end

    if Catalog then return start() end
    QBCore.Functions.TriggerCallback('bnd_dealer:server:catalog', function(list)
        Catalog = list or {}
        start()
    end)
end

-- 가까이 가면 딜러를 만들고, 앞에 서면 [E]
CreateThread(function()
    while true do
        local sleep = 800
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local near = nil
        for id, d in pairs(Config.Dealers) do
            local dist = #(pos - vector3(d.pos.x, d.pos.y, d.pos.z))
            if dist < 60.0 then
                if not Peds[id] or not DoesEntityExist(Peds[id]) then spawnPed(id) end
            elseif Peds[id] and dist > 90.0 then
                removePed(id)
            end
            if dist < Config.TalkDistance then near = id end
        end
        if talking and not exports.bnd_npc:IsTalking() then talking = false end
        if near and not talking and not IsPedInAnyVehicle(ped, false) then
            sleep = 0
            if not shown then exports['qb-core']:DrawText('[E] 딜러와 대화하기', 'left') shown = true end
            if IsControlJustReleased(0, 38) then talk(near) end
        elseif shown then
            exports['qb-core']:HideText()
            shown = false
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for id in pairs(Peds) do removePed(id) end
    if shown then exports['qb-core']:HideText() end
end)
