-- 아무 차나 타이어 빼기 · 끼우기 (서버): 안전말목 설치/치우기 · 바퀴 상태 · 아이템
--   상태는 차의 state 에 있어요: tireLift = { x, y, z, h } (띄운 자리) · tiresOff = { ['0'] = 'off' | 'loose' } (빠진 바퀴 · 나사 안 조인 바퀴)
local QBCore = exports['qb-core']:GetCoreObject()
local T = Config.Tire
local F = Config.FreeTire
local SLOT = { ['0'] = true, ['1'] = true, ['4'] = true, ['5'] = true }
local function WORK_MS() return Config.BoltSeconds * 5 * 2200 + 15000 end   -- 나사 게임이 끝날 때까지는 다른 사람이 못 만져요
local Work = {}   -- [src] = { net, idx, mount, at }

local function notify(src, msg, kind) TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', 7000) end

-- 옆에 있는 손댈 수 있는 차
local function carNear(src, net)
    local P = QBCore.Functions.GetPlayer(src)
    if not F.Enabled or not P then return nil end
    local md = P.PlayerData.metadata or {}
    if md.isdead or md.inlaststand or md.ishandcuffed then return nil end
    local veh = NetworkGetEntityFromNetworkId(tonumber(net) or -1)
    if not veh or veh == 0 or not DoesEntityExist(veh) or GetEntityType(veh) ~= 2 then return nil, '차를 찾지 못했어요.' end
    if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(veh)) > 7.0 then return nil, '차에서 너무 멀어요.' end
    if Entity(veh).state.salvageOwner then return nil, '폐차 수리 차는 바퀴 옆에서 [E] 로 해 주세요.' end
    return veh
end
local function offOf(veh)
    local out = {}
    for k, v in pairs(Entity(veh).state.tiresOff or {}) do out[k] = v end
    return out
end
local function setOff(veh, off) Entity(veh).state:set('tiresOff', next(off) and off or nil, true) end

QBCore.Functions.CreateUseableItem(Config.StandItem or 'jack_stand', function(src)
    if F.Enabled then TriggerClientEvent('bnd_salvage:client:useStand', src) end
end)

RegisterNetEvent('bnd_salvage:server:lift', function(net)
    local src = source
    local veh, why = carNear(src, net)
    if not veh then return why and notify(src, why, 'error') end
    if Entity(veh).state.tireLift then return notify(src, '이미 띄워 놓은 차예요.', 'error') end
    for seat = -1, 6 do if (GetPedInVehicleSeat(veh, seat) or 0) ~= 0 then return notify(src, '차에 아무도 안 타 있어야 해요.', 'error') end end
    local v = GetEntityVelocity(veh)
    if #(v) > 0.5 then return notify(src, '멈춰 있는 차에만 설치할 수 있어요.', 'error') end
    if not BndTireTake(src, Config.StandItem or 'jack_stand') then return notify(src, '안전말목 세트가 필요해요.', 'error') end
    local c = GetEntityCoords(veh)
    FreezeEntityPosition(veh, true)
    Entity(veh).state:set('tireLift', { x = c.x, y = c.y, z = c.z, h = GetEntityHeading(veh) }, true)
    notify(src, '안전말목을 설치했어요. 바퀴 옆에서 [E] 로 타이어를 뺄 수 있어요.', 'success')
end)

RegisterNetEvent('bnd_salvage:server:lower', function(net)
    local src = source
    local veh, why = carNear(src, net)
    if not veh then return why and notify(src, why, 'error') end
    if not Entity(veh).state.tireLift then return end
    for _, v in pairs(offOf(veh)) do if v == 'loose' then return notify(src, '나사를 덜 조인 바퀴가 있어요. 먼저 다 조여 주세요.', 'error') end end
    local n = NetworkGetNetworkIdFromEntity(veh)
    for _, w in pairs(Work) do if w.net == n and GetGameTimer() - w.at < WORK_MS() then return notify(src, '다른 사람이 바퀴를 만지고 있어요.', 'error') end end
    local item = Config.StandItem or 'jack_stand'
    if not exports['qb-inventory']:CanAddItem(src, item, 1) then return notify(src, '가방이 꽉 차서 안전말목을 챙길 수 없어요.', 'error') end
    Entity(veh).state:set('tireLift', nil, true)
    FreezeEntityPosition(veh, false)
    BndTireGive(src, item)
    notify(src, '안전말목을 치웠어요.', 'success')
end)

local function burst(veh, idx)
    local ok, b = pcall(IsVehicleTyreBurst, veh, idx, false)
    return ok and (b == true or b == 1)
end

RegisterNetEvent('bnd_salvage:server:wheel', function(net, idx)
    local src = source
    idx = tostring(idx)
    local veh, why = carNear(src, net)
    if not veh then return why and notify(src, why, 'error') end
    if not SLOT[idx] or not Entity(veh).state.tireLift then return end
    for s, w in pairs(Work) do
        if s ~= src and w.net == net and w.idx == idx and GetGameTimer() - w.at < WORK_MS() then return notify(src, '다른 사람이 이 바퀴를 만지고 있어요.', 'error') end
    end
    local off = offOf(veh)
    local st = off[idx]
    if not st then
        if not burst(veh, tonumber(idx)) then
            local ok, no = BndTireRoom(src, T.UsedItem)
            if not ok then return notify(src, no, 'error') end
        end
    elseif st == 'off' then
        if not ((BndTireCount(src, T.UsedItem) > 0 and BndTireTake(src, T.UsedItem)) or (BndTireCount(src, T.NewItem) > 0 and BndTireTake(src, T.NewItem))) then
            return notify(src, '끼울 타이어가 없어요. 새 타이어는 차량 부품 상점에서 팔아요.', 'error')
        end
        off[idx] = 'loose'   -- 끼워만 놨어요: 나사를 못 다 조여도 타이어를 또 쓰지 않아요
        setOff(veh, off)
    end
    Work[src] = { net = net, idx = idx, mount = st ~= nil, at = GetGameTimer() }
    TriggerClientEvent('bnd_salvage:client:wheel', src, net, tonumber(idx), st ~= nil)
end)

RegisterNetEvent('bnd_salvage:server:wheelDone', function(full)
    local src = source
    local w = Work[src]
    Work[src] = nil
    if not w or full ~= true then return end   -- 도중에 그만뒀으면 그대로
    local veh = carNear(src, w.net)
    if not veh or not Entity(veh).state.tireLift or GetGameTimer() - w.at < Config.BoltSeconds * 5 * 900 then return notify(src, '제대로 못 했어요. 다시 해 주세요.', 'error') end
    local off = offOf(veh)
    if w.mount then
        if off[w.idx] ~= 'loose' then return end
        off[w.idx] = nil
        setOff(veh, off)
        return notify(src, '타이어를 끼웠어요.', 'success')
    end
    if off[w.idx] then return end
    if burst(veh, tonumber(w.idx)) then
        notify(src, '터진 타이어를 빼서 버렸어요.', 'primary')   -- 업무차를 계속 꺼내 터뜨려서 파는 걸 막으려고 아이템은 안 줘요
    else
        if not BndTireRoom(src, T.UsedItem) or not BndTireGive(src, T.UsedItem) then return notify(src, '가방이 꽉 차서 타이어를 뺄 수 없어요.', 'error') end
        notify(src, '타이어를 뺐어요.', 'success')
    end
    off[w.idx] = 'off'
    setOff(veh, off)
    print(('[bnd_salvage] %s(%d) 가 %s 의 바퀴 %s 를 뺐어요'):format(GetPlayerName(src) or '?', src, GetVehicleNumberPlateText(veh) or '?', w.idx))
end)
AddEventHandler('playerDropped', function() Work[source] = nil end)
