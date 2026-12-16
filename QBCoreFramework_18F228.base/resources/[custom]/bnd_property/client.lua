local QBCore = exports['qb-core']:GetCoreObject({ 'Functions' })

local State = {
    properties = {},
    inside = nil,
    shell = nil,
    furniture = {},
    furnitureEntities = {},
    blips = {},
    editMode = false,
    editing = nil,
}

local function notify(text, typ)
    QBCore.Functions.Notify(text, typ or 'primary')
end

local function fmtWon(n)
    return ('%s원'):format(tostring(math.floor(tonumber(n) or 0)):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', ''))
end

local function getProperty(id)
    return Config.Properties[id]
end

local function shellOrigin(property)
    return Config.InteriorOrigin(property)   -- config.lua (ipl 내부면 그 자리, 쉘이면 하늘 위 격자)
end

local function clearBlips()
    for _, group in pairs(State.blips) do
        if type(group) == 'table' then
            if group.map and DoesBlipExist(group.map) then RemoveBlip(group.map) end
            if group.mini and DoesBlipExist(group.mini) then RemoveBlip(group.mini) end
        elseif DoesBlipExist(group) then
            -- 이전 버전 형식과도 호환해요.
            RemoveBlip(group)
        end
    end
    State.blips = {}
end

local function setupBlip(blip, data, display)
    SetBlipSprite(blip, Config.Blip.sprite)
    SetBlipDisplay(blip, display)
    SetBlipScale(blip, Config.Blip.scale)
    SetBlipColour(blip, data.owned and (data.isOwner and 3 or 4) or Config.Blip.colour)
    SetBlipRoute(blip, false)
    SetBlipCategory(blip, Config.Blip.category or 10)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString(data.owned and (data.isOwner and '내 집' or '주택') or '선누도 부동산')
    EndTextCommandSetBlipName(blip)
end

local function rebuildBlips()
    clearBlips()
    if Config.ShowBlips ~= true then return end

    for id, data in pairs(State.properties) do
        local p = getProperty(id)
        if p and p.enabled then
            -- 하나만 만들어요: 큰 지도에는 항상, 미니맵에는 미니맵 화면 안에 들어올 때만 보여요 (short range)
            -- (예전엔 SetBlipAsShortRange(false) 처럼 블립 없이 불러서 아무 효과가 없었고, 미니맵 가장자리에 붙어 보였어요)
            local mapBlip = AddBlipForCoord(p.entrance.x, p.entrance.y, p.entrance.z)
            setupBlip(mapBlip, data, 2)
            SetBlipAsShortRange(mapBlip, true)
            local miniBlip = nil

            State.blips[#State.blips + 1] = { map = mapBlip, mini = miniBlip, propertyId = id }
        end
    end
end

CreateThread(function()
    while true do
        local wait = 1000
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local maxDistance = tonumber(Config.MinimapBlipDistance) or 300.0

        for _, group in pairs(State.blips) do
            if type(group) == 'table' and group.mini and DoesBlipExist(group.mini) then
                local property = getProperty(group.propertyId)
                if property and property.entrance then
                    local dx = pos.x - property.entrance.x
                    local dy = pos.y - property.entrance.y
                    local dz = pos.z - property.entrance.z
                    local distance = math.sqrt(dx * dx + dy * dy + dz * dz)
                    if distance <= maxDistance then
                        SetBlipDisplay(group.mini, 2)
                    else
                        SetBlipDisplay(group.mini, 0)
                    end
                else
                    SetBlipDisplay(group.mini, 0)
                end
            end
        end

        if #State.blips > 0 then wait = 500 end
        Wait(wait)
    end
end)

local function sync(cb, attempt)
    attempt = attempt or 0
    QBCore.Functions.TriggerCallback('bnd_property:server:list', function(data)
        if type(data) ~= 'table' and attempt < 5 then
            SetTimeout(1000, function() sync(cb, attempt + 1) end)
            return
        end
        State.properties = type(data) == 'table' and data or {}
        rebuildBlips()
        if cb then cb() end
    end)
end

local function closeMenu()
    ExecuteCommand('close')
end

local function openPropertyMdt(id)
    if GetResourceState('bnd_mdt') ~= 'started' then
        return notify('부동산 MDT가 준비되지 않았어요.', 'error')
    end
    TriggerEvent('bnd_mdt:client:openProperty', id)
end

local function openPropertyMenu(id)
    openPropertyMdt(id)
end

RegisterNetEvent('bnd_property:client:buy', function(args)
    local id = args and args.id
    local data = State.properties[id]
    if not data then return end
    QBCore.Functions.TriggerCallback('bnd_property:server:buyInfo', function(info)
        if not info then return notify('매물 정보를 불러오지 못했어요.', 'error') end
        if info.alreadyOwn then return notify('이미 집을 한 채 가지고 있어요.', 'error') end
        if info.owned then return notify('방금 다른 사람이 구매했어요.', 'error') end
        exports['qb-menu']:openMenu({
            { header = ('%s 구매'):format(info.label), isMenuHeader = true, txt = ('가격 %s'):format(fmtWon(info.price)) },
            { header = '정말 구매할게요', txt = '1인 1채 제한이 적용돼요.', params = { event = 'bnd_property:client:confirmBuy', args = { id = id } } },
            { header = '취소', params = { event = 'qb-menu:client:closeMenu' } },
        })
    end, id)
end)

RegisterNetEvent('bnd_property:client:confirmBuy', function(args)
    TriggerServerEvent('bnd_property:server:buy', args.id)
end)

RegisterNetEvent('bnd_property:client:enterRequest', function(args)
    TriggerServerEvent('bnd_property:server:enter', args.id)
end)

local function spawnFurniture(origin)
    for _, item in ipairs(State.furniture or {}) do
        local def = Config.Furniture[item.key]
        if def then
            local model = joaat(def.model)
            RequestModel(model)
            local tries = 0
            while not HasModelLoaded(model) and tries < 40 do Wait(50) tries = tries + 1 end
            if HasModelLoaded(model) then
                local ent = CreateObject(model, origin.x + item.x, origin.y + item.y, origin.z + item.z, false, false, false)
                SetEntityHeading(ent, item.h or 0.0)
                FreezeEntityPosition(ent, true)
                State.furnitureEntities[#State.furnitureEntities + 1] = ent
            end
        end
    end
end

local function loadShell(id, furniture)
    local property = getProperty(id)
    if not property then return false end
    local origin = shellOrigin(property)
    local interior = Config.Interiors[property.interior]
    if not interior then return false end

    -- 게임에 원래 있는 내부 (bob74_ipl): 그 자리로 옮겨 주기만 해요 (서버가 인스턴스를 나눠 줘요)
    if interior.type == 'ipl' then
        local p = interior.pos
        DoScreenFadeOut(400)
        while not IsScreenFadedOut() do Wait(10) end
        RequestCollisionAtCoord(p.x, p.y, p.z)
        local ped = PlayerPedId()
        SetEntityCoords(ped, p.x, p.y, p.z, false, false, false, false)
        SetEntityHeading(ped, p.w or 0.0)
        local t = GetGameTimer() + 3000
        while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < t do Wait(50) end
        State.shell = nil
        State.exitOffset = { x = 0.0, y = 0.0, z = 0.0, h = p.w or 0.0 }
        State.inside = id
        State.furniture = furniture or {}
        State.furnitureEntities = {}
        spawnFurniture(origin)
        Wait(200)
        DoScreenFadeIn(500)
        return true
    end

    if GetResourceState('qb-interior') ~= 'started' then return false, 'qb-interior 가 꺼져 있어요.' end
    -- 쉘 모델이 서버에 없으면 qb-interior 가 모델을 끝없이 기다려서 화면이 계속 까매요 → 미리 막아요
    if interior.model and not IsModelInCdimage(joaat(interior.model)) then
        return false, '이 집 내부 모델이 서버에 없어요. 관리자에게 알려 주세요.'
    end

    DoScreenFadeOut(400)
    while not IsScreenFadedOut() do Wait(10) end

    local ok, shell = pcall(function()
        -- exports 는 꼭 자기 자신(self)을 첫 인자로 넘겨야 해요. 안 넘기면 origin 이 빠져서 쉘을 못 만들어요
        return exports['qb-interior'][interior.exportName](exports['qb-interior'], origin)
    end)
    if not ok or type(shell) ~= 'table' then
        print(('[bnd_property] 집 내부 만들기 실패 (%s): %s'):format(tostring(interior.exportName), tostring(shell)))
        DoScreenFadeIn(400)
        return false
    end

    State.shell = shell
    State.exitOffset = shell[2] and shell[2].exit or { x = 1.5, y = -10.0, z = 0.0, h = 0.0 }
    State.inside = id
    State.furniture = furniture or {}
    State.furnitureEntities = {}

    spawnFurniture(origin)

    Wait(300)
    DoScreenFadeIn(500)
    return true
end

local function unloadShell()
    for _, ent in ipairs(State.furnitureEntities) do
        if DoesEntityExist(ent) then DeleteEntity(ent) end
    end
    State.furnitureEntities = {}
    if State.shell then
        local objects = State.shell[1] or State.shell
        pcall(function()
            exports['qb-interior']:DespawnInterior(objects, function() end)
        end)
    end
    State.shell = nil
    State.furniture = {}
    State.exitOffset = nil
end

RegisterNetEvent('bnd_property:client:enter', function(id, furniture)
    if GetResourceState('bnd_mdt') == 'started' then TriggerEvent('bnd_mdt:client:close') end
    local ok, why = loadShell(id, furniture)
    if not ok then
        State.inside = nil
        if not IsScreenFadedIn() then DoScreenFadeIn(300) end
        TriggerServerEvent('bnd_property:server:exit', id)   -- 서버의 '집 안' 기록 · 인스턴스(버킷)도 되돌려요
        notify(why or '집 내부를 불러오지 못했어요.', 'error')
        return
    end
end)

RegisterNetEvent('bnd_property:client:exit', function(id)
    if State.inside ~= id then return end
    DoScreenFadeOut(350)
    while not IsScreenFadedOut() do Wait(10) end
    unloadShell()
    local p = getProperty(id)
    SetEntityCoords(PlayerPedId(), p.entrance.x, p.entrance.y, p.entrance.z, false, false, false, false)
    SetEntityHeading(PlayerPedId(), p.entrance.w)
    Wait(200)
    DoScreenFadeIn(500)
    State.inside = nil
    State.editMode = false
    State.editing = nil
end)

RegisterNetEvent('bnd_property:client:eject', function(id, reason)
    if State.inside ~= id then return end
    DoScreenFadeOut(250)
    while not IsScreenFadedOut() do Wait(10) end
    unloadShell()
    local p = getProperty(id)
    if p then
        SetEntityCoords(PlayerPedId(), p.entrance.x, p.entrance.y, p.entrance.z, false, false, false, false)
        SetEntityHeading(PlayerPedId(), p.entrance.w)
    end
    State.inside = nil
    State.editMode = false
    State.editing = nil
    DoScreenFadeIn(350)
    notify(reason or '집이 더 이상 이용할 수 없어요.', 'error')
end)


RegisterNetEvent('bnd_property:client:doorState', function(id, locked)
    if State.properties[id] then State.properties[id].locked = locked == true end
end)

RegisterNetEvent('bnd_property:client:update', function(data)
    State.properties = data or {}
    rebuildBlips()
end)

RegisterNetEvent('bnd_property:client:refresh', function()
    sync()
end)

RegisterNetEvent('bnd_property:client:ring', function(args)
    TriggerServerEvent('bnd_property:server:ring', args.id)
end)

local function openKeysMenu(id)
    local p = getProperty(id)
    if not p then return end
    exports['qb-input']:ShowInput({
        header = '집 열쇠 주기',
        submitText = '주기',
        inputs = {
            { text = '플레이어 서버 ID', name = 'serverid', type = 'number', isRequired = true }
        }
    }, function(values)
        if values and values.serverid then
            TriggerServerEvent('bnd_property:server:keyGive', id, tonumber(values.serverid))
        end
    end)
end

RegisterNetEvent('bnd_property:client:keys', function(args)
    openKeysMenu(args.id)
end)

RegisterNetEvent('bnd_property:client:sell', function(args)
    local id = args.id
    local p = getProperty(id)
    exports['qb-menu']:openMenu({
        { header = ('%s 판매'):format(p.label), isMenuHeader = true },
        { header = '판매 확정', txt = ('%s원을 돌려받아요.'):format(fmtWon(math.floor((p.price or 0) * Config.SellRate))), params = { event = 'bnd_property:client:confirmSell', args = { id = id } } },
        { header = '취소', params = { event = 'qb-menu:client:closeMenu' } },
    })
end)

RegisterNetEvent('bnd_property:client:confirmSell', function(args)
    TriggerServerEvent('bnd_property:server:sell', args.id)
end)

RegisterNetEvent('bnd_property:client:manageDecor', function(args)
    local mp = getProperty(args.id)
    if mp and mp.walkin and State.inside ~= args.id then
        return notify('집 안에 들어가서 꾸며요.', 'primary')
    end
    if State.inside == args.id then
        State.editMode = true
        notify('집 꾸미기 모드예요. 가까이 다가가 가구를 고르고, 배치 후 저장해요.', 'primary', 5000)
        return
    end
    TriggerServerEvent('bnd_property:server:enter', args.id)
    SetTimeout(1500, function()
        if State.inside == args.id then State.editMode = true end
    end)
end)

local function openFurnitureCatalog()
    local menu = { { header = '🪑 가구 카탈로그', isMenuHeader = true, txt = '가구를 선택하면 바로 배치할 수 있어요.' } }
    for key, item in pairs(Config.Furniture) do
        menu[#menu + 1] = {
            header = item.label,
            txt = item.model,
            params = { event = 'bnd_property:client:startPlace', args = { key = key } }
        }
    end
    menu[#menu + 1] = { header = '가구 선택 닫기', params = { event = 'qb-menu:client:closeMenu' } }
    exports['qb-menu']:openMenu(menu)
end

RegisterNetEvent('bnd_property:client:startPlace', function(args)
    if not State.inside or not State.editMode then return end
    local def = Config.Furniture[args.key]
    if not def then return end
    local ped = PlayerPedId()
    local origin = shellOrigin(getProperty(State.inside))
    local front = GetOffsetFromEntityInWorldCoords(ped, 0.0, 1.4, 0.0)
    local model = joaat(def.model)
    RequestModel(model)
    local tries = 0
    while not HasModelLoaded(model) and tries < 40 do Wait(50) tries = tries + 1 end
    if not HasModelLoaded(model) then return notify('이 가구 모델을 불러오지 못했어요.', 'error') end

    local ent = CreateObject(model, front.x, front.y, front.z, false, false, false)
    SetEntityAlpha(ent, 180, false)
    SetEntityCollision(ent, false, false)
    local heading = GetEntityHeading(ped)
    State.editing = { key = args.key, entity = ent, x = front.x - origin.x, y = front.y - origin.y, z = front.z - origin.z, h = heading }

    CreateThread(function()
        while State.editing and State.editing.entity == ent do
            DisableControlAction(0, 24, true)
            DisableControlAction(0, 25, true)
            local ed = State.editing
            local step = IsControlPressed(0, 21) and 0.06 or 0.025
            if IsControlPressed(0, 32) then ed.y = ed.y + step end
            if IsControlPressed(0, 33) then ed.y = ed.y - step end
            if IsControlPressed(0, 34) then ed.x = ed.x - step end
            if IsControlPressed(0, 35) then ed.x = ed.x + step end
            if IsControlPressed(0, 38) then ed.z = ed.z + step end
            if IsControlPressed(0, 44) then ed.z = ed.z - step end
            if IsControlPressed(0, 20) then ed.h = ed.h - 1.2 end
            if IsControlPressed(0, 73) then ed.h = ed.h + 1.2 end
            if IsControlJustPressed(0, 22) then
                SetEntityAlpha(ent, 255, false)
                SetEntityCollision(ent, true, true)
                FreezeEntityPosition(ent, true)
                table.insert(State.furniture, { key = ed.key, x = ed.x, y = ed.y, z = ed.z, h = ed.h })
                State.furnitureEntities[#State.furnitureEntities + 1] = ent
                State.editing = nil
                TriggerServerEvent('bnd_property:server:saveFurniture', State.inside, State.furniture)
            elseif IsControlJustPressed(0, 177) then
                DeleteEntity(ent)
                State.editing = nil
            end
            local p = vector3(origin.x + ed.x, origin.y + ed.y, origin.z + ed.z)
            SetEntityCoordsNoOffset(ent, p.x, p.y, p.z, false, false, false)
            SetEntityHeading(ent, ed.h)
            exports['bnd_label']:Text2D('집 꾸미기 · WASD 이동 · Q/E 높이 · Z/X 회전 · SPACE 배치 · BACKSPACE 취소', 0.5, 0.93, 0.34, 255, 255, 255, false)
            Wait(0)
        end
    end)
end)

RegisterCommand(Config.DecorateCommand, function()
    if State.inside then
        State.editMode = not State.editMode
        notify(State.editMode and '집 꾸미기 모드를 켰어요.' or '집 꾸미기 모드를 껐어요.', 'primary')
    end
end, false)

RegisterCommand(Config.PropertyCommand, function(_, args)
    openPropertyMdt(args and args[1] or nil)
end, false)

RegisterNetEvent('bnd_property:client:mapMenu', function(args)
    openPropertyMdt(args and args.id)
end)

RegisterCommand('propertypoint', function(_, args)
    local id, kind = args[1], args[2]
    if not id or (kind ~= 'entrance' and kind ~= 'garage') then
        return notify('/propertypoint 집ID entrance|garage 형식이에요.', 'primary')
    end
    if not Config.Properties[id] then return notify('없는 매물 ID예요.', 'error') end
    local p = GetEntityCoords(PlayerPedId())
    local h = GetEntityHeading(PlayerPedId())
    TriggerServerEvent('bnd_property:server:setPoint', id, kind, { x = p.x, y = p.y, z = p.z, w = h })
end, false)

RegisterCommand('propertyenable', function(_, args)
    local id, val = args[1], args[2]
    if not id or not Config.Properties[id] then return notify('/propertyenable 집ID on|off 형식이에요.', 'primary') end
    local enabled = tostring(val or ''):lower() == 'on'
    TriggerServerEvent('bnd_property:server:setEnabled', id, enabled)
end, false)

-- 현관 글자 · [E] 동작 (집 하나)
local function doorText(data, p)
    local lift = p and p.elevator
    if not data.owned then return lift and '[E] 엘리베이터 · 매물 보기' or '[E] 매물 보기' end
    if lift then
        if data.isOwner then return data.locked and '[E] 엘리베이터 (내 집) · [X] 문 잠금 해제' or '[E] 엘리베이터 (내 집) · [X] 문 잠그기' end
        if p.doors then return '[E] 엘리베이터 타기' end   -- 진짜 집 문이 막아 주니까 엘리베이터는 누구나
        return data.locked and '[E] 엘리베이터 · 문 잠김' or '[E] 엘리베이터 타기'
    end
    if data.isOwner then
        -- 집주인: E = 들어가기 (잠겨 있어도), X = 문 잠그기 · 풀기 (G 는 지도 키라서 X)
        return data.locked and '[E] 집 들어가기 · [X] 문 잠금 해제' or '[E] 집 들어가기 · [X] 문 잠그기'
    end
    return data.locked and '[E] 문 잠김' or '[E] 집 들어가기'
end

local function doorUse(id, data)
    if not data.owned then return openPropertyMdt(id) end
    TriggerServerEvent('bnd_property:server:doorAction', id, 'enter')
end

-- 한 건물에 집이 여러 채: 메뉴로 골라요
RegisterNetEvent('bnd_property:client:buildingPick', function(a)
    if type(a) ~= 'table' or not a.id then return end
    local data = State.properties[a.id]
    if not data then return end
    if a.act == 'lock' then TriggerServerEvent('bnd_property:server:doorAction', a.id, 'lock')
    else doorUse(a.id, data) end
end)

local function nearRealDoor()
    return GetResourceState('qb-doorlock') == 'started' and exports['qb-doorlock']:IsNearDoor() == true
end

local function openBuildingMenu(near)
    table.sort(near, function(x, y) return (x.p.label or x.id) < (y.p.label or y.id) end)
    local menu = { { header = near[1].p.elevator and '🛗 엘리베이터' or '🏢 이 건물의 집', isMenuHeader = true } }
    for _, n in ipairs(near) do
        local d, label = n.data, n.p.label or n.id
        menu[#menu + 1] = { header = label, disabled = d.owned and not d.isOwner and d.locked and not n.p.doors,
            params = { event = 'bnd_property:client:buildingPick', args = { id = n.id, act = 'use' } } }
        if d.isOwner then
            menu[#menu + 1] = { header = ('   ↳ %s'):format(d.locked and '문 잠금 해제' or '문 잠그기'), txt = label,
                params = { event = 'bnd_property:client:buildingPick', args = { id = n.id, act = 'lock' } } }
        end
    end
    exports['qb-menu']:openMenu(menu)
end

CreateThread(function()
    Wait(1500)
    sync()
    while true do
        local sleep = 750
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)

        if not State.inside or State.walkin then
            -- 가까운 입구 모으기: 한 건물에 집이 여러 채면(이클립스 타워 등) 글자 · [E] 가 겹쳐서 하나로 묶어요
            local near = {}
            for id, data in pairs(State.properties) do
                local p = getProperty(id)
                -- 스토리 집(walkin)은 팔린 뒤에는 [E] 가 없어요 (진짜 문으로)
                if p and p.enabled and not (p.walkin and data.owned) and not (p.walkin and nearRealDoor()) and #(pos - vector3(p.entrance.x, p.entrance.y, p.entrance.z)) <= Config.BuyDistance then
                    near[#near + 1] = { id = id, data = data, p = p }
                end
            end
            if #near == 1 then
                sleep = 0
                local id, data, p = near[1].id, near[1].data, near[1].p
                exports['bnd_label']:Text3D(vector3(p.entrance.x, p.entrance.y, p.entrance.z + 1.0), doorText(data, p), 0.36)
                if IsControlJustReleased(0, 38) then
                    doorUse(id, data)
                elseif data.isOwner and IsControlJustReleased(0, 73) then -- X
                    TriggerServerEvent('bnd_property:server:doorAction', id, 'lock')
                end
            elseif #near > 1 then
                sleep = 0
                local p = near[1].p
                exports['bnd_label']:Text3D(vector3(p.entrance.x, p.entrance.y, p.entrance.z + 1.0), (near[1].p.elevator and '[E] 엘리베이터 타기 (%d곳)' or '[E] 이 건물 집 고르기 (%d곳)'):format(#near), 0.36)
                if IsControlJustReleased(0, 38) then openBuildingMenu(near) end
            end
        end
        if State.inside then
            local p = getProperty(State.inside)
            if p then
                local origin = shellOrigin(p)
                local exit = State.exitOffset or { x = 1.5, y = -10.0, z = 0.0, h = 0.0 }
                local exitWorld = vector3(origin.x + (exit.x or 1.5), origin.y + (exit.y or -10.0), origin.z + (exit.z or 0.0))
                local exitDist = #(pos - exitWorld)
                -- 진짜 문 E 범위 안이면 문이 먼저 (엘리베이터 [E] 는 문에서 한 발 떨어지면 떠요)
                local doorNear = p.doors and GetResourceState('qb-doorlock') == 'started' and exports['qb-doorlock']:IsNearDoor()
                if exitDist <= Config.InteriorPromptDistance and not State.walkin and not p.walkin and not doorNear then   -- 걸어 들어가는 집은 진짜 문으로 나가요
                    sleep = 0
                    exports['bnd_label']:Text3D(exitWorld + vector3(0.0, 0.0, 1.0), p.elevator and '[E] 엘리베이터 (로비로)' or '[E] 집 나가기', 0.36)
                    if IsControlJustReleased(0, 38) then TriggerServerEvent('bnd_property:server:exit', State.inside) end
                end
                if State.editMode and not State.editing then
                    sleep = 0
                    local it = Config.Interiors[p.interior] or {}
                    local cat = it.type == 'ipl' and vector3(origin.x + 1.2, origin.y, origin.z + 1.0) or vector3(origin.x - 2.0, origin.y - 2.0, origin.z + 1.0)
                    exports['bnd_label']:Text3D(cat, '[E] 가구 카탈로그', 0.34)
                    if IsControlJustReleased(0, 38) then openFurnitureCatalog() end
                end
            end
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    unloadShell()
    clearBlips()
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    Wait(1000)
    sync()
end)

RegisterNetEvent('QBCore:Client:OnPlayerUnload', function()
    if State.inside then
        TriggerServerEvent('bnd_property:server:exit', State.inside)
    end
    clearBlips()
end)

-- 다른 모드용 (bnd_cook): 가구 목록 (cook = true 인 가구에서 요리)
exports('GetFurnitureDefs', function() return Config.Furniture end)

-- 관리자: 집 안 도착 자리(= 나가기 자리) 저장. ipl 내부만 (같은 내부를 쓰는 매물 모두 바뀌어요)
-- /propertyinside            : [E] 로 들어간 집
-- /propertyinside 매물이름   : 그 집 안에 걸어 들어와 있을 때 (팔리지 않은 집 · 문으로 들어온 경우)
RegisterNetEvent('bnd_property:client:insideAck', function() State.insideAck = true end)

RegisterCommand('propertyinside', function(_, args)
    local id = args[1] or State.inside
    if not id then return notify('집 안에서 써 주세요. (/propertyinside 매물이름 도 돼요)', 'error') end
    if not Config.Properties[id] then return notify('없는 매물 이름이에요.', 'error') end
    local p = GetEntityCoords(PlayerPedId())
    notify(('%s 도착 자리 저장 중…'):format(id), 'primary', 2000)
    State.insideAck = false
    TriggerServerEvent('bnd_property:server:setInside', id, { x = p.x, y = p.y, z = p.z, w = GetEntityHeading(PlayerPedId()) })
    SetTimeout(4000, function()
        if not State.insideAck then
            notify('서버가 대답하지 않아요. bnd_property 서버 쪽이 멈췄을 수 있어요 — 서버 콘솔의 빨간 오류를 확인해 주세요.', 'error', 10000)
        end
    end)
end, false)

-- 같은 집에 있는 사람이 가구를 저장하면 내 화면도 다시 그려요
RegisterNetEvent('bnd_property:client:furniture', function(id, list)
    if State.inside ~= id then return end
    for _, ent in ipairs(State.furnitureEntities or {}) do if DoesEntityExist(ent) then DeleteEntity(ent) end end
    State.furnitureEntities = {}
    State.furniture = type(list) == 'table' and list or {}
    spawnFurniture(shellOrigin(getProperty(id)))
end)

-- 본 세상 집(world): 문을 안 거치고 멀리 가면(죽음 · 순간이동) 집 안 상태를 정리해요
-- 접속했더니 집 안에 있으면(집 안에서 나갔다 들어옴) 나가기 글자를 보여 줘요
CreateThread(function()
    while true do
        local sleep = 1500
        local pos = GetEntityCoords(PlayerPedId())
        if State.inside then
            local p = getProperty(State.inside)
            local it = p and Config.Interiors[p.interior]
            if it and it.world and not State.walkin and #(pos - shellOrigin(p)) > 80.0 then
                local id = State.inside
                for _, ent in ipairs(State.furnitureEntities or {}) do if DoesEntityExist(ent) then DeleteEntity(ent) end end
                State.furnitureEntities, State.furniture, State.inside, State.editMode, State.editing = {}, {}, nil, false, nil
                TriggerServerEvent('bnd_property:server:left', id)
            end
        elseif LocalPlayer.state.isLoggedIn then
            for id, p in pairs(Config.Properties) do
                local it = Config.Interiors[p.interior]
                if p.enabled and not p.walkin and it and it.world and it.pos then
                    local spot = vector3(it.pos.x, it.pos.y, it.pos.z)
                    local d = #(pos - spot)
                    if d < 2.2 and #(pos - vector3(p.entrance.x, p.entrance.y, p.entrance.z)) > 6.0 then
                        sleep = 0
                        exports['bnd_label']:Text3D(spot + vector3(0.0, 0.0, 1.0), p.elevator and '[E] 엘리베이터 (로비로)' or '[E] 집 나가기', 0.36)
                        if IsControlJustReleased(0, 38) then
                            DoScreenFadeOut(300)
                            while not IsScreenFadedOut() do Wait(10) end
                            SetEntityCoords(PlayerPedId(), p.entrance.x, p.entrance.y, p.entrance.z, false, false, false, false)
                            SetEntityHeading(PlayerPedId(), p.entrance.w or 0.0)
                            Wait(200)
                            DoScreenFadeIn(400)
                        end
                        break
                    end
                end
            end
        end
        Wait(sleep)
    end
end)

-- 스토리 집(walkin): 진짜 문으로 걸어 들어가요. 집 근처(25m)에 오면 '집 안' → 가구 · 요리 · 꾸미기
local function walkinLeave()
    local id = State.inside
    for _, ent in ipairs(State.furnitureEntities or {}) do if DoesEntityExist(ent) then DeleteEntity(ent) end end
    State.furnitureEntities, State.furniture, State.inside, State.walkin, State.editMode, State.editing = {}, {}, nil, false, false, nil
    if id then TriggerServerEvent('bnd_property:server:walkin', id, false) end
end

CreateThread(function()
    while true do
        Wait(1000)
        local pos = GetEntityCoords(PlayerPedId())
        if State.walkin and State.inside then
            local p = getProperty(State.inside)
            if not p or #(pos - shellOrigin(p)) > 35.0 then walkinLeave() end
        elseif not State.inside and LocalPlayer.state.isLoggedIn then
            for id, p in pairs(Config.Properties) do
                local data = State.properties[id]
                if p.enabled and p.walkin and data and data.owned and #(pos - shellOrigin(p)) < 25.0 then
                    State.inside, State.walkin = id, true
                    State.furniture, State.furnitureEntities = {}, {}
                    TriggerServerEvent('bnd_property:server:walkin', id, true)
                    QBCore.Functions.TriggerCallback('bnd_property:server:walkinFurniture', function(list)
                        if State.inside ~= id or not State.walkin then return end
                        State.furniture = type(list) == 'table' and list or {}
                        spawnFurniture(shellOrigin(p))
                    end, id)
                    break
                end
            end
        end
    end
end)

--------------------------------------------------------------------------------
-- 관리자 세팅 메뉴  /housesetup  (타자 없이: 입구 · 엘리베이터 자리 · 진짜 문)
--------------------------------------------------------------------------------
local DOOR_FILE = 'sunnudo_houses'

local function camDirection()
    local r = GetGameplayCamRot(2)
    local x, z = math.rad(r.x), math.rad(r.z)
    local c = math.abs(math.cos(x))
    return vector3(-math.sin(z) * c, math.cos(z) * c, math.sin(x))
end

-- 문 고르기: 조준점이 가리키는 물체에 테두리 · [좌클릭] 이 문 · [우클릭] 취소
local function pickDoor(prompt)
    local picked, last = nil, 0
    exports['qb-core']:DrawText(prompt or '문을 바라보고 [좌클릭] 이 문으로 · [우클릭] 취소', 'left')
    while true do
        DisablePlayerFiring(PlayerId(), true)
        DisableControlAction(0, 24, true) DisableControlAction(0, 25, true)
        DisableControlAction(0, 140, true) DisableControlAction(0, 141, true) DisableControlAction(0, 142, true)
        local from = GetGameplayCamCoord()
        local to = from + camDirection() * 10.0
        local ray = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, to.x, to.y, to.z, 16, PlayerPedId(), 0)
        local _, hit, _, _, ent = GetShapeTestResult(ray)
        local target = (hit == 1 and ent and ent ~= 0 and GetEntityType(ent) == 3) and ent or 0
        if target ~= last then
            if last ~= 0 and DoesEntityExist(last) then SetEntityDrawOutline(last, false) end
            if target ~= 0 then SetEntityDrawOutline(target, true) SetEntityDrawOutlineColor(61, 220, 132, 255) end
            last = target
        end
        if IsDisabledControlJustReleased(0, 24) and target ~= 0 then picked = target break end
        if IsDisabledControlJustReleased(0, 25) or IsControlJustReleased(0, 177) then break end
        Wait(0)
    end
    if last ~= 0 and DoesEntityExist(last) then SetEntityDrawOutline(last, false) end
    exports['qb-core']:HideText()
    return picked
end

local function registerDoor(propertyId, doorName, exists, double)
    local ent, ent2
    if double then
        ent = pickDoor('양문 [1/2] 왼쪽(첫 번째) 문을 바라보고 [좌클릭] · [우클릭] 취소')
        if ent then
            Wait(300)
            ent2 = pickDoor('양문 [2/2] 오른쪽(두 번째) 문을 바라보고 [좌클릭] · [우클릭] 취소')
            if ent2 == ent then ent2 = nil notify('같은 문을 두 번 골랐어요.', 'error') end
        end
        if not ent or not ent2 then return notify('문 등록을 취소했어요.', 'primary') end
    else
        ent = pickDoor()
        if not ent then return notify('문 등록을 취소했어요.', 'primary') end
    end
    local name = doorName:gsub('^' .. DOOR_FILE .. '%-', '')
    if exists then
        TriggerServerEvent('qb-doorlock:server:deleteDoor', doorName)
        Wait(700)
    end
    local data = {
        configfile = DOOR_FILE, dooridentifier = name,
        locked = true, pickable = false, cantunlock = false, hidelabel = false,
        distance = 2.5, doortype = double and 'double' or 'door',
    }
    if double then
        data.model = { GetEntityModel(ent), GetEntityModel(ent2) }
        data.heading = { GetEntityHeading(ent), GetEntityHeading(ent2) }
        data.coords = { GetEntityCoords(ent), GetEntityCoords(ent2) }
    else
        data.distance = 2.0
        data.model, data.heading, data.coords = GetEntityModel(ent), GetEntityHeading(ent), GetEntityCoords(ent)
    end
    TriggerServerEvent('qb-doorlock:server:saveNewDoor', data, double == true)
    TriggerServerEvent('bnd_property:server:doorsChanged', propertyId)
    notify(('문 %s 등록했어요. 열쇠는 곧 집주인에게 가요.'):format(name), 'success', 6000)
    SetTimeout(1200, function() TriggerEvent('bnd_property:client:setupProperty', { id = propertyId }) end)
end

RegisterNetEvent('bnd_property:client:setupDoor', function(args)
    if args.action == 'register' then
        registerDoor(args.property, args.door, args.exists, args.double)
    elseif args.action == 'delete' then
        TriggerServerEvent('qb-doorlock:server:deleteDoor', args.door)
        TriggerServerEvent('bnd_property:server:doorsChanged', args.property)
        SetTimeout(1200, function() TriggerEvent('bnd_property:client:setupProperty', { id = args.property }) end)
    elseif args.action == 'menu' then
        exports['qb-menu']:openMenu({
            { header = args.door, txt = '이미 등록된 문이에요', isMenuHeader = true },
            { header = '다시 고르기', txt = args.double and '양문: 두 문을 차례로 좌클릭' or '다른 문(또는 같은 문)을 바라보고 좌클릭', params = { event = 'bnd_property:client:setupDoor', args = { action = 'register', property = args.property, door = args.door, exists = true, double = args.double } } },
            { header = '등록 지우기', txt = '이 문을 문 시스템에서 빼요', params = { event = 'bnd_property:client:setupDoor', args = { action = 'delete', property = args.property, door = args.door } } },
            { header = '← 뒤로', params = { event = 'bnd_property:client:setupProperty', args = { id = args.property } } },
        })
    end
end)

RegisterNetEvent('bnd_property:client:setupHere', function(args)
    if args.what == 'entrance' then
        ExecuteCommand(('propertypoint %s entrance'):format(args.id))
    elseif args.what == 'inside' then
        ExecuteCommand(('propertyinside %s'):format(args.id))
    elseif args.what == 'go' then
        ExecuteCommand(('propertygo %s'):format(args.id))
        return
    end
    SetTimeout(800, function() TriggerEvent('bnd_property:client:setupProperty', { id = args.id }) end)
end)


RegisterNetEvent('bnd_property:client:setupProperty', function(args)
    QBCore.Functions.TriggerCallback('bnd_property:server:setupList', function(list)
        if not list then return notify('관리자만 쓸 수 있어요.', 'error') end
        local row
        for _, r in ipairs(list) do if r.id == args.id then row = r end end
        if not row then return end
        local menu = {
            { header = row.label, txt = row.id .. (row.owned and ' · 팔린 집' or ' · 안 팔린 집'), isMenuHeader = true },
            { header = '입구를 지금 자리로', txt = row.elevator and '건물 1층 로비 문 앞에 서서 눌러요' or '현관 앞에 서서 눌러요', params = { event = 'bnd_property:client:setupHere', args = { what = 'entrance', id = row.id } } },
        }
        if not row.walkin then
            menu[#menu + 1] = { header = row.elevator and '엘리베이터 도착 자리를 지금 자리로' or '집 안 도착 자리를 지금 자리로', txt = row.elevator and '복도의 가짜 엘리베이터 앞에 서서 눌러요' or '집 안 현관 쪽에 서서 눌러요', params = { event = 'bnd_property:client:setupHere', args = { what = 'inside', id = row.id } } }
            menu[#menu + 1] = { header = '이 집 안으로 이동', txt = '세팅하러 들어가기', params = { event = 'bnd_property:client:setupHere', args = { what = 'go', id = row.id } } }
        end
        for _, d in ipairs(row.doors) do
            local short = d.id:gsub('^' .. DOOR_FILE .. '%-', '')
            if d.exists then
                menu[#menu + 1] = { header = '✓ 문: ' .. short .. (d.double and ' (양문)' or ''), txt = '등록됨 · 눌러서 다시 고르기 / 지우기', params = { event = 'bnd_property:client:setupDoor', args = { action = 'menu', property = row.id, door = d.id, double = d.double } } }
            else
                menu[#menu + 1] = { header = '✗ 문: ' .. short .. (d.double and ' (양문)' or ''), txt = d.double and '아직 없어요 · 두 문을 차례로 좌클릭' or '아직 없어요 · 눌러서 문을 바라보고 좌클릭', params = { event = 'bnd_property:client:setupDoor', args = { action = 'register', property = row.id, door = d.id, exists = false, double = d.double } } }
            end
        end
        menu[#menu + 1] = { header = '← 집 목록', params = { event = 'bnd_property:client:setupMain' } }
        exports['qb-menu']:openMenu(menu)
    end)
end)

RegisterNetEvent('bnd_property:client:setupMain', function()
    QBCore.Functions.TriggerCallback('bnd_property:server:setupList', function(list)
        if not list then return notify('관리자만 쓸 수 있어요.', 'error') end
        local menu = { { header = '집 세팅', txt = '집을 골라 입구 · 도착 자리 · 문을 정해요', isMenuHeader = true } }
        local total = 0
        for _, r in ipairs(list) do for _, d in ipairs(r.doors) do if d.exists then total = total + 1 end end end
        for _, r in ipairs(list) do
            local done, total = 0, #r.doors
            for _, d in ipairs(r.doors) do if d.exists then done = done + 1 end end
            local kind = r.walkin and '걸어 들어가는 집' or (r.elevator and '아파트' or '스틸트 하우스')
            menu[#menu + 1] = {
                header = (total > 0 and (done == total and '✓ ' or '✗ ') or '') .. r.label,
                txt = kind .. (total > 0 and (' · 문 %d/%d'):format(done, total) or ''),
                params = { event = 'bnd_property:client:setupProperty', args = { id = r.id } },
            }
        end
        menu[#menu + 1] = { header = '🗑 집 문 전부 지우기', txt = ('등록된 집 문 %d개 (%s)'):format(total, DOOR_FILE), params = { event = 'bnd_property:client:setupWipe' } }
        exports['qb-menu']:openMenu(menu)
    end)
end)

RegisterNetEvent('bnd_property:client:setupWipe', function(args)
    if args and args.confirm then
        TriggerServerEvent('qb-doorlock:server:deleteDoorsInFile', DOOR_FILE)
        for id in pairs(Config.Properties) do TriggerServerEvent('bnd_property:server:doorsChanged', id) end
        SetTimeout(1500, function() TriggerEvent('bnd_property:client:setupMain') end)
        return
    end
    exports['qb-menu']:openMenu({
        { header = '집 문을 전부 지울까요?', txt = DOOR_FILE .. ' 의 문이 모두 없어져요. 되돌릴 수 없어요.', isMenuHeader = true },
        { header = '네, 전부 지워요', params = { event = 'bnd_property:client:setupWipe', args = { confirm = true } } },
        { header = '← 아니요', params = { event = 'bnd_property:client:setupMain' } },
    })
end)

RegisterCommand('housesetup', function() TriggerEvent('bnd_property:client:setupMain') end, false)


--------------------------------------------------------------------------------
-- MDT 내 집 › 차 꺼내기: 입구에서 가까운 도로 자리 중 사람 · 차가 없는 곳에 꺼내요 (qb-garages 로 꺼내서 튜닝 · 열쇠 · 상태 그대로)
--------------------------------------------------------------------------------
local function clearSpot(pos)
    if IsAnyVehicleNearPoint(pos.x, pos.y, pos.z, 3.5) then return false end
    for _, pl in ipairs(GetActivePlayers()) do
        if #(GetEntityCoords(GetPlayerPed(pl)) - pos) < 6.0 then return false end
    end
    return true
end

local function roadSpot(e)
    for n = 1, 20 do
        local found, pos, heading = GetNthClosestVehicleNodeWithHeading(e.x, e.y, e.z, n, 1, 3.0, 2.5)
        if not found then break end
        if #(pos - vector3(e.x, e.y, e.z)) > 80.0 then break end   -- 너무 먼 도로는 '집 앞' 이 아니에요
        if clearSpot(pos) then return vector4(pos.x, pos.y, pos.z + 0.5, heading) end
    end
end

RegisterNetEvent('bnd_property:client:takeCar', function(d)
    local spot = roadSpot(d.entrance)
    if not spot then return notify('집 앞 도로에 빈자리가 없어요. 잠시 후 다시 해 주세요.', 'error') end
    QBCore.Functions.TriggerCallback('qb-garages:server:IsSpawnOk', function(okSpawn)
        if not okSpawn then return notify('이미 밖에 나와 있는 차예요.', 'error') end
        QBCore.Functions.TriggerCallback('qb-garages:server:spawnvehicle', function(netId, props, plate)
            if not netId then return notify('차를 꺼내지 못했어요.', 'error') end
            local t = GetGameTimer() + 5000
            while not NetworkDoesNetworkIdExist(netId) and GetGameTimer() < t do Wait(10) end
            local veh = NetworkGetEntityFromNetworkId(netId)
            if not veh or veh == 0 then return notify('차를 꺼내지 못했어요.', 'error') end
            SetVehicleNumberPlateText(veh, plate)
            QBCore.Functions.SetVehicleProperties(veh, props or {})
            SetVehicleEngineHealth(veh, d.engine + 0.0)
            SetVehicleBodyHealth(veh, d.body + 0.0)
            pcall(function() exports['bnd_fuel']:SetFuel(veh, d.fuel) end)
            SetVehicleOnGroundProperly(veh)
            TriggerServerEvent('qb-garages:server:updateVehicleState', 0, plate)
            TriggerEvent('vehiclekeys:client:SetOwner', plate)
            SetNewWaypoint(spot.x, spot.y)
            notify(('%s 차를 집 앞 도로에 꺼냈어요. (지도에 표시)'):format(plate), 'success')
        end, d.plate, nil, spot, true)
    end, d.plate, 'public')
end)

-- MDT 내 집 › 차 넣기: 집 앞에 세운 내 빈 차 (가장 가까운 것) → 모양 · 기름 · 상태를 같이 보내요
RegisterNetEvent('bnd_property:client:parkCar', function(plates, e)
    local mine = {}
    for _, p in ipairs(plates or {}) do mine[p] = true end
    local at, best, bd = vector3(e.x, e.y, e.z), nil, Config.ParkCarRange
    for _, v in ipairs(GetGamePool('CVehicle')) do
        local plate = (GetVehicleNumberPlateText(v) or ''):gsub('^%s+', ''):gsub('%s+$', '')
        local d = #(GetEntityCoords(v) - at)
        if mine[plate] and d <= bd and NetworkGetEntityIsNetworked(v) then best, bd = v, d end
    end
    if not best then return notify(('집 앞(%dm 안)에 내 차가 없어요.'):format(math.floor(Config.ParkCarRange)), 'error') end
    local fuel = GetVehicleFuelLevel(best)
    pcall(function() fuel = exports['bnd_fuel']:GetFuel(best) end)
    TriggerServerEvent('bnd_property:server:parkCar', NetworkGetNetworkIdFromEntity(best), QBCore.Functions.GetVehicleProperties(best), fuel,
        GetVehicleEngineHealth(best), GetVehicleBodyHealth(best))
end)
