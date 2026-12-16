local QBCore = exports['qb-core']:GetCoreObject({ 'Functions' })
local sharedVehicles = exports['qb-core']:GetShared('Vehicles')
local OutsideVehicles = {}

--------------------------------------------------------------------------------
-- 선누도: 원격 주차 (꺼내 둔 내 차를 이 공영 주차장으로 불러 넣기, 거리 비례 요금)
--------------------------------------------------------------------------------
local function sndTrim(p) return (tostring(p or ''):gsub('^%s+', ''):gsub('%s+$', '')) end

-- 번호판으로 세상에 있는 차 찾기 (꺼낼 때 기록한 것 → 없으면 모든 차에서)
local function sndFindVehicle(plate)
    local o = OutsideVehicles[plate]
    if o and o.entity and DoesEntityExist(o.entity) then return o.entity end
    for _, veh in ipairs(GetAllVehicles()) do
        if DoesEntityExist(veh) and sndTrim(GetVehicleNumberPlateText(veh)) == plate then return veh end
    end
    return nil
end

local function sndGaragePos(id)
    local g = Config.Garages[id]
    local p = g and (g.takeVehicle or (g.spawnPoint and g.spawnPoint[1]))
    if not p then return nil end
    return vector3(p.x, p.y, p.z)
end

-- 차량 가치 (차 값 + 튜닝 · bnd_tuning) · 없으면 nil
local function sndValue(plate)
    if GetResourceState('bnd_tuning') ~= 'started' then return nil end
    local ok, v = pcall(function() return exports.bnd_tuning:VehicleValue(plate) end)
    return ok and v or nil
end

-- 요금: 기본 + km 당 요금 + 차량 가치 × ValueRate (최대 = Max + 가치 × MaxValueRate). 차를 못 찾으면 거리 요금 없이
local function sndQuote(plate, garageId, value)
    local cfg = Config.SndRemotePark
    local veh = sndFindVehicle(plate)
    local at = sndGaragePos(garageId)
    local total = (value or sndValue(plate) or {}).total or 0
    local km = (veh and at) and #(GetEntityCoords(veh) - at) / 1000.0 or nil
    local raw = cfg.Base + (km or 0) * cfg.PerKm + total * (cfg.ValueRate or 0)
    local fee = math.floor(math.min(cfg.Max + total * (cfg.MaxValueRate or 0), raw) / 100 + 0.5) * 100
    return fee, km, veh
end

-- Handler

AddEventHandler('onResourceStart', function(resource)
    if resource == GetCurrentResourceName() then
        Wait(100)
        if Config['AutoRespawn'] then
            MySQL.update('UPDATE player_vehicles SET state = 1 WHERE state = 0', {})
        else
            MySQL.update('UPDATE player_vehicles SET depotprice = 500 WHERE state = 0', {})
        end
    end
end)

-- Functions

local vehicleClasses = {
    compacts = 0,
    sedans = 1,
    suvs = 2,
    coupes = 3,
    muscle = 4,
    sportsclassics = 5,
    sports = 6,
    super = 7,
    motorcycles = 8,
    offroad = 9,
    industrial = 10,
    utility = 11,
    vans = 12,
    cycles = 13,
    boats = 14,
    helicopters = 15,
    planes = 16,
    service = 17,
    emergency = 18,
    military = 19,
    commercial = 20,
    trains = 21,
    openwheel = 22,
}

local function arrayToSet(array)
    local set = {}
    for _, item in ipairs(array) do
        set[item] = true
    end
    return set
end

local function filterVehiclesByCategory(vehicles, category)
    local filtered = {}
    local categorySet = arrayToSet(category)

    for _, vehicle in pairs(vehicles) do
        local vehicleData = sharedVehicles[vehicle.vehicle]
        local vehicleCategoryString = vehicleData and vehicleData.category or 'compacts'
        local vehicleCategoryNumber = vehicleClasses[vehicleCategoryString]

        if vehicleCategoryNumber and categorySet[vehicleCategoryNumber] then
            filtered[#filtered + 1] = vehicle
        end
    end

    return filtered
end

-- Callbacks

QBCore.Functions.CreateCallback('qb-garages:server:getHouseGarage', function(_, cb, house)
    local houseInfo = MySQL.single.await('SELECT * FROM houselocations WHERE name = ?', { house })
    cb(houseInfo)
end)

QBCore.Functions.CreateCallback('qb-garages:server:GetGarageVehicles', function(source, cb, garage, type, category)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then return end
    local citizenId = Player.PlayerData.citizenid

    local vehicles

    if type == 'depot' then
        vehicles = MySQL.rawExecute.await('SELECT * FROM player_vehicles WHERE citizenid = ? AND depotprice > 0', { citizenId })
    elseif type == 'public' and Config.SndSharedPublic then
        -- 선누도: 공영 주차장끼리는 공유 (어느 공영 주차장에서든 내 차를 꺼내요 · 직업 · 갱 · 집 차고 차는 빼고)
        local ids = {}
        for id, g in pairs(Config.Garages) do if g.type == 'public' then ids[#ids + 1] = id end end
        vehicles = MySQL.rawExecute.await('SELECT * FROM player_vehicles WHERE citizenid = ? AND garage IN (' .. string.rep('?', #ids, ',') .. ')', { citizenId, table.unpack(ids) })
    elseif Config.SharedGarages then
        vehicles = MySQL.rawExecute.await('SELECT * FROM player_vehicles WHERE citizenid = ?', { citizenId })
    else
        vehicles = MySQL.rawExecute.await('SELECT * FROM player_vehicles WHERE citizenid = ? AND garage = ?', { citizenId, garage })
    end
    if #vehicles == 0 then
        cb(nil)
        return
    end
    -- 선누도: 차량 가치 (차 값 + 튜닝) · 꺼내 둔 차에 원격 주차 요금 붙이기
    for _, v in ipairs(vehicles) do
        local val = sndValue(v.plate)
        if val then v.sndValue, v.sndTuning = val.total, val.tuning end
        if type == 'public' and Config.SndRemotePark and Config.SndRemotePark.Enabled and v.state == 0 and (tonumber(v.depotprice) or 0) == 0 then
            local fee, km = sndQuote(v.plate, garage, val)
            v.remoteFee = fee
            v.remoteKm = km and (math.floor(km * 10 + 0.5) / 10) or nil
        end
    end
    if Config.ClassSystem then
        local filteredVehicles = filterVehiclesByCategory(vehicles, category)
        cb(filteredVehicles)
    else
        cb(vehicles)
    end
end)

-- Backwards Compat
local vehicleTypes = { -- https://docs.fivem.net/natives/?_0xA273060E
    motorcycles = 'bike',
    boats = 'boat',
    helicopters = 'heli',
    planes = 'plane',
    submarines = 'submarine',
    trailer = 'trailer',
    train = 'train'
}

local function GetVehicleTypeByModel(model)
    local vehicleData = sharedVehicles[model]
    if not vehicleData then return 'automobile' end
    local category = vehicleData.category
    local vehicleType = vehicleTypes[category]
    return vehicleType or 'automobile'
end
-- Backwards Compat

-- Spawns a vehicle and returns its network ID and properties.
QBCore.Functions.CreateCallback('qb-garages:server:spawnvehicle', function(source, cb, plate, _, coords)
    local Player = exports['qb-core']:GetPlayer(source)
    if not Player then
        cb(nil, nil, nil)
        return
    end
    local ownedVehicle = MySQL.single.await('SELECT vehicle, mods FROM player_vehicles WHERE plate = ? AND citizenid = ? LIMIT 1', { plate, Player.PlayerData.citizenid })
    if not ownedVehicle then
        cb(nil, nil, nil)
        return
    end
    local vehType = sharedVehicles[ownedVehicle.vehicle] and sharedVehicles[ownedVehicle.vehicle].type or GetVehicleTypeByModel(ownedVehicle.vehicle)
    local hash = type(ownedVehicle.vehicle) == 'number' and ownedVehicle.vehicle or type(ownedVehicle.vehicle) == 'string' and GetHashKey(ownedVehicle.vehicle) or nil
    if not hash then
        cb(nil, nil, nil)
        return
    end
    local veh = CreateVehicleServerSetter(hash, vehType, coords.x, coords.y, coords.z, coords.w)
    local netId = NetworkGetNetworkIdFromEntity(veh)
    SetVehicleNumberPlateText(veh, plate)
    local vehProps = {}
    if ownedVehicle.mods then vehProps = json.decode(ownedVehicle.mods) end
    OutsideVehicles[plate] = { netID = netId, entity = veh }
    cb(netId, vehProps, plate)
end)

-- Checks if a vehicle can be spawned based on its type and location.
QBCore.Functions.CreateCallback('qb-garages:server:IsSpawnOk', function(_, cb, plate, type)
    if OutsideVehicles[plate] and DoesEntityExist(OutsideVehicles[plate].entity) then
        cb(false)
        return
    end
    cb(true)
end)

QBCore.Functions.CreateCallback('qb-garages:server:canDeposit', function(source, cb, plate, type, garage, state)
    local Player = exports['qb-core']:GetPlayer(source)
    local isOwned = MySQL.scalar.await('SELECT citizenid FROM player_vehicles WHERE plate = ? LIMIT 1', { plate })
    if isOwned ~= Player.PlayerData.citizenid then
        cb(false)
        return
    end
    if type == 'house' and not exports['qb-houses']:hasKey(Player.PlayerData.license, Player.PlayerData.citizenid, Config.Garages[garage].houseName) then
        cb(false)
        return
    end
    if state == 1 then
        MySQL.update('UPDATE player_vehicles SET state = ?, garage = ? WHERE plate = ?', { state, garage, plate })
        cb(true)
    else
        cb(false)
    end
end)

-- Events

RegisterNetEvent('qb-garages:server:updateVehicleStats', function(plate, fuel, engine, body)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    MySQL.update('UPDATE player_vehicles SET fuel = ?, engine = ?, body = ? WHERE plate = ? AND citizenid = ?', { fuel, engine, body, plate, Player.PlayerData.citizenid })
end)

-- 선누도: 넣을 때 겉모습 저장 (튜닝 · 유리 · 문 · 타이어 · 먼지 · 찌그러진 곳) - 내 차만
RegisterNetEvent('qb-garages:server:saveLook', function(plate, props)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player or type(plate) ~= 'string' or type(props) ~= 'table' then return end
    if props.plate and props.plate ~= plate then return end
    local ok, txt = pcall(json.encode, props)
    if not ok or not txt or #txt > 60000 then return end
    MySQL.update('UPDATE player_vehicles SET mods = ? WHERE plate = ? AND citizenid = ?', { txt, plate, Player.PlayerData.citizenid })
end)

RegisterNetEvent('qb-garages:server:updateVehicleState', function(state, plate)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    MySQL.update('UPDATE player_vehicles SET state = ?, depotprice = ? WHERE plate = ? AND citizenid = ?', { state, 0, plate, Player.PlayerData.citizenid })
end)

RegisterNetEvent('qb-garages:server:UpdateOutsideVehicle', function(plate, vehicleNetID)
    OutsideVehicles[plate] = {
        netID = vehicleNetID,
        entity = NetworkGetEntityFromNetworkId(vehicleNetID)
    }
end)

RegisterNetEvent('qb-garages:server:trackVehicle', function(plate)
    local src = source
    local vehicleData = OutsideVehicles[plate]
    if vehicleData and DoesEntityExist(vehicleData.entity) then
        TriggerClientEvent('qb-garages:client:trackVehicle', src, GetEntityCoords(vehicleData.entity))
        TriggerClientEvent('QBCore:Notify', src, Lang:t('success.vehicle_tracked'), 'success')
    else
        TriggerClientEvent('QBCore:Notify', src, Lang:t('error.vehicle_not_tracked'), 'error')
    end
end)

RegisterNetEvent('qb-garages:server:PayDepotPrice', function(data)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    local cashBalance = Player.PlayerData.money['cash']
    local bankBalance = Player.PlayerData.money['bank']
    MySQL.scalar('SELECT depotprice FROM player_vehicles WHERE plate = ?', { data.plate }, function(result)
        if result then
            local depotPrice = result

            if cashBalance >= depotPrice then
                Player.RemoveMoney('cash', depotPrice, 'paid-depot')
                TriggerClientEvent('qb-garages:client:takeOutGarage', src, data)
            elseif bankBalance >= depotPrice then
                Player.RemoveMoney('bank', depotPrice, 'paid-depot')
                TriggerClientEvent('qb-garages:client:takeOutGarage', src, data)
            else
                TriggerClientEvent('QBCore:Notify', src, Lang:t('error.not_enough'), 'error')
            end
        end
    end)
end)

-- House Garages

RegisterNetEvent('qb-garages:server:syncGarage', function(updatedGarages)
    Config.Garages = updatedGarages
end)

--Call from qb-phone

QBCore.Functions.CreateCallback('qb-garages:server:GetPlayerVehicles', function(source, cb)
    local Player = exports['qb-core']:GetPlayer(source)
    local Vehicles = {}

    MySQL.rawExecute('SELECT * FROM player_vehicles WHERE citizenid = ?', { Player.PlayerData.citizenid }, function(result)
        if result[1] then
            for _, v in pairs(result) do
                local VehicleData = sharedVehicles[v.vehicle]

                local VehicleGarage = Lang:t('error.no_garage')
                if v.garage ~= nil then
                    if Config.Garages[v.garage] ~= nil then
                        VehicleGarage = Config.Garages[v.garage].label
                    else
                        VehicleGarage = Lang:t('info.house')
                    end
                end

                local stateTranslation
                if v.state == 0 then
                    stateTranslation = Lang:t('status.out')
                elseif v.state == 1 then
                    stateTranslation = Lang:t('status.garaged')
                elseif v.state == 2 then
                    stateTranslation = Lang:t('status.impound')
                end

                local fullname
                if VehicleData and VehicleData['brand'] then
                    fullname = VehicleData['brand'] .. ' ' .. VehicleData['name']
                else
                    fullname = VehicleData and VehicleData['name'] or 'Unknown Vehicle'
                end

                Vehicles[#Vehicles + 1] = {
                    fullname = fullname,
                    brand = VehicleData and VehicleData['brand'] or '',
                    model = VehicleData and VehicleData['name'] or '',
                    plate = v.plate,
                    garage = VehicleGarage,
                    state = stateTranslation,
                    fuel = v.fuel,
                    engine = v.engine,
                    body = v.body
                }
            end
            cb(Vehicles)
        else
            cb(nil)
        end
    end)
end)

local function getAllGarages()
    local garages = {}
    for k, v in pairs(Config.Garages) do
        garages[#garages + 1] = {
            name = k,
            label = v.label,
            type = v.type,
            takeVehicle = v.takeVehicle,
            putVehicle = v.putVehicle,
            spawnPoint = v.spawnPoint,
            showBlip = v.showBlip,
            blipName = v.blipName,
            blipNumber = v.blipNumber,
            blipColor = v.blipColor,
            vehicle = v.vehicle
        }
    end
    return garages
end

exports('getAllGarages', getAllGarages)

-- 선누도: 없어진 차고(설정에서 뺀 차고)에 있던 차를 공영 주차장으로 옮기기
CreateThread(function()
    Wait(3000)
    local mv = Config.SndMoveTo
    if not mv then return end
    local rows = MySQL.query.await('SELECT DISTINCT garage FROM player_vehicles WHERE garage IS NOT NULL') or {}
    for _, r in ipairs(rows) do
        local g = r.garage
        if g and g ~= '' and not Config.Garages[g] then
            -- 원래 차고 위치(기본 설정)를 몰라도 되게, 이름으로 북쪽 차고를 골라요
            local north = ({ liqourparking = true, haanparking = true, grapeseedgarage = true, shoreparking = true, airsshores = true, paleto = true })[g]
            local to = north and mv.north or mv.south
            local n = MySQL.update.await('UPDATE player_vehicles SET garage = ? WHERE garage = ?', { to, g })
            if n and n > 0 then print(('[qb-garages] 없어진 차고 %s 의 차 %d대를 %s 로 옮겼어요'):format(g, n, to)) end
        end
    end
end)

RegisterNetEvent('qb-garages:server:remotePark', function(plate, garageId)
    local src = source
    local cfg = Config.SndRemotePark
    if not cfg or not cfg.Enabled then return end
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    plate, garageId = sndTrim(plate), tostring(garageId or '')
    local g = Config.Garages[garageId]
    local function say(msg, kind) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'error', 6000) end
    if not g or g.type ~= 'public' then return say('공영 주차장에서만 원격 주차할 수 있어요.') end
    local at = sndGaragePos(garageId)
    if not at or #(GetEntityCoords(GetPlayerPed(src)) - at) > cfg.NearGarage then return say('주차장 안에서 원격 주차해 주세요.') end
    local row = MySQL.single.await('SELECT state, depotprice FROM player_vehicles WHERE plate = ? AND citizenid = ?', { plate, Player.PlayerData.citizenid })
    if not row then return say('내 차가 아니에요.') end
    if row.state ~= 0 or (tonumber(row.depotprice) or 0) > 0 then return say('꺼내 둔 차만 원격 주차할 수 있어요. (견인 · 압수된 차는 견인소로)') end
    local fee, _, veh = sndQuote(plate, garageId)
    if veh then
        for seat = -1, 6 do
            if GetPedInVehicleSeat(veh, seat) ~= 0 then return say('누가 타고 있는 차는 원격 주차할 수 없어요.') end
        end
    end
    local pay
    if (Player.PlayerData.money.bank or 0) >= fee then pay = 'bank'
    elseif (Player.PlayerData.money.cash or 0) >= fee then pay = 'cash'
    else return say(('돈이 모자라요. (원격 주차 %s원)'):format(fee)) end
    if not Player.Functions.RemoveMoney(pay, fee, 'remote-park') then return say('결제하지 못했어요.') end
    if veh then
        local body, engine = GetVehicleBodyHealth(veh), GetVehicleEngineHealth(veh)
        if GetEntityHealth(veh) <= 0 or engine <= -3999 then body, engine = 0, 0 end   -- 터진 차 (서버는 차체 값을 제대로 몰라요)
        MySQL.update.await('UPDATE player_vehicles SET engine = ?, body = ? WHERE plate = ?', { math.max(0, math.ceil(engine)), math.max(0, math.ceil(body)), plate })
        DeleteEntity(veh)
    end
    OutsideVehicles[plate] = nil
    MySQL.update.await('UPDATE player_vehicles SET state = 1, garage = ? WHERE plate = ? AND citizenid = ?', { garageId, plate, Player.PlayerData.citizenid })
    local s = tostring(fee):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
    TriggerClientEvent('QBCore:Notify', src, ('원격 주차 완료! %s원을 냈어요. (%s)'):format(s, g.label or '공영 주차장'), 'success', 6000)
end)

-- 선누도: 폐차 - 공영 주차장 안에서, 이 주차장(공영끼리 공유)에 있는 엔진이나 차체가 0% 이하인 내 차를 지워요
RegisterNetEvent('qb-garages:server:scrap', function(plate, garageId)
    local src = source
    local Player = exports['qb-core']:GetPlayer(src)
    if not Player then return end
    plate, garageId = sndTrim(plate), tostring(garageId or '')
    local g = Config.Garages[garageId]
    local function say(msg, kind) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'error', 6000) end
    if not g or g.type ~= 'public' then return say('공영 주차장에서만 폐차할 수 있어요.') end
    local at = sndGaragePos(garageId)
    if not at or #(GetEntityCoords(GetPlayerPed(src)) - at) > (Config.SndRemotePark and Config.SndRemotePark.NearGarage or 40.0) then return say('주차장 안에서 폐차해 주세요.') end
    local row = MySQL.single.await('SELECT state, depotprice, engine, body, garage FROM player_vehicles WHERE plate = ? AND citizenid = ?', { plate, Player.PlayerData.citizenid })
    if not row then return say('내 차가 아니에요.') end
    local inPublic = Config.Garages[row.garage] and Config.Garages[row.garage].type == 'public'
    if row.state ~= 1 or (tonumber(row.depotprice) or 0) > 0 or not inPublic then return say('공영 주차장에 넣어 둔 차만 폐차할 수 있어요.') end
    if (tonumber(row.engine) or 1000) > 0 and (tonumber(row.body) or 1000) > 0 then return say('엔진이나 차체가 0% 이하인 차만 폐차할 수 있어요.') end
    -- shortcut: 트렁크 · 글러브박스 안 물건은 따로 안 지워요 (번호판이 다시 쓰일 일이 거의 없어서), 문제가 되면 그때 지우기
    MySQL.update.await('DELETE FROM player_vehicles WHERE plate = ? AND citizenid = ?', { plate, Player.PlayerData.citizenid })
    OutsideVehicles[plate] = nil
    if GetResourceState('qb-vehiclekeys') == 'started' then pcall(function() exports['qb-vehiclekeys']:RemoveKeys(src, plate) end) end
    print(('[qb-garages] 폐차 %s (%s)'):format(plate, Player.PlayerData.citizenid))
    say(('%s 차를 폐차했어요.'):format(plate), 'success')
end)
