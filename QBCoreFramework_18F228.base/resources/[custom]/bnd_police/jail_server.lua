-- 선누도 유치장 구금 (미션로우 경찰서 지하)
local QBCore = exports['qb-core']:GetCoreObject()
local J = Config.Jail
local Jailed = {}   -- [src] = { untilT, cell, reason, officer, minutes }

local function notify(src, m, t) TriggerClientEvent('QBCore:Notify', src, m, t or 'primary', 6000) end
local function nameOf(P)
    local ci = P and P.PlayerData.charinfo or {}
    local n = (ci.lastname or '') .. (ci.firstname or '')
    return n ~= '' and n or '시민'
end
local function dutyCop(P)
    local j = P and P.PlayerData.job or {}
    return j.name == Config.Job and j.onduty == true
end
local function distTo(src, v)
    local c = GetEntityCoords(GetPlayerPed(src))
    return #(c - vector3(v.x, v.y, v.z))
end
-- 이 사람이 서 있는 접수 자리 (미션로우 + 다른 경찰서), 없으면 nil
local function bookingAt(src, range)
    local spots = { J.Booking }
    for _, b in ipairs(J.OtherBookings or {}) do spots[#spots + 1] = b end
    for _, b in ipairs(spots) do if distTo(src, b) <= range then return b end end
end
local function setMeta(P, k, v)
    if P.Functions and P.Functions.SetMetaData then P.Functions.SetMetaData(k, v) elseif P.SetMetaData then P.SetMetaData(k, v) end
end

local function freeCell()
    local load = {}
    for i in ipairs(J.Cells) do load[i] = 0 end
    for _, r in pairs(Jailed) do load[r.cell] = (load[r.cell] or 0) + 1 end
    local best, bestN = 1, math.huge
    for i, n in pairs(load) do if n < bestN then best, bestN = i, n end end
    return best
end

local function sendToCell(src, r)
    TriggerClientEvent('bnd_police:client:jail', src, { cell = r.cell, left = math.max(0, r.untilT - os.time()), reason = r.reason, officer = r.officer, minutes = r.minutes })
end

local function release(src, by)
    local P = QBCore.Functions.GetPlayer(src)
    Jailed[src] = nil
    if P then setMeta(P, 'bnd_jail', false) end
    TriggerClientEvent('bnd_police:client:release', src, by)
end

-- 접수 데스크 근처 수갑 찬 사람 목록
QBCore.Functions.CreateCallback('bnd_police:server:jailCandidates', function(src, cb)
    local P = QBCore.Functions.GetPlayer(src)
    if not J.Enabled or not dutyCop(P) then return cb({ ok = false, error = '출근한 경찰만 구금할 수 있어요.' }) end
    local b = bookingAt(src, J.BringRange + 2.0)
    if not b then return cb({ ok = false, error = '유치장 접수 데스크에서 할 수 있어요.' }) end
    local list = {}
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if osrc ~= src and not Jailed[osrc] and (OP.PlayerData.metadata or {}).ishandcuffed and distTo(osrc, b) <= J.BringRange + 1.0 then
            list[#list + 1] = { id = osrc, name = nameOf(OP) }
        end
    end
    cb({ ok = true, list = list, min = J.MinMinutes, max = J.MaxMinutes })
end)

RegisterNetEvent('bnd_police:server:jail', function(target, minutes, reason)
    local src = source
    target = tonumber(target)
    local P, T = QBCore.Functions.GetPlayer(src), target and QBCore.Functions.GetPlayer(target)
    if not J.Enabled or not dutyCop(P) or not T or target == src or Jailed[target] then return end
    local b = bookingAt(src, J.BringRange + 2.0)
    if not b or distTo(target, b) > J.BringRange + 1.0 then
        return notify(src, '용의자를 접수 데스크 가까이 데려와 주세요.', 'error')
    end
    if not (T.PlayerData.metadata or {}).ishandcuffed then return notify(src, '수갑을 찬 사람만 구금할 수 있어요.', 'error') end
    minutes = math.floor(math.max(J.MinMinutes, math.min(J.MaxMinutes, tonumber(minutes) or J.MinMinutes)))
    reason = tostring(reason or ''):gsub('[%c<>]', ''):sub(1, 90)
    if reason == '' then reason = '사유 없음' end
    local r = { untilT = os.time() + minutes * 60, cell = freeCell(), reason = reason, officer = nameOf(P), minutes = minutes }
    Jailed[target] = r
    -- 감옥에 들어가면 평판 소폭 하락 (bnd_underground Config.RepStep.Small)
    if GetResourceState('bnd_underground') == 'started' then
        pcall(function() return exports['bnd_underground']:RepDrop(target, 'small') end)   -- 알림: '평판이 소폭 하락했습니다'
    end
    setMeta(T, 'bnd_jail', { untilT = r.untilT, cell = r.cell, reason = r.reason, officer = r.officer, minutes = minutes })
    setMeta(T, 'ishandcuffed', false)
    -- 무기 · 범죄 도구 압수 → 구금한 경찰 가방으로 (경찰서 데스크에서 팔 수 있어요 · 가방이 꽉 차면 사라져요)
    if J.TakeWeapons then
        local extra = {}
        for _, n in ipairs(J.SeizeItems or {}) do extra[n] = true end
        local moved = 0
        for _, it in pairs(T.PlayerData.items or {}) do
            if it and (it.type == 'weapon' or extra[it.name]) then
                local n = it.amount or 1
                local ok, removed = pcall(function() return exports['qb-inventory']:RemoveItem(target, it.name, n, it.slot, 'bnd_police jail') end)
                if ok and removed ~= false then
                    local info = type(it.info) == 'table' and it.info or {}
                    info.bnd_duty = nil
                    info.seized = true
                    local added = pcall(function() exports['qb-inventory']:AddItem(src, it.name, n, false, info, 'bnd_police seized') end)
                    if added then moved = moved + n end
                end
            end
        end
        if moved > 0 then notify(src, ('압수품 %d개를 가방에 넣었어요. 경찰서 데스크에서 팔 수 있어요.'):format(moved), 'primary') end
    end
    -- 포상금 (같은 사람은 BountyCooldown 분에 한 번)
    if (J.Bounty or 0) > 0 then
        BountyAt = BountyAt or {}
        local tcid = T.PlayerData.citizenid
        local last = BountyAt[tcid]
        if not last or os.time() - last >= (J.BountyCooldown or 60) * 60 then
            BountyAt[tcid] = os.time()
            P.Functions.AddMoney('bank', J.Bounty, 'police-jail-bounty')
            notify(src, ('범죄자를 구금해서 포상금 %s원을 받았어요.'):format((tostring(J.Bounty):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', ''))), 'success')
        else
            notify(src, '이 사람은 최근에 구금돼서 이번엔 포상금이 없어요.', 'primary')
        end
    end
    TriggerClientEvent('police:client:ForceUncuff', target)
    TriggerClientEvent('police:client:StopEscort', src)
    SetTimeout(300, function() sendToCell(target, r) end)
    if _G.BND_WantedClearByCid then _G.BND_WantedClearByCid(T.PlayerData.citizenid, '구금') end   -- 수배 중이었으면 해제
    notify(src, ('%s 님을 %d분 구금했어요. (%s)'):format(nameOf(T), minutes, reason), 'success')
    print(('[bnd_police] %s → %s 구금 %d분 (%s)'):format(GetPlayerName(src), GetPlayerName(target), minutes, reason))
end)

-- 시간 다 되면 풀어 주기
CreateThread(function()
    while true do
        Wait(3000)
        local now = os.time()
        for src, r in pairs(Jailed) do
            if not GetPlayerName(src) then Jailed[src] = nil
            elseif now >= r.untilT then release(src) end
        end
    end
end)

-- 다시 접속: 남은 시간이 있으면 유치장으로, 그사이 끝났으면 밖으로
local function resume(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local m = (P.PlayerData.metadata or {}).bnd_jail
    if type(m) ~= 'table' or not tonumber(m.untilT) then return end
    if os.time() < m.untilT then
        local r = { untilT = m.untilT, cell = (J.Cells[tonumber(m.cell) or 0] and tonumber(m.cell)) or freeCell(), reason = m.reason or '', officer = m.officer or '', minutes = m.minutes or 0 }
        Jailed[src] = r
        sendToCell(src, r)
    else
        release(src)
    end
end
AddEventHandler('QBCore:Server:PlayerLoaded', function(P)
    local src = P and P.PlayerData and P.PlayerData.source
    if src then SetTimeout(4000, function() resume(src) end) end
end)
RegisterNetEvent('bnd_police:server:jailResume', function() resume(source) end)   -- 모드 다시 켰을 때
AddEventHandler('playerDropped', function() Jailed[source] = nil end)

-- 경찰: 접수 데스크에서 구금된 사람 목록 · 풀어 주기 (아무 경찰서 접수 자리에서나)
QBCore.Functions.CreateCallback('bnd_police:server:jailedList', function(src, cb)
    if not dutyCop(QBCore.Functions.GetPlayer(src)) then return cb({ ok = false, error = '출근한 경찰만 할 수 있어요.' }) end
    if not bookingAt(src, J.BringRange + 2.0) then return cb({ ok = false, error = '유치장 접수 데스크에서 할 수 있어요.' }) end
    local out, now = {}, os.time()
    for s, r in pairs(Jailed) do
        out[#out + 1] = { src = s, name = nameOf(QBCore.Functions.GetPlayer(s)), left = math.max(0, r.untilT - now), reason = r.reason or '' }
    end
    table.sort(out, function(a, b) return a.left < b.left end)
    cb({ ok = true, list = out })
end)

RegisterNetEvent('bnd_police:server:unjail', function(target)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    target = tonumber(target)
    if not dutyCop(P) then return notify(src, '출근한 경찰만 할 수 있어요.', 'error') end
    if not bookingAt(src, J.BringRange + 2.0) then return notify(src, '유치장 접수 데스크에서 할 수 있어요.', 'error') end
    if not target or not Jailed[target] then return notify(src, '구금된 사람이 아니에요.', 'error') end
    release(target, nameOf(P))
    notify(src, ('%s 님을 풀어 줬어요.'):format(nameOf(QBCore.Functions.GetPlayer(target))), 'success')
    print(('[bnd_police] %s → %s 풀어 줌'):format(GetPlayerName(src), GetPlayerName(target)))
end)

-- 경찰: 일찍 풀어 주기  /unjail 번호
QBCore.Commands.Add('unjail', '구금된 사람을 일찍 풀어 주기 (경찰)', { { name = '번호', help = '서버 번호 (PID)' } }, true, function(src, args)
    local P = QBCore.Functions.GetPlayer(src)
    if not dutyCop(P) then return notify(src, '출근한 경찰만 쓸 수 있어요.', 'error') end
    local t = tonumber(args[1])
    if not t or not Jailed[t] then return notify(src, '구금된 사람이 아니에요.', 'error') end
    release(t, nameOf(P))
    notify(src, '풀어 줬어요.', 'success')
end)

-- 목록 (경찰청 앱 등에서)
exports('GetJailed', function()
    local out, now = {}, os.time()
    for s, r in pairs(Jailed) do
        out[#out + 1] = { src = s, name = nameOf(QBCore.Functions.GetPlayer(s)), left = math.max(0, r.untilT - now), reason = r.reason, officer = r.officer, minutes = r.minutes }
    end
    table.sort(out, function(a, b) return a.left < b.left end)
    return out
end)
exports('Release', function(src, by) if Jailed[tonumber(src)] then release(tonumber(src), by) return true end return false end)
exports('IsJailed', function(src) return Jailed[tonumber(src)] ~= nil end)

-- 관리자: 자리 저장  /jailpoint booking | cell 번호 | release
QBCore.Commands.Add('jailpoint', '유치장 자리를 내 위치로 저장 (관리자)', {
    { name = '종류', help = 'booking (접수 데스크) · cell (유치장 칸) · release (풀려나는 곳)' },
    { name = '번호', help = 'cell 일 때 몇 번 칸 (1~' .. #J.Cells .. ') · booking 일 때 1 미션로우 · 2 이상 다른 경찰서 (비우면 1)' },
}, false, function(src, args)
    local kind, n = args[1], tonumber(args[2])
    if kind ~= 'booking' and kind ~= 'cell' and kind ~= 'release' then return notify(src, '예: /jailpoint booking · /jailpoint cell 1 · /jailpoint release', 'primary') end
    if kind == 'cell' and (not n or n < 1 or n > #J.Cells) then return notify(src, ('칸 번호는 1~%d 예요.'):format(#J.Cells), 'error') end
    local other = kind == 'booking' and n and n > 1 and n - 1 or nil   -- booking 2 = OtherBookings 1
    if other and not (J.OtherBookings or {})[other] then return notify(src, ('접수 자리는 1~%d 예요.'):format(#(J.OtherBookings or {}) + 1), 'error') end
    local ped = GetPlayerPed(src)
    local p, w = GetEntityCoords(ped), GetEntityHeading(ped)
    local path = other and ('Jail.OtherBookings.%d'):format(other) or kind == 'booking' and 'Jail.Booking' or kind == 'release' and 'Jail.Release' or ('Jail.Cells.%d'):format(n)
    local val = { x = p.x, y = p.y, z = p.z }
    if kind ~= 'booking' then val.w = w end
    local ok = GetResourceState('bnd_dev') == 'started' and pcall(function() return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), path, val) end)
    if not ok then
        local v = val.w and vector4(val.x, val.y, val.z, val.w) or vector3(val.x, val.y, val.z)
        if other then J.OtherBookings[other] = v elseif kind == 'booking' then J.Booking = v elseif kind == 'release' then J.Release = v else J.Cells[n] = v end
        TriggerClientEvent('bnd_police:client:jailPoint', -1, other and 'other' or kind, other or n, val)
        notify(src, '저장은 안 되고 서버를 끌 때까지만 바뀌어요. (bnd_dev 를 켜 주세요)', 'error')
    end
    notify(src, ('%s 자리를 지금 위치로 바꿨어요.'):format(other and (other + 1 .. '번 접수 데스크') or kind == 'booking' and '접수 데스크' or kind == 'release' and '풀려나는 곳' or (n .. '번 유치장 칸')), 'success')
    print(('[bnd_police] %s 님이 %s = %.2f, %.2f, %.2f, %.1f'):format(GetPlayerName(src), path, val.x, val.y, val.z, val.w or 0))
end, 'admin')
