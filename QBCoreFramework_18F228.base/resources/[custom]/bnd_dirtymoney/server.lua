local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local WashLocks = {}
local PlayerWashCooldown = {}

--------------------------------------------------------------------------------
-- 도우미 함수
--------------------------------------------------------------------------------
local function commas(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    local r = s:reverse():gsub('(%d%d%d)', '%1,'):reverse()
    if r:sub(1, 1) == ',' then r = r:sub(2) end
    return r
end

local function notify(src, msg, kind)
    TriggerClientEvent('QBCore:Notify', src, msg, kind or 'primary', 5000)
end

local function v3(p)
    return vector3(p.x + 0.0, p.y + 0.0, p.z + 0.0)
end

local function near(src, pos, dist)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    return #(GetEntityCoords(ped) - v3(pos)) <= (dist or 4.5)
end

local function isPolice(P)
    local j = P and P.PlayerData and P.PlayerData.job
    if not j then return false end
    if j.type == 'leo' then return true end
    for _, jname in ipairs(Config.PoliceJobs or { 'police' }) do
        if j.name == jname then return true end
    end
    return false
end

local function isRestrainedOrDown(P)
    local m = P and P.PlayerData and P.PlayerData.metadata or {}
    return m.ishandcuffed == true or m.isdead == true or m.inlaststand == true
end

local function getItemInfo(name)
    if not name or name == '' then return nil end
    local shared = QBCore and QBCore.Shared and QBCore.Shared.Items
    if shared then
        return shared[name] or shared[name:lower()]
    end
    return nil
end

--------------------------------------------------------------------------------
-- black_money 아이템 자동 등록 (items.lua 미등록 시에도 즉시 작동)
--------------------------------------------------------------------------------
local function ensureDirtyItemRegistered()
    if not Config.AutoRegisterItem then return end
    for _, cfg in ipairs(Config.DirtyItems or {}) do
        local itemName = cfg.name
        if itemName and not getItemInfo(itemName) then
            local isMain = itemName == Config.ItemName
            local def = {
                name = itemName,
                label = isMain and (Config.ItemLabel or '검은돈') or (cfg.label or itemName),
                weight = 0,
                type = 'item',
                image = isMain and 'black_cash.png' or 'black_money.png',
                unique = false,
                useable = false,
                shouldClose = false,
                combinable = nil,
                description = isMain and ('출처를 알 수 없는 돈다발이에요. 1개 = %s원 · 언더그라운드 세탁기에서 세탁해야 써요.'):format(commas(Config.BundleValue or 100000))
                    or '출처를 알 수 없는 불법 자금이에요. 언더그라운드 세탁기에서 세탁해야 써요.',
            }
            if QBCore and QBCore.Shared and QBCore.Shared.Items then
                QBCore.Shared.Items[itemName] = def
            end
            pcall(function()
                exports['qb-core']:AddItem(itemName, def)
            end)
        end
    end
end

CreateThread(function()
    Wait(300)
    ensureDirtyItemRegistered()
end)

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    ensureDirtyItemRegistered()
    SetTimeout(1200, function()
        for _, P in pairs(QBCore.Functions.GetQBPlayers()) do
            local s = P.PlayerData and P.PlayerData.source
            if s then
                TriggerClientEvent('bnd_dirtymoney:client:syncBalance', s, GetDirtyMoney(s))
            end
        end
    end)
end)

--------------------------------------------------------------------------------
-- 핵심 검은돈 조회 · 지급 · 차감 · 설정 함수 (Export 제공)
--------------------------------------------------------------------------------
function GetDirtyBreakdown(src)
    ensureDirtyItemRegistered()
    local total = 0
    local breakdown = {}
    if GetResourceState('qb-inventory') ~= 'started' then
        return 0, breakdown
    end

    for _, cfg in ipairs(Config.DirtyItems or {}) do
        local info = getItemInfo(cfg.name)
        if info then
            local count = 0
            local okc, c = pcall(function()
                return exports['qb-inventory']:GetItemCount(src, cfg.name)
            end)
            if okc and type(c) == 'number' and c > 0 then
                count = c
            end

            if count > 0 then
                local itemTotal = 0
                if cfg.useWorth then
                    local okItems, invItems = pcall(function()
                        return exports['qb-inventory']:GetItemsByName(src, cfg.name)
                    end)
                    if okItems and type(invItems) == 'table' and #invItems > 0 then
                        for _, slotItem in ipairs(invItems) do
                            local amt = tonumber(slotItem.amount) or 1
                            local worth = slotItem.info and tonumber(slotItem.info.worth)
                            if worth and worth > 0 then
                                itemTotal = itemTotal + (worth * amt)
                            else
                                itemTotal = itemTotal + ((cfg.unitValue or 50000) * amt)
                            end
                        end
                    else
                        itemTotal = count * (cfg.unitValue or 50000)
                    end
                else
                    itemTotal = count * (cfg.unitValue or 1)
                end

                total = total + itemTotal
                breakdown[#breakdown + 1] = {
                    name = cfg.name,
                    label = cfg.label,
                    count = count,
                    unitValue = cfg.unitValue or 1,
                    useWorth = cfg.useWorth == true,
                    total = itemTotal,
                }
            end
        end
    end

    return math.floor(total), breakdown
end

function GetDirtyMoney(src)
    local total = GetDirtyBreakdown(src)
    return total
end

function HasDirtyMoney(src, amount)
    local need = math.floor(tonumber(amount) or 0)
    if need <= 0 then return true end
    return GetDirtyMoney(src) >= need
end

local function pushBalance(src)
    if not src or not GetPlayerName(src) then return end
    TriggerClientEvent('bnd_dirtymoney:client:syncBalance', src, GetDirtyMoney(src))
end

function AddDirtyMoney(src, amount, reason)
    ensureDirtyItemRegistered()
    local amt = math.floor(tonumber(amount) or 0)
    if amt <= 0 then return false end
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return false end

    local itemName = Config.ItemName or 'black_cash'
    local info = getItemInfo(itemName)
    if not info or GetResourceState('qb-inventory') ~= 'started' then
        return false
    end

    -- 다발(Config.BundleValue)로 줘요. 끝돈은 캐릭터에 쌓아 뒀다가 한 다발이 되면 다발로
    local V = math.max(1, math.floor(Config.BundleValue or 100000))
    local change = math.max(0, math.floor(tonumber(P.PlayerData.metadata and P.PlayerData.metadata.bnd_dirty_change) or 0))
    local sum = amt + change
    local bundles = math.floor(sum / V)
    local left = sum - bundles * V

    if bundles > 0 then
        local ok, added = pcall(function()
            return exports['qb-inventory']:AddItem(src, itemName, bundles, false, nil, reason or 'bnd_dirtymoney:add')
        end)
        if not ok or added == false then
            return false
        end
        pcall(function()
            TriggerClientEvent('qb-inventory:client:ItemBox', src, info, 'add', bundles)
        end)
    end
    P.Functions.SetMetaData('bnd_dirty_change', left)
    if bundles == 0 then
        notify(src, ('검은돈 끝돈 %s원이 쌓였어요. (모두 %s원 · %s원이 되면 검은돈 1다발)'):format(commas(amt), commas(left), commas(V)), 'primary')
    end
    pushBalance(src)
    return true
end

function RemoveDirtyMoney(src, amount, reason)
    ensureDirtyItemRegistered()
    local remaining = math.floor(tonumber(amount) or 0)
    if remaining <= 0 then return true, 0 end
    local removedValue = 0
    if GetDirtyMoney(src) < remaining then return false end
    if GetResourceState('qb-inventory') ~= 'started' then return false end

    for _, cfg in ipairs(Config.DirtyItems or {}) do
        if remaining <= 0 then break end
        local info = getItemInfo(cfg.name)
        if info then
            if cfg.useWorth then
                local okItems, invItems = pcall(function()
                    return exports['qb-inventory']:GetItemsByName(src, cfg.name)
                end)
                if okItems and type(invItems) == 'table' then
                    for _, slotItem in ipairs(invItems) do
                        if remaining <= 0 then break end
                        local amt = tonumber(slotItem.amount) or 1
                        local worth = (slotItem.info and tonumber(slotItem.info.worth)) or (cfg.unitValue or 50000)
                        if worth <= 0 then worth = cfg.unitValue or 50000 end
                        local needUnits = math.min(amt, math.ceil(remaining / worth))
                        if needUnits > 0 then
                            local removed = exports['qb-inventory']:RemoveItem(src, cfg.name, needUnits, slotItem.slot, reason or 'bnd_dirtymoney:remove')
                            if removed then
                                remaining = remaining - (needUnits * worth)
                                removedValue = removedValue + needUnits * worth
                                pcall(function()
                                    TriggerClientEvent('qb-inventory:client:ItemBox', src, info, 'remove', needUnits)
                                end)
                            end
                        end
                    end
                end
            else
                local unitVal = cfg.unitValue or 1
                local count = exports['qb-inventory']:GetItemCount(src, cfg.name) or 0
                if count > 0 then
                    local needUnits = math.min(count, math.ceil(remaining / unitVal))
                    if needUnits > 0 then
                        local removed = exports['qb-inventory']:RemoveItem(src, cfg.name, needUnits, false, reason or 'bnd_dirtymoney:remove')
                        if removed then
                            remaining = remaining - (needUnits * unitVal)
                            removedValue = removedValue + needUnits * unitVal
                            pcall(function()
                                TriggerClientEvent('qb-inventory:client:ItemBox', src, info, 'remove', needUnits)
                            end)
                        end
                    end
                end
            end
        end
    end

    pushBalance(src)
    return remaining <= 0, removedValue   -- 두 번째 값: 실제로 빠진 값 (다발이라 요청보다 많을 수 있어요)
end

function SetDirtyMoney(src, amount, reason)
    local target = math.max(0, math.floor(tonumber(amount) or 0))
    local cur = GetDirtyMoney(src)
    if cur == target then return true end
    if cur > target then
        return RemoveDirtyMoney(src, cur - target, reason or 'bnd_dirtymoney:set')
    else
        return AddDirtyMoney(src, target - cur, reason or 'bnd_dirtymoney:set')
    end
end

exports('GetDirtyMoney', GetDirtyMoney)
exports('GetDirtyBreakdown', GetDirtyBreakdown)
exports('HasDirtyMoney', HasDirtyMoney)
exports('AddDirtyMoney', AddDirtyMoney)
exports('RemoveDirtyMoney', RemoveDirtyMoney)
exports('SetDirtyMoney', SetDirtyMoney)

--------------------------------------------------------------------------------
-- 플레이어 접속 · 인벤토리 변동 시 HUD 동기화
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_dirtymoney:server:requestBalance', function()
    local src = source
    pushBalance(src)
end)

AddEventHandler('QBCore:Server:PlayerLoaded', function(P)
    local src = P and P.PlayerData and P.PlayerData.source
    if src then
        SetTimeout(600, function() pushBalance(src) end)
    end
end)

-- 주기적 잔액 동기화 (인벤토리 드랍/보관함 이동/거래 반영)
CreateThread(function()
    while true do
        Wait(3500)
        for _, P in pairs(QBCore.Functions.GetQBPlayers()) do
            local src = P.PlayerData and P.PlayerData.source
            if src then
                pushBalance(src)
            end
        end
    end
end)

--------------------------------------------------------------------------------
-- 개인 간 검은돈 직접 전달 (/검은돈전달)
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_dirtymoney:server:getTransferInfo', function(src, cb)
    local myPed = GetPlayerPed(src)
    if not myPed or myPed == 0 then return cb(nil) end
    local myPos = GetEntityCoords(myPed)
    local maxDist = Config.TransferMaxDistance or 4.0
    local nearby = {}

    for targetSrc, TP in pairs(QBCore.Functions.GetQBPlayers()) do
        if targetSrc ~= src then
            local tPed = GetPlayerPed(targetSrc)
            if tPed and tPed ~= 0 and #(myPos - GetEntityCoords(tPed)) <= maxDist then
                local ci = TP.PlayerData.charinfo or {}
                local name = ((ci.lastname or '') .. (ci.firstname or ''))
                if name == '' then name = GetPlayerName(targetSrc) or ('시민 #' .. targetSrc) end
                nearby[#nearby + 1] = {
                    src = targetSrc,
                    name = name,
                }
            end
        end
    end

    cb({
        balance = GetDirtyMoney(src),
        minAmount = Config.TransferMinAmount or 1000,
        maxAmount = Config.TransferMaxAmount or 100000000,
        nearby = nearby,
    })
end)

RegisterNetEvent('bnd_dirtymoney:server:transferDirty', function(targetSrc, amount)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    local tId = tonumber(targetSrc) or 0
    local TP = QBCore.Functions.GetPlayer(tId)
    if not P or not TP or src == tId then
        return notify(src, '전달할 대상을 찾을 수 없어요.', 'error')
    end

    if Player(src).state.dirtyLock then return notify(src, '추격전이 끝날 때까지 검은돈은 건넬 수 없어요.', 'error') end

    local myPed = GetPlayerPed(src)
    local tPed = GetPlayerPed(tId)
    if #(GetEntityCoords(myPed) - GetEntityCoords(tPed)) > ((Config.TransferMaxDistance or 4.0) + 1.5) then
        return notify(src, '상대방이 너무 멀리 떨어져 있어요.', 'error')
    end

    local amt = math.floor(tonumber(amount) or 0)
    local minAmt = Config.TransferMinAmount or 1000
    local maxAmt = Config.TransferMaxAmount or 100000000
    if amt < minAmt or amt > maxAmt then
        return notify(src, ('전달 금액은 %s원 ~ %s원 사이로 입력해 주세요.'):format(commas(minAmt), commas(maxAmt)), 'error')
    end

    if not HasDirtyMoney(src, amt) then
        return notify(src, '보유한 검은돈이 부족해요.', 'error')
    end

    local okRm, moved = RemoveDirtyMoney(src, amt, 'bnd_dirtymoney:transfer_out')
    if okRm and moved and moved > amt then amt = moved end   -- 다발이라 조금 더 빠졌으면 그만큼 건네요
    if not okRm then
        return notify(src, '검은돈 차감에 실패했어요.', 'error')
    end

    if not AddDirtyMoney(tId, amt, 'bnd_dirtymoney:transfer_in') then
        AddDirtyMoney(src, amt, 'bnd_dirtymoney:transfer_refund')
        return notify(src, '상대방 인벤토리 공간이 부족해 전달을 취소했어요.', 'error')
    end

    notify(src, ('검은돈 %s원을 건네주었어요.'):format(commas(amt)), 'success')
    notify(tId, ('검은돈 %s원을 받았어요.'):format(commas(amt)), 'success')
    TriggerClientEvent('bnd_dirtymoney:client:refreshUI', src)
end)

--------------------------------------------------------------------------------
-- 비밀 자금 세탁소 처리
--------------------------------------------------------------------------------
-- 세탁기 찾기: 'ug' = 언더그라운드 세탁기 (브로커 옆), 숫자 = Config.LaunderSpots
local function spotOf(idx)
    if idx == 'ug' then
        local U = Config.UndergroundWasher
        if not U or U.Enabled == false or GetResourceState('bnd_underground') ~= 'started' then return nil end
        local ok, c = pcall(function() return exports['bnd_underground']:GetWasher() end)
        if not ok or not c then return nil end
        return { name = U.Name or '언더그라운드 세탁기', coord = vector4(c.x, c.y, c.z, c.w or 0.0) }
    end
    return Config.LaunderSpots and Config.LaunderSpots[tonumber(idx) or 0]
end

-- 언더그라운드 평판 (낮을수록 악명이 높아요)
local function repOf(P)
    if not P then return 0, '일반' end
    local rep = tonumber(P.PlayerData.metadata and P.PlayerData.metadata.bnd_rep) or 0
    local name = rep <= -1000 and '극악' or rep <= -500 and '흉악' or rep <= -200 and '악명' or rep >= 600 and '존경' or rep >= 200 and '호평' or '일반'
    return rep, name
end

QBCore.Functions.CreateCallback('bnd_dirtymoney:server:getWasherInfo', function(src, cb)
    local total, breakdown = GetDirtyBreakdown(src)
    local now = os.time()
    local cdLeft = math.max(0, (PlayerWashCooldown[src] or 0) - now)
    local P = QBCore.Functions.GetPlayer(src)
    local rep, rankName = repOf(P)
    local modes = {}
    for k, m in pairs(Config.WashModes or {}) do
        modes[k] = { label = m.label, durationSec = m.durationSec, alertChance = m.alertChance, feePercent = Config.FeeFor(rep, m.feeExtra) }
    end
    cb({
        total = total,
        breakdown = breakdown,
        minAmount = Config.LaunderMinAmount or 100000,
        bundle = Config.BundleValue or 100000,
        change = P and math.floor(tonumber(P.PlayerData.metadata.bnd_dirty_change) or 0) or 0,
        alertThreshold = Config.AlertThreshold or 300000,
        cooldownLeft = cdLeft,
        modes = modes,
        rep = rep, rank = rankName,
        baseFee = Config.LaunderFee.Base, minFee = Config.LaunderFee.Min,
    })
end)

QBCore.Functions.CreateCallback('bnd_dirtymoney:server:startWash', function(src, cb, spotIdx, modeKey, amount)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return cb(false, '플레이어 정보를 찾을 수 없어요.') end

    if not Config.AllowPoliceLaunder and isPolice(P) then
        return cb(false, '경찰 직업은 불법 자금 세탁기를 이용할 수 없어요.')
    end

    if Player(src).state.dirtyLock then return cb(false, '추격전이 끝날 때까지 검은돈은 세탁할 수 없어요.') end

    local spot = spotOf(spotIdx)
    if not spot or not near(src, spot.coord, 5.0) then
        return cb(false, '자금 세탁기 가까이에서 이용해 주세요.')
    end

    local mode = Config.WashModes and Config.WashModes[modeKey]
    if not mode then
        return cb(false, '올바르지 않은 세탁 모드예요.')
    end

    if WashLocks[src] then
        return cb(false, '이미 세탁기를 가동하고 있어요.')
    end

    local now = os.time()
    if (PlayerWashCooldown[src] or 0) > now then
        return cb(false, ('세탁기 냉각 중이에요. %d초 뒤에 다시 이용해 주세요.'):format(PlayerWashCooldown[src] - now))
    end

    local dirtyTotal = GetDirtyMoney(src)
    local amt = math.floor(tonumber(amount) or 0)
    if amt <= 0 or amt > dirtyTotal then
        amt = dirtyTotal
    end

    local minAmt = Config.LaunderMinAmount or 10000
    if amt < minAmt then
        return cb(false, ('최소 %s원 이상의 검은돈이 필요해요.'):format(commas(minAmt)))
    end

    WashLocks[src] = {
        spotIdx = spotIdx,
        modeKey = modeKey,
        amount = amt,
        startedAt = now,
    }

    cb(true, {
        durationSec = mode.durationSec or 15,
        label = mode.label or '자금 세탁',
        amount = amt,
    })
end)

RegisterNetEvent('bnd_dirtymoney:server:finishWash', function(cancelled)
    local src = source
    local lock = WashLocks[src]
    WashLocks[src] = nil
    if not lock then return end

    if cancelled then
        return notify(src, '자금 세탁을 취소했어요.', 'primary')
    end

    local P = QBCore.Functions.GetPlayer(src)
    local spot = spotOf(lock.spotIdx)
    local mode = Config.WashModes and Config.WashModes[lock.modeKey]
    if not P or not spot or not mode then return end

    if not near(src, spot.coord, 6.5) then
        return notify(src, '세탁기에서 너무 멀어져 세탁이 중단되었어요.', 'error')
    end

    local amt = lock.amount
    local okRm, removed = RemoveDirtyMoney(src, amt, 'bnd_dirtymoney:wash')
    if not okRm then
        return notify(src, '보유한 검은돈이 부족해 세탁에 실패했어요.', 'error')
    end
    amt = math.max(amt, tonumber(removed) or amt)   -- 다발 단위로 빠진 실제 값으로 계산해요

    local feePct = Config.FeeFor((repOf(P)), mode.feeExtra)
    local cleanCash = math.floor(amt * (100 - feePct) / 100)
    P.Functions.AddMoney('cash', cleanCash, 'bnd_dirtymoney:wash_payout')
    PlayerWashCooldown[src] = os.time() + (Config.LaunderCooldown or 30)

    notify(src, ('검은돈 %s원 세탁 완료! 깨끗한 현금 %s원(수수료 %d%%)을 회수했어요.'):format(
        commas(amt), commas(cleanCash), feePct
    ), 'success')

    -- 대량 세탁 시 경찰 신고 확률 판정
    if amt >= (Config.AlertThreshold or 300000) then
        local chance = tonumber(mode.alertChance) or 0
        if chance > 0 and math.random(1, 100) <= chance then
            if GetResourceState('bnd_police') == 'started' then
                pcall(function()
                    exports['bnd_police']:TrackSuspect(
                        src,
                        '🚨 불법 자금 세탁 의심 신고 · ' .. (spot.name or '비밀 세탁소'),
                        ('대량의 오염 지폐(%s원) 세탁 정황이 포착되었어요!'):format(commas(amt)),
                        Config.PoliceTrackSeconds or 180
                    )
                end)
            end
            notify(src, '⚠️ 세탁기 경보 센서가 작동해 경찰에 위치가 노출되었어요!', 'error')
        end
    end
end)

--------------------------------------------------------------------------------
-- 경찰 검은돈 압수 기능 (Export + 명령어)
--------------------------------------------------------------------------------
function ConfiscateDirtyMoney(copSrc, targetSrc)
    local Cop = QBCore.Functions.GetPlayer(copSrc)
    local Target = QBCore.Functions.GetPlayer(targetSrc)
    if not Cop or not Target then return false, '대상 플레이어를 찾을 수 없어요.' end

    if not isPolice(Cop) then
        return false, '경찰 직업만 검은돈을 압수할 수 있어요.'
    end
    if Cop.PlayerData.job and Cop.PlayerData.job.onduty == false then
        return false, '출근 상태에서만 압수할 수 있어요.'
    end

    local copPed = GetPlayerPed(copSrc)
    local tgtPed = GetPlayerPed(targetSrc)
    if #(GetEntityCoords(copPed) - GetEntityCoords(tgtPed)) > (Config.SeizeDistance or 4.0) then
        return false, '대상과 너무 멀리 떨어져 있어요.'
    end

    if Config.SeizeRequireRestrained and not isRestrainedOrDown(Target) then
        return false, '수갑이 채워졌거나 제압된 대상에게만 검은돈을 압수할 수 있어요.'
    end

    local dirtyAmt = GetDirtyMoney(targetSrc)
    if dirtyAmt <= 0 then
        return false, '대상이 소지한 검은돈이 없어요.'
    end

    if not RemoveDirtyMoney(targetSrc, dirtyAmt, 'bnd_dirtymoney:police_seize') then
        return false, '검은돈 압수 처리에 실패했어요.'
    end
    -- 압수한 검은돈을 경찰 가방으로 (못 넣으면 용의자에게 돌려줘요)
    if Config.SeizeToOfficerBag then
        if not AddDirtyMoney(copSrc, dirtyAmt, 'bnd_dirtymoney:police_seize') then
            AddDirtyMoney(targetSrc, dirtyAmt, 'bnd_dirtymoney:seize_undo')
            return false, '가방에 검은돈을 넣을 수 없어요. (가방을 비우고 다시 해 주세요)'
        end
        notify(copSrc, ('검은돈 %s원을 압수해서 가방에 넣었어요. 경찰서 데스크 › 압수품 판매에서 팔 수 있어요.'):format(commas(dirtyAmt)), 'success')
    end

    local bonusPct = tonumber(Config.SeizeOfficerBonusPercent) or 0
    local bonus = math.floor(dirtyAmt * bonusPct / 100)
    if bonus > 0 then
        Cop.Functions.AddMoney('bank', bonus, 'bnd_dirtymoney:seize_bonus')
        notify(copSrc, ('용의자에게서 검은돈 %s원을 압수했어요! (압수 포상금 %s원 계좌 지급)'):format(
            commas(dirtyAmt), commas(bonus)
        ), 'success')
    elseif not Config.SeizeToOfficerBag then
        notify(copSrc, ('용의자에게서 검은돈 %s원을 전액 압수했어요!'):format(commas(dirtyAmt)), 'success')
    end

    notify(targetSrc, ('경찰에게 소지 중이던 검은돈 %s원을 압수당했어요!'):format(commas(dirtyAmt)), 'error')
    return true, dirtyAmt
end

exports('ConfiscateDirtyMoney', ConfiscateDirtyMoney)

RegisterNetEvent('bnd_dirtymoney:server:seizeNearest', function(targetSrc)
    local src = source
    local ok, res = ConfiscateDirtyMoney(src, tonumber(targetSrc) or 0)
    if not ok then
        notify(src, res, 'error')
    end
end)

QBCore.Commands.Add('검은돈압수', '제압된 용의자의 검은돈 압수 (경찰 전용)', {
    { name = '번호', help = '대상 서버 번호 (비우면 가장 가까운 용의자)' },
}, false, function(src, args)
    local targetSrc = tonumber(args[1])
    if not targetSrc then
        local myPos = GetEntityCoords(GetPlayerPed(src))
        local bestDist = (Config.SeizeDistance or 4.0) + 0.1
        for oSrc, _ in pairs(QBCore.Functions.GetQBPlayers()) do
            if oSrc ~= src then
                local d = #(myPos - GetEntityCoords(GetPlayerPed(oSrc)))
                if d < bestDist then
                    bestDist = d
                    targetSrc = oSrc
                end
            end
        end
    end
    if not targetSrc then
        return notify(src, '주변에 검은돈을 압수할 대상이 없어요.', 'error')
    end
    local ok, res = ConfiscateDirtyMoney(src, targetSrc)
    if not ok then
        notify(src, res, 'error')
    end
end)

--------------------------------------------------------------------------------
-- 관리자 명령어 (/검은돈지급, /검은돈차감, /dirtypoint)
--------------------------------------------------------------------------------
QBCore.Commands.Add('검은돈지급', '플레이어에게 검은돈 지급 (관리자)', {
    { name = '번호', help = '플레이어 서버 번호' },
    { name = '금액', help = '지급할 검은돈 (원)' },
}, false, function(src, args)
    local target = tonumber(args[1]) or src
    local amt = math.floor(tonumber(args[2]) or 0)
    if amt <= 0 then
        return notify(src, '사용법: /검은돈지급 [서버번호] [금액]', 'error')
    end
    if AddDirtyMoney(target, amt, 'bnd_dirtymoney:admin_give') then
        notify(src, ('#%d 플레이어에게 검은돈 %s원을 지급했어요.'):format(target, commas(amt)), 'success')
        if target ~= src then
            notify(target, ('관리자로부터 검은돈 %s원을 받았어요.'):format(commas(amt)), 'success')
        end
    else
        notify(src, '검은돈 지급에 실패했어요. 대상 번호나 인벤토리를 확인해 주세요.', 'error')
    end
end, 'admin')

QBCore.Commands.Add('검은돈차감', '플레이어의 검은돈 차감 (관리자)', {
    { name = '번호', help = '플레이어 서버 번호' },
    { name = '금액', help = '차감할 검은돈 (원)' },
}, false, function(src, args)
    local target = tonumber(args[1]) or src
    local amt = math.floor(tonumber(args[2]) or 0)
    if amt <= 0 then
        return notify(src, '사용법: /검은돈차감 [서버번호] [금액]', 'error')
    end
    if RemoveDirtyMoney(target, amt, 'bnd_dirtymoney:admin_remove') then
        notify(src, ('#%d 플레이어의 검은돈 %s원을 차감했어요.'):format(target, commas(amt)), 'success')
    else
        notify(src, '대상의 검은돈 잔액이 부족하거나 차감에 실패했어요.', 'error')
    end
end, 'admin')

QBCore.Commands.Add('dirtypoint', '비밀 자금 세탁기 위치를 지금 자리로 저장 (관리자)', {
    { name = '종류', help = 'launder' },
    { name = '번호', help = '세탁소 번호 (1~2)' },
}, false, function(src, args)
    local kind = tostring(args[1] or ''):lower()
    local idx = tonumber(args[2]) or 0
    local spot = Config.LaunderSpots and Config.LaunderSpots[idx]
    if kind ~= 'launder' or not spot then
        if Config.UndergroundWasher and Config.UndergroundWasher.Enabled ~= false then
            notify(src, '세탁기는 언더그라운드 브로커 옆에 있어요. /ugsetbroker 로 브로커를 옮기면 세탁기도 같이 옮겨져요.', 'primary')
        end
        for i, s in ipairs(Config.LaunderSpots or {}) do
            notify(src, ('%d · %s'):format(i, s.name))
        end
        return notify(src, '예: /dirtypoint launder 1', 'primary')
    end

    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local val = { x = c.x, y = c.y, z = c.z, w = h }
    spot.coord = vector4(c.x, c.y, c.z, h)

    local ok = GetResourceState('bnd_dev') == 'started' and pcall(function()
        return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), ('LaunderSpots.%d.coord'):format(idx), val)
    end)

    TriggerClientEvent('bnd_dirtymoney:client:updateSpot', -1, idx, val)
    notify(src, ok and ('%s 위치를 지금 자리로 저장했어요.'):format(spot.name) or '세탁기 위치를 임시 적용했어요.', 'success')
end, 'admin')
