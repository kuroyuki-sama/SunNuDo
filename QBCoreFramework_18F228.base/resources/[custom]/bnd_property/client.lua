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
    local slot = tonumber(property.slot) or 1
    local perRow = 8
    local col = (slot - 1) % perRow
    local row = math.floor((slot - 1) / perRow)
    return vector3(Config.ShellOrigin.x + col * Config.ShellSpacing, Config.ShellOrigin.y + row * Config.ShellSpacing, Config.ShellOrigin.z)
end

local function clearBlips()
    for _, b in pairs(State.blips) do
        if DoesBlipExist(b) then RemoveBlip(b) end
    end
    State.blips = {}
end

local function rebuildBlips()
    clearBlips()
    for id, data in pairs(State.properties) do
        local p = getProperty(id)
        if p and p.enabled then
            local show = data.owned and data.isOwner
            if not data.owned then show = true end
            if show then
                local b = AddBlipForCoord(p.entrance.x, p.entrance.y, p.entrance.z)
                SetBlipSprite(b, Config.Blip.sprite)
                SetBlipDisplay(b, 4)
                SetBlipScale(b, Config.Blip.scale)
                SetBlipColour(b, data.owned and 5 or Config.Blip.colour)
                SetBlipAsShortRange(true)
                BeginTextCommandSetBlipName('STRING')
                AddTextComponentString(data.owned and '내 집' or '선누도 부동산')
                EndTextCommandSetBlipName(b)
                State.blips[#State.blips + 1] = b
            end
        end
    end
end

local function sync(cb)
    QBCore.Functions.TriggerCallback('bnd_property:server:list', function(data)
        State.properties = data or {}
        rebuildBlips()
        if cb then cb() end
    end)
end

local function closeMenu()
    ExecuteCommand('close')
end

local function openPropertyMenu(id)
    local p = getProperty(id)
    local data = State.properties[id]
    if not p or not data then return end

    local menu = {
        { header = p.label, isMenuHeader = true, txt = ('%s · %s'):format(p.district, fmtWon(p.price)) },
    }

    if not data.owned then
        menu[#menu + 1] = {
            header = '🏠 집 둘러보기',
            txt = '구매 전에 내부를 실제로 둘러봐요.',
            params = { event = 'bnd_property:client:preview', args = { id = id } }
        }
        menu[#menu + 1] = {
            header = '💰 구매하기',
            txt = fmtWon(p.price),
            params = { event = 'bnd_property:client:buy', args = { id = id } }
        }
    elseif data.isOwner or data.hasKey then
        menu[#menu + 1] = {
            header = '🚪 집 들어가기',
            params = { event = 'bnd_property:client:enterRequest', args = { id = id } }
        }
        if data.isOwner then
            menu[#menu + 1] = {
                header = '🪑 집 꾸미기',
                txt = '집 안에서 가구를 배치하고 저장해요.',
                params = { event = 'bnd_property:client:manageDecor', args = { id = id } }
            }
            menu[#menu + 1] = {
                header = '🔑 열쇠 관리',
                params = { event = 'bnd_property:client:keys', args = { id = id } }
            }
            menu[#menu + 1] = {
                header = '💵 집 판매하기',
                txt = ('판매 시 %s원을 받아요.'):format(fmtWon(math.floor((p.price or 0) * Config.SellRate))),
                params = { event = 'bnd_property:client:sell', args = { id = id } }
            }
        end
    else
        menu[#menu + 1] = {
            header = '🔔 초인종',
            txt = '집주인에게 방문 알림을 보내요.',
            params = { event = 'bnd_property:client:ring', args = { id = id } }
        }
    end

    menu[#menu + 1] = { header = '닫기', params = { event = 'qb-menu:client:closeMenu' } }
    exports['qb-menu']:openMenu(menu)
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

RegisterNetEvent('bnd_property:client:preview', function(args)
    TriggerServerEvent('bnd_property:server:preview', args.id)
end)

RegisterNetEvent('bnd_property:client:enterRequest', function(args)
    TriggerServerEvent('bnd_property:server:enter', args.id)
end)

local function loadShell(id, furniture)
    local property = getProperty(id)
    if not property then return false end
    local origin = shellOrigin(property)
    local interior = Config.Interiors[property.interior]
    if not interior then return false end
    if GetResourceState('qb-interior') ~= 'started' then return false end

    DoScreenFadeOut(400)
    while not IsScreenFadedOut() do Wait(10) end

    local ok, shell = pcall(function()
        return exports['qb-interior'][interior.exportName](origin)
    end)
    if not ok or type(shell) ~= 'table' then
        DoScreenFadeIn(400)
        return false
    end

    State.shell = shell
    State.exitOffset = shell[2] and shell[2].exit or { x = 1.5, y = -10.0, z = 0.0, h = 0.0 }
    State.inside = id
    State.furniture = furniture or {}
    State.furnitureEntities = {}

    for _, item in ipairs(State.furniture) do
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
    local ok = loadShell(id, furniture)
    if not ok then
        State.inside = nil
        notify('집 내부를 불러오지 못했어요.', 'error')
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

RegisterCommand(Config.PropertyCommand, function()
    sync(function()
        local menu = { { header = '🏠 선누도 부동산', isMenuHeader = true, txt = '1인 1채 · 실제 맵 외관 · 개인 인테리어' } }
        for id, data in pairs(State.properties) do
            local p = getProperty(id)
            if p and p.enabled then
                menu[#menu + 1] = {
                    header = (data.owned and (data.isOwner and '🏠 내 집 · ' or '🔑 열쇠 · ') or '🏷 매물 · ') .. p.label,
                    txt = ('%s · %s'):format(p.district, fmtWon(p.price)),
                    params = { event = 'bnd_property:client:mapMenu', args = { id = id } }
                }
            end
        end
        menu[#menu + 1] = { header = '닫기', params = { event = 'qb-menu:client:closeMenu' } }
        exports['qb-menu']:openMenu(menu)
    end)
end, false)

RegisterNetEvent('bnd_property:client:mapMenu', function(args)
    openPropertyMenu(args.id)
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

CreateThread(function()
    Wait(1500)
    sync()
    while true do
        local sleep = 750
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)

        if not State.inside then
            for id, data in pairs(State.properties) do
                local p = getProperty(id)
                if p and p.enabled then
                    local dist = #(pos - vector3(p.entrance.x, p.entrance.y, p.entrance.z))
                    if dist <= Config.BuyDistance then
                        sleep = 0
                        local text = data.owned and (data.isOwner and '[E] 내 집 관리' or (data.hasKey and '[E] 집 들어가기' or '[E] 초인종')) or ('[E] 매물 보기 · %s'):format(fmtWon(p.price))
                        exports['bnd_label']:Text3D(vector3(p.entrance.x, p.entrance.y, p.entrance.z + 1.0), text, 0.36)
                        if IsControlJustReleased(0, 38) then openPropertyMenu(id) end
                    end
                end
            end
        else
            local p = getProperty(State.inside)
            if p then
                local origin = shellOrigin(p)
                local exit = State.exitOffset or { x = 1.5, y = -10.0, z = 0.0, h = 0.0 }
                local exitWorld = vector3(origin.x + (exit.x or 1.5), origin.y + (exit.y or -10.0), origin.z + (exit.z or 0.0))
                local exitDist = #(pos - exitWorld)
                if exitDist <= Config.InteriorPromptDistance then
                    sleep = 0
                    exports['bnd_label']:Text3D(exitWorld + vector3(0.0, 0.0, 1.0), '[E] 집 나가기', 0.36)
                    if IsControlJustReleased(0, 38) then TriggerServerEvent('bnd_property:server:exit', State.inside) end
                end
                if State.editMode and not State.editing then
                    sleep = 0
                    exports['bnd_label']:Text3D(vector3(origin.x - 2.0, origin.y - 2.0, origin.z + 1.0), '[E] 가구 카탈로그', 0.34)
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
