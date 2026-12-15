local QBCore = exports['qb-core']:GetCoreObject()

-- 금액 읽기 쉽게: 25000원 → 25,000원
local function commas(s)
    return (tostring(s):gsub('(%d+)원', function(n)
        local r = n:reverse():gsub('(%d%d%d)', '%1,'):reverse()
        if r:sub(1, 1) == ',' then r = r:sub(2) end
        return r .. '원'
    end))
end


RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local ObjectCd = {}      -- [물건 위치 키] = 다시 가능한 시각 (우편함, ATM)
local PlayerCd = {}      -- [citizenid][범죄] = 다시 가능한 시각
local AtmSessions = {}   -- [플레이어] = { seq, startedAt, limit, coords, phase, lootAt }
local BrokenWheels = {}  -- [차 번호:바퀴] = 뺀 시각 (1시간 지나면 잊어요: 차 번호가 다른 차에 다시 쓰일 수 있어서)
local Shop = nil

--------------------------------------------------------------------------------
-- 도우미
--------------------------------------------------------------------------------
local function notify(src, msg, nType, length)
    msg = commas(msg)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', length or 6000)
end

local function chance(percent) return math.random(100) <= percent end

local function keyOf(c)
    return ('%d:%d:%d'):format(math.floor(c.x + 0.5), math.floor(c.y + 0.5), math.floor(c.z + 0.5))
end

local function validCoords(c)
    return type(c) == 'table' and type(c.x) == 'number' and type(c.y) == 'number' and type(c.z) == 'number'
end

local function near(src, c, maxDist)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or not validCoords(c) then return false end
    local p = GetEntityCoords(ped)
    local dx, dy, dz = p.x - c.x, p.y - c.y, p.z - c.z
    return math.sqrt(dx * dx + dy * dy + dz * dz) <= maxDist
end

-- 쿨타임은 캐릭터 기준 (다시 접속해도 안 풀려요)
local function cdKey(src)
    local P = QBCore.Functions.GetPlayer(src)
    return P and P.PlayerData.citizenid or tostring(src)
end

local function cdLeft(src, name)
    local box = PlayerCd[cdKey(src)]
    local t = box and box[name]
    return t and math.max(0, t - os.time()) or 0
end

local function setCd(src, name, seconds)
    local key = cdKey(src)
    PlayerCd[key] = PlayerCd[key] or {}
    PlayerCd[key][name] = os.time() + seconds
end

local function addRep(src, delta)
    if delta == 0 or GetResourceState(Config.RepResource) ~= 'started' then return end
    pcall(function() exports[Config.RepResource]:AddRep(src, delta) end)
end

local function onDutyCops()
    local list = {}
    for src, P in pairs(QBCore.Functions.GetQBPlayers()) do
        local job = P.PlayerData.job
        if job and job.type == Config.PoliceJobType and job.onduty then list[#list + 1] = src end
    end
    return list
end

local function alertPolice(title, msg, c, src)
    -- bnd_police 가 있으면 지도 아이콘이 범인을 따라다녀요
    if src and GetResourceState('bnd_police') == 'started' then
        local ok, id = pcall(function() return exports.bnd_police:TrackSuspect(src, title, msg, Config.AlertSeconds) end)
        if ok and id then return end
    end
    local coords = { x = c.x, y = c.y, z = c.z }
    for _, cop in ipairs(onDutyCops()) do
        TriggerClientEvent('bnd_crime:client:alert', cop, title, msg, coords)
    end
end

--------------------------------------------------------------------------------
-- 장물아비 위치
--------------------------------------------------------------------------------
do
    local raw = GetResourceKvpString('shop')
    local ok, data = pcall(json.decode, raw or '')
    if ok and validCoords(data) then
        Shop = data
    else
        local c = Config.Shop.coords
        Shop = { x = c.x, y = c.y, z = c.z, h = c.w }
    end
end

QBCore.Functions.CreateCallback('bnd_crime:server:getShop', function(_, cb) cb(Shop) end)

QBCore.Commands.Add('crimesetshop', '지금 자리로 장물아비(폐차장)를 옮겨요 (관리자)', {}, false, function(source)
    local ped = GetPlayerPed(source)
    local c = GetEntityCoords(ped)
    Shop = { x = c.x, y = c.y, z = c.z, h = GetEntityHeading(ped) }
    SetResourceKvp('shop', json.encode(Shop))
    TriggerClientEvent('bnd_crime:client:shop', -1, Shop)
    notify(source, '장물아비를 옮겼어요.', 'success')
end, 'admin')

--------------------------------------------------------------------------------
-- 도구 내구도 (가방 아이템 info['내구도'] = '7/10')
--------------------------------------------------------------------------------
local DUR = '내구도'
local function durInfo(item, n) local max = (Config.ToolDurability or {})[item] if not max then return nil end return { [DUR] = ('%d/%d'):format(n or max, max) } end
-- 도구를 한 번 써요: 남은 횟수 줄이고, 0 이면 부서져서 없어져요
local function useTool(src, P, tools)
    for _, it in pairs(P.PlayerData.items or {}) do
        for _, name in ipairs(tools or {}) do
            if it and it.name == name and (it.amount or 1) > 0 then
                local max = (Config.ToolDurability or {})[name]
                if not max then return true end
                local info = type(it.info) == 'table' and it.info or {}
                local left = tonumber(tostring(info[DUR] or ''):match('^(%d+)')) or max
                left = left - 1
                local label = (QBCore.Shared.Items[name] or {}).label or name
                if left <= 0 then
                    exports['qb-inventory']:RemoveItem(src, name, 1, it.slot, 'bnd-crime-broke')
                    TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[name], 'remove')
                    notify(src, label .. ' 가 다 닳아서 부서졌어요.', 'error', 8000)
                else
                    local ni = {}
                    for k, v in pairs(info) do ni[k] = v end
                    ni[DUR] = ('%d/%d'):format(left, max)
                    exports['qb-inventory']:SetItemData(src, name, 'info', ni, it.slot)
                    if left <= 2 then notify(src, ('%s 가 곧 부서질 것 같아요. (남은 %d번)'):format(label, left), 'primary') end
                end
                return true
            end
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 뒷골목 장물아비 (드릴 · 쇠지렛대) · 골목을 옮겨 다녀요
--------------------------------------------------------------------------------
local Alley, AlleySpots, AlleyMoveAt = nil, nil, 0
local function defaultSpots()
    local l = {}
    for i, c in ipairs((Config.Alley or {}).Spots or {}) do l[i] = { x = c.x, y = c.y, z = c.z, h = c.w } end
    return l
end
local function loadSpots()
    local ok, data = pcall(json.decode, GetResourceKvpString('alleyspots') or '')
    AlleySpots = (ok and type(data) == 'table' and #data > 0) and data or defaultSpots()
end
local function moveAlley(announce)
    if not AlleySpots or #AlleySpots == 0 then Alley = nil return end
    local pick = AlleySpots[math.random(#AlleySpots)]
    if #AlleySpots > 1 and Alley then
        for _ = 1, 5 do if pick.x ~= Alley.x or pick.y ~= Alley.y then break end pick = AlleySpots[math.random(#AlleySpots)] end
    end
    Alley = { x = pick.x, y = pick.y, z = pick.z, h = pick.h }
    AlleyMoveAt = os.time() + ((Config.Alley or {}).MoveMinutes or 60) * 60
    if announce then TriggerClientEvent('bnd_crime:client:alley', -1, Alley) end
end
loadSpots()
moveAlley(false)
CreateThread(function()
    while true do
        Wait(60000)
        if (Config.Alley or {}).Enabled ~= false and os.time() >= AlleyMoveAt then moveAlley(true) end
    end
end)
QBCore.Functions.CreateCallback('bnd_crime:server:getAlley', function(_, cb) cb((Config.Alley or {}).Enabled ~= false and Alley or nil) end)

QBCore.Commands.Add('crimesetalley', '뒷골목 장물아비 자리 추가 (관리자): 그 자리에 서서 · clear (기본 자리로) · list', { { name = '옵션', help = '비우면 지금 자리 추가 · clear · list' } }, false, function(source, args)
    local opt = tostring(args[1] or '')
    if opt == 'list' then
        return notify(source, ('뒷골목 장물아비 자리 %d곳 · 지금 %.0f, %.0f · 다음 이동 %d분 뒤'):format(#AlleySpots, Alley and Alley.x or 0, Alley and Alley.y or 0, math.max(0, math.ceil((AlleyMoveAt - os.time()) / 60))), 'primary', 9000)
    elseif opt == 'clear' then
        SetResourceKvp('alleyspots', '')
        loadSpots()
        moveAlley(true)
        return notify(source, '뒷골목 장물아비 자리를 기본 자리로 돌렸어요.', 'success')
    end
    local ped = GetPlayerPed(source)
    local c = GetEntityCoords(ped)
    local custom = {}
    local ok, data = pcall(json.decode, GetResourceKvpString('alleyspots') or '')
    if ok and type(data) == 'table' then custom = data end
    custom[#custom + 1] = { x = c.x, y = c.y, z = c.z, h = GetEntityHeading(ped) }
    SetResourceKvp('alleyspots', json.encode(custom))
    AlleySpots = custom
    Alley = custom[#custom]
    AlleyMoveAt = os.time() + ((Config.Alley or {}).MoveMinutes or 60) * 60
    TriggerClientEvent('bnd_crime:client:alley', -1, Alley)
    notify(source, ('뒷골목 장물아비 자리를 추가했어요. (지금 %d곳 · 지금은 여기에 있어요)'):format(#custom), 'success')
end, 'admin')

RegisterNetEvent('bnd_crime:server:buyAlley', function(i)
    local src = source
    local A = Config.Alley or {}
    local P = QBCore.Functions.GetPlayer(src)
    local t = (A.Items or {})[tonumber(i) or 0]
    if not P or not t or not Alley or A.Enabled == false or not near(src, Alley, 4.0) then return end
    local paid = false
    if A.currency == 'dirty' and GetResourceState('bnd_dirtymoney') == 'started' then
        local okR, r = pcall(function() return exports['bnd_dirtymoney']:RemoveDirtyMoney(src, t.price, 'bnd-crime-alley') end)
        paid = okR and r
        if not paid then return notify(src, ('검은돈 %d원이 필요해요.'):format(t.price), 'error') end
    else
        paid = P.Functions.RemoveMoney('cash', t.price, 'bnd-crime-alley')
        if not paid then return notify(src, ('현금 %d원이 필요해요.'):format(t.price), 'error') end
    end
    local ok = exports['qb-inventory']:AddItem(src, t.item, 1, false, durInfo(t.item) or false, 'bnd-crime-alley')
    if not ok then
        if A.currency == 'dirty' and GetResourceState('bnd_dirtymoney') == 'started' then
            pcall(function() exports['bnd_dirtymoney']:AddDirtyMoney(src, t.price, 'bnd-crime-alley-refund') end)
        else
            P.Functions.AddMoney('cash', t.price, 'bnd-crime-alley-refund')
        end
        return notify(src, '가방이 꽉 찼어요.', 'error')
    end
    TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[t.item], 'add')
    notify(src, t.label .. ' 를 샀어요.', 'success')
end)

--------------------------------------------------------------------------------
-- 쓰레기통 뒤지기: 잔돈 · 가끔 장물아비 쪽지
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_crime:server:trash', function(coords)
    local src = source
    local cfg = Config.Trash or {}
    local P = QBCore.Functions.GetPlayer(src)
    if cfg.Enabled == false or not P or not near(src, coords, 3.0) then return end
    local left = cdLeft(src, 'trash')
    if left > 0 then return notify(src, ('조금 쉬었다 뒤지세요. (%d초)'):format(left), 'error') end
    local key = 'trash:' .. keyOf(coords)
    if (ObjectCd[key] or 0) > os.time() then return notify(src, '이미 누가 다 뒤진 쓰레기통이에요.', 'error') end
    ObjectCd[key] = os.time() + (cfg.BinCooldown or 20) * 60
    setCd(src, 'trash', cfg.PlayerCooldown or 15)
    if Alley and (Config.Alley or {}).Enabled ~= false and chance(cfg.ClueChance or 15) then
        TriggerClientEvent('bnd_crime:client:alleyClue', src, Alley, cfg.ClueMinutes or 5, cfg.ClueRadius or 60.0)
        return notify(src, '구겨진 쪽지를 찾았어요: "필요한 연장은 뒷골목에서..." 지도에 표시됐어요.', 'success', 9000)
    end
    if chance(cfg.CashChance or 35) then
        local cash = math.random(cfg.Cash[1], cfg.Cash[2])
        P.Functions.AddMoney('cash', cash, 'bnd-crime-trash')
        return notify(src, ('쓰레기통에서 잔돈 %d원을 찾았어요.'):format(cash), 'success')
    end
    notify(src, '쓸 만한 게 없어요.', 'primary')
end)

--------------------------------------------------------------------------------
-- 우편함 털기
--------------------------------------------------------------------------------
-- 도구 확인: 목록 중 하나라도 가방에 있으면 OK
local function hasTool(P, tools)
    if not tools or #tools == 0 then return true end
    for _, name in ipairs(tools) do
        -- 새 QBCore 는 Player.Functions.GetItemByName 이 없어서 가방 아이템을 직접 봐요
        if P.Functions.GetItemByName then
            local it = P.Functions.GetItemByName(name)
            if it and (it.amount or 1) > 0 then return true end
        end
        for _, it in pairs(P.PlayerData.items or {}) do
            if it and it.name == name and (it.amount or 1) > 0 then return true end
        end
    end
    return false
end

local function toolName(tools)
    local it = QBCore.Shared and QBCore.Shared.Items and QBCore.Shared.Items[tools[1]]
    return it and it.label or tools[1]
end

RegisterNetEvent('bnd_crime:server:buyTool', function(i)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local t = Config.ToolShop[tonumber(i) or 0]
    if not P or not t or not Shop or not near(src, Shop, 4.0) then return end
    if not P.Functions.RemoveMoney('cash', t.price, 'bnd-crime-tool') then
        return notify(src, ('현금 %d원이 필요해요.'):format(t.price), 'error')
    end
    local ok = exports['qb-inventory']:AddItem(src, t.item, 1, false, durInfo(t.item) or false, 'bnd-crime-tool')
    if not ok then
        P.Functions.AddMoney('cash', t.price, 'bnd-crime-tool-refund')
        return notify(src, '가방이 꽉 찼어요.', 'error')
    end
    TriggerClientEvent('qb-inventory:client:ItemBox', src, QBCore.Shared.Items[t.item], 'add')
    notify(src, t.label .. ' 를 샀어요.', 'success')
end)

RegisterNetEvent('bnd_crime:server:mailbox', function(coords)
    local src = source
    local cfg = Config.Mailbox
    local P = QBCore.Functions.GetPlayer(src)
    if not cfg.Enabled or not P or not near(src, coords, 3.0) then return end
    if not hasTool(P, cfg.Tools) then return notify(src, toolName(cfg.Tools) .. ' 가 있어야 우편함을 딸 수 있어요.', 'error') end
    local left = cdLeft(src, 'mailbox')
    if left > 0 then return notify(src, ('연달아 털면 눈에 띄어요. %d초 뒤에 하세요.'):format(left), 'error') end
    local key = 'mail:' .. keyOf(coords)
    if (ObjectCd[key] or 0) > os.time() then return notify(src, '이미 누가 뒤진 우편함이에요.', 'error') end

    ObjectCd[key] = os.time() + cfg.BoxCooldown * 60
    setCd(src, 'mailbox', cfg.PlayerCooldown)
    useTool(src, P, cfg.Tools)
    addRep(src, cfg.Rep)
    if chance(cfg.EmptyChance) then
        notify(src, '우편함이 비어 있어요.', 'primary')
    else
        local cash = math.random(cfg.Cash[1], cfg.Cash[2])
        P.Functions.AddMoney('cash', cash, 'bnd-crime-mailbox')
        notify(src, ('우편함에서 현금 %d원을 찾았어요.'):format(cash), 'success')
    end
    if chance(cfg.AlertChance) then
        alertPolice('우편함 절도 신고', '누군가 남의 우편함을 뒤지고 있다는 신고가 들어왔습니다.', coords, src)
    end
end)

--------------------------------------------------------------------------------
-- 타이어 절도 (바퀴는 손님 쪽에서 실제로 떼어 낸 뒤 알려 와요)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_crime:server:tire', function(netId, wheel)
    local src = source
    local cfg = Config.Tire
    local P = QBCore.Functions.GetPlayer(src)
    netId, wheel = tonumber(netId), tonumber(wheel)
    if not cfg.Enabled or not P or not netId or not wheel then return end
    if not hasTool(P, cfg.Tools) then return notify(src, toolName(cfg.Tools) .. ' 가 있어야 타이어를 뺄 수 있어요.', 'error') end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end
    local vc = GetEntityCoords(veh)
    if not near(src, vc, 6.0) then return end
    local key = netId .. ':' .. wheel
    if BrokenWheels[key] and os.time() - BrokenWheels[key] < 3600 then return notify(src, '이미 빠진 타이어예요.', 'error') end
    local carried = tonumber(P.PlayerData.metadata.bnd_tires) or 0
    if carried >= cfg.MaxCarry then
        return notify(src, ('타이어는 %d개까지만 들 수 있어요. 장물아비에게 먼저 파세요.'):format(cfg.MaxCarry), 'error')
    end

    BrokenWheels[key] = os.time()
    P.Functions.SetMetaData('bnd_tires', carried + 1)
    addRep(src, cfg.Rep)
    notify(src, ('타이어를 뺐어요. 들고 있는 타이어 %d개 (장물아비에게 팔 수 있어요)'):format(carried + 1), 'success')
    if chance(cfg.AlertChance) then
        alertPolice('타이어 절도 신고', '주차된 차의 타이어를 빼 가는 사람이 있다는 신고입니다.', vc, src)
    end
end)

QBCore.Functions.CreateCallback('bnd_crime:server:tireCount', function(source, cb)
    local P = QBCore.Functions.GetPlayer(source)
    cb(P and tonumber(P.PlayerData.metadata.bnd_tires) or 0)
end)

RegisterNetEvent('bnd_crime:server:sellTires', function()
    local src = source
    if not Config.Tire.Enabled then return end
    local P = QBCore.Functions.GetPlayer(src)
    if not P or not near(src, Shop, 4.0) then return end
    local n = tonumber(P.PlayerData.metadata.bnd_tires) or 0
    if n <= 0 then return notify(src, '팔 타이어가 없어요.', 'error') end
    local total = 0
    for _ = 1, n do total = total + math.random(Config.Tire.Price[1], Config.Tire.Price[2]) end
    P.Functions.SetMetaData('bnd_tires', 0)
    P.Functions.AddMoney('cash', total, 'bnd-crime-tires')
    notify(src, ('타이어 %d개를 %d원에 팔았어요.'):format(n, total), 'success')
end)

--------------------------------------------------------------------------------
-- 차량 절도: 폐차장에서 분해해서 팔기
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_crime:server:chop', function(netId, class)
    local src = source
    local cfg = Config.CarTheft
    local P = QBCore.Functions.GetPlayer(src)
    if not cfg.Enabled or not P then return end
    local left = cdLeft(src, 'chop')
    if left > 0 then return notify(src, ('다음 차는 %d분 뒤에 받아 줄게.'):format(math.ceil(left / 60)), 'error') end
    local veh = NetworkGetEntityFromNetworkId(tonumber(netId) or -1)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end
    local vc = GetEntityCoords(veh)
    local sx, sy = vc.x - Shop.x, vc.y - Shop.y
    if math.sqrt(sx * sx + sy * sy) > Config.Shop.radius + 5.0 or not near(src, vc, 8.0) then return end
    if GetPedInVehicleSeat(veh, -1) ~= 0 then return notify(src, '차에서 다 내린 뒤에 분해할 수 있어요.', 'error') end
    local price = cfg.Price[tonumber(class) or -1]
    if not price then return notify(src, '이런 차는 안 받아.', 'error') end

    local plate = (GetVehicleNumberPlateText(veh) or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if plate ~= '' and MySQL.scalar.await('SELECT 1 FROM player_vehicles WHERE plate = ? LIMIT 1', { plate }) then
        return notify(src, '주인 있는 차(플레이어 차량)는 위험해서 안 받아.', 'error')
    end

    setCd(src, 'chop', cfg.Cooldown * 60)
    DeleteEntity(veh)
    P.Functions.AddMoney('cash', price, 'bnd-crime-chop')
    addRep(src, cfg.Rep)
    notify(src, ('차를 분해해서 %d원을 받았어요.'):format(price), 'success')
    if chance(cfg.AlertChance) then
        alertPolice('도난 차량 분해 의심', '폐차장 근처에서 도난 차량이 분해되고 있다는 제보입니다.', vc, src)
    end
end)

--------------------------------------------------------------------------------
-- ATM 절도: 해킹(서버가 정답 확인) -> 현금 빼기
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_crime:server:atmStart', function(coords)
    local src = source
    local cfg = Config.Atm
    local P = QBCore.Functions.GetPlayer(src)
    if not cfg.Enabled or not P or AtmSessions[src] or not near(src, coords, 3.0) then return end
    if #onDutyCops() < cfg.MinPolice then
        return notify(src, ('근무 중인 경찰이 %d명 이상일 때만 할 수 있어요.'):format(cfg.MinPolice), 'error')
    end
    if cfg.Tools and not hasTool(P, cfg.Tools) then return notify(src, toolName(cfg.Tools) .. ' 이 있어야 ATM 을 뚫을 수 있어요.', 'error') end
    local left = cdLeft(src, 'atm')
    if left > 0 then return notify(src, ('%d분 뒤에 다시 할 수 있어요.'):format(math.ceil(left / 60)), 'error') end
    local key = 'atm:' .. keyOf(coords)
    if (ObjectCd[key] or 0) > os.time() then return notify(src, '이 ATM 은 이미 털려서 보안이 잠겨 있어요.', 'error') end

    ObjectCd[key] = os.time() + cfg.AtmCooldown * 60
    setCd(src, 'atm', cfg.PlayerCooldown * 60)
    if cfg.Tools then useTool(src, P, cfg.Tools) end
    if not cfg.UseHack then
        -- 드릴로 뚫어요 (해킹 없이 진행 막대)
        AtmSessions[src] = { startedAt = os.time(), coords = coords, phase = 'loot', lootAt = os.time(), need = cfg.DrillSeconds or 25 }
        addRep(src, cfg.Rep)
        alertPolice('ATM 경보', 'ATM 이 드릴로 뚫리고 있습니다.', coords, src)
        return TriggerClientEvent('bnd_crime:client:atmLoot', src, cfg.DrillSeconds or 25, true)
    end
    local seq = {}
    for i = 1, cfg.HackLength do seq[i] = math.random(1, 4) end
    AtmSessions[src] = {
        seq = seq, startedAt = os.time(), coords = coords, phase = 'hack',
        limit = math.ceil(#seq * cfg.ShowSeconds) + cfg.HackSeconds + 6,
    }
    addRep(src, cfg.Rep)
    alertPolice('ATM 경보', 'ATM 보안 장치가 공격받고 있습니다.', coords, src)
    TriggerClientEvent('bnd_crime:client:atmHack', src, seq, cfg.ShowSeconds, cfg.HackSeconds)
end)

RegisterNetEvent('bnd_crime:server:atmHackResult', function(inputs)
    local src = source
    local s = AtmSessions[src]
    if not s or s.phase ~= 'hack' then return end
    local ok = type(inputs) == 'table' and #inputs == #s.seq and (os.time() - s.startedAt) <= s.limit
    if ok then
        for i, v in ipairs(s.seq) do
            if tonumber(inputs[i]) ~= v then
                ok = false
                break
            end
        end
    end
    if not ok then
        AtmSessions[src] = nil
        return notify(src, 'ATM 해킹 실패! 보안이 잠겼어요.', 'error')
    end
    s.phase = 'loot'
    s.lootAt = os.time()
    TriggerClientEvent('bnd_crime:client:atmLoot', src, Config.Atm.LootSeconds)
end)

RegisterNetEvent('bnd_crime:server:atmLoot', function()
    local src = source
    local s = AtmSessions[src]
    if not s or s.phase ~= 'loot' then return end
    AtmSessions[src] = nil
    local P = QBCore.Functions.GetPlayer(src)
    if not P or os.time() - s.lootAt < (s.need or Config.Atm.LootSeconds) - 3 then return end
    if not near(src, s.coords, 3.5) then return notify(src, 'ATM 에서 너무 멀어져서 돈을 못 챙겼어요.', 'error') end
    local cash = math.random(Config.Atm.Cash[1], Config.Atm.Cash[2])
    P.Functions.AddMoney('cash', cash, 'bnd-crime-atm')
    notify(src, ('ATM 에서 현금 %d원을 빼냈어요! 빨리 자리를 뜨세요.'):format(cash), 'success', 8000)
end)

RegisterNetEvent('bnd_crime:server:atmCancel', function()
    local src = source
    if AtmSessions[src] then
        AtmSessions[src] = nil
        notify(src, 'ATM 털기를 멈췄어요.', 'error')
    end
end)

AddEventHandler('playerDropped', function()
    local src = source
    if not src then return end
    AtmSessions[src] = nil
end)
