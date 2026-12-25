local QBCore = exports['qb-core']:GetCoreObject()
local launderCooldowns = {}
local savedPoints = {}

-- points.json에서 저장된 좌표 불러오기
local function LoadSavedPoints()
    local raw = LoadResourceFile(GetCurrentResourceName(), 'points.json')
    local decoded = raw and json.decode(raw) or {}
    savedPoints = {}

    for key, defVec in pairs(Config.DefaultPoints) do
        local entry = decoded[key]
        if entry and entry.x and entry.y and entry.z then
            savedPoints[key] = vector4(tonumber(entry.x), tonumber(entry.y), tonumber(entry.z), tonumber(entry.w or 0.0))
        else
            savedPoints[key] = defVec
        end
    end
end

-- points.json에 현재 좌표 저장
local function SavePointsToFile()
    local serializable = {}
    for key, vec in pairs(savedPoints) do
        serializable[key] = {
            x = tonumber(string.format('%.2f', vec.x)),
            y = tonumber(string.format('%.2f', vec.y)),
            z = tonumber(string.format('%.2f', vec.z)),
            w = tonumber(string.format('%.2f', vec.w or 0.0))
        }
    end
    SaveResourceFile(GetCurrentResourceName(), 'points.json', json.encode(serializable, { indent = true }), -1)
end

AddEventHandler('onResourceStart', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    LoadSavedPoints()
end)

LoadSavedPoints()

-- 플레이어 시민 등급 및 출입 권한 검증 (관리자는 테스트 가능하도록 허용 옵션 포함)
local function GetCitizenGrade(Player)
    if not Player then return 0 end
    local PlayerData = Player.PlayerData or {}
    local job = PlayerData.job and PlayerData.job.name or nil

    -- 시민 등급의 단일 기준은 bnd_underground의 평판 시스템을 사용해요.
    -- 리소스가 아직 올라오지 않은 초기화 시점에는 기존 metadata를 보조값으로 사용합니다.
    if GetResourceState('bnd_underground') == 'started' then
        local ok, rep = pcall(function()
            return exports['bnd_underground']:GetRep(PlayerData.source)
        end)
        if ok and rep ~= nil then
            local okClass, class = pcall(function()
                return exports['bnd_underground']:ClassOf(rep, job)
            end)
            if okClass and class ~= nil then
                return tonumber(class) or 0
            end
        end
    end

    local meta = PlayerData.metadata or {}
    return tonumber(meta[Config.CitizenGradeMetaKey]) or 0
end

local function HasHideoutAccess(Player, src)
    if not Player then return false, '플레이어 데이터를 확인할 수 없습니다.' end
    local PlayerData = Player.PlayerData
    local grade = GetCitizenGrade(Player)

    if grade >= Config.RequiredCitizenGrade then
        return true, '인증 완료'
    end

    if Config.AllowAnyGangMember and PlayerData.gang and PlayerData.gang.name ~= 'none' then
        return true, '갱단 조직원 인증 완료'
    end

    if Config.RequiredAccessItem then
        local hasItem = exports['qb-inventory']:HasItem(src, Config.RequiredAccessItem, 1)
        if hasItem then
            return true, '보안 출입 카드 인증 완료'
        end
    end

    if src and (QBCore.Functions.HasPermission(src, 'admin') or QBCore.Functions.HasPermission(src, 'god') or IsPlayerAceAllowed(src, 'command')) then
        return true, '관리자 보안 우회 인증 완료'
    end

    return false, ('출입 거부: %d등급 시민 이상만 보안 게이트를 통과할 수 있습니다. (현재: %d등급)'):format(Config.RequiredCitizenGrade, grade)
end

local function GetDirtyMoneyAmount(Player)
    if not Player then return 0 end
    local src = Player.PlayerData.source
    return tonumber(exports['qb-inventory']:GetItemCount(src, Config.DirtyMoneyItem)) or 0
end

local function BuildHideoutPayload(Player, src)
    local allowed, _ = HasHideoutAccess(Player, src)
    local PlayerData = Player.PlayerData
    local meta = PlayerData.metadata or {}
    local grade = GetCitizenGrade(Player)
    local gang = PlayerData.gang or { name = 'none', label = '무소속', grade = { name = '없음', level = 0 } }

    return {
        authorized = allowed,
        playerName = (PlayerData.charinfo.firstname or '') .. ' ' .. (PlayerData.charinfo.lastname or ''),
        citizenGrade = grade,
        cash = PlayerData.money['cash'] or 0,
        dirtyMoney = GetDirtyMoneyAmount(Player),
        gang = {
            name = gang.name,
            label = gang.label,
            rank = gang.grade and gang.grade.name or '없음',
            isBoss = gang.isboss or false
        },
        gangCost = Config.GangCreation.Cost,
        launderConfig = Config.Launder,
        operations = (function()
            -- 파티 인원 + 작전마다 조건 (작전 모드가 ContractStatus 를 알려 주면 같이)
            local party = 1
            if GetResourceState('bnd_party') == 'started' then
                local okP, members = pcall(function() return exports.bnd_party:GetPartyMembers(src) end)
                if okP and type(members) == 'table' and #members > 0 then party = #members end
            end
            local list = {}
            for _, op in ipairs(Config.PveOperations) do
                local see = not op.hidden
                if see and op.resource and GetResourceState(op.resource) == 'started' then      -- 불법 사업체 작전은 그 사업체를 가진 갱단에게만 보여요 (모드에 CanSeeContract 가 있을 때)
                    local okC, can = pcall(function() return exports[op.resource]:CanSeeContract(src, op.id) end)
                    if okC and can == false then see = false end
                end
                if see then
                    local o = {}
                    for k, v in pairs(op) do o[k] = v end
                    local need = tonumber(op.minMembers) or 1
                    local rows = { { label = ('파티 %d명 이상'):format(need), ok = party >= need, text = ('지금 %d명'):format(party) } }
                    if op.resource then
                        if GetResourceState(op.resource) ~= 'started' then
                            rows[#rows + 1] = { label = '작전 준비', ok = false, text = '지금은 못 해요' }
                        else
                            local okS, extra = pcall(function() return exports[op.resource]:ContractStatus(src, op.id) end)
                            if okS and type(extra) == 'table' then for _, r in ipairs(extra) do rows[#rows + 1] = r end end
                        end
                    end
                    o.rows = rows
                    list[#list + 1] = o
                end
            end
            return list
        end)(),
        marketItems = (function()   -- qb-core 아이템에 없는 물건(지금은 hacking_device)은 사도 받을 수 없어서 숨겨요
            local list = {}
            for _, it in ipairs(Config.BlackMarketItems) do
                if QBCore.Shared.Items[it.id] and (Config.MarketMaterials or (it.cat or 'gear') == 'gear') then list[#list + 1] = it end
            end
            return list
        end)()
    }
end

-- 좌표 조회 콜백
QBCore.Functions.CreateCallback('bnd_hideout:server:GetPoints', function(_, cb)
    cb(savedPoints)
end)

-- 소굴 문 (bnd_portal 5번 access): 3등급 시민 · 조직원 · 관리자만 들어가요
--   습격 뒤 경찰 추격전 중이면 누구도 못 들어가요 (추격이 끝나거나 잡히면 풀려요)
local function inPursuit(src)
    if not Config.BlockDuringPursuit then return false end
    for _, c in ipairs(Config.PursuitChecks or {}) do
        if GetResourceState(c[1]) == 'started' then
            local ok, r = pcall(function()
                local res = exports[c[1]]
                return res[c[2]](res, src)
            end)
            if ok and r == true then return true end
        end
    end
    return false
end
exports('CanEnter', function(src)
    if inPursuit(src) then return false, '경찰에게 쫓기는 중에는 언더그라운드에 들어갈 수 없어요. 추격을 따돌린 뒤에 오세요.' end
    local ok = HasHideoutAccess(QBCore.Functions.GetPlayer(src), src)
    return ok == true
end)

-- 다른 언더그라운드 시스템이 공장지대 소굴의 한실장 위치를 사용할 수 있게 공개해요.
exports('GetGangPoint', function()
    return savedPoints.gang
end)
-- NPC 자리 ('gang' 한실장 · 'pve' 강실장 · 'market' 장씨): bnd_underground 가 습격 · 장물 · 갱단 신청 거리 확인에 써요
exports('GetPoint', function(key)
    return savedPoints[key]
end)

-- 출입 권한 콜백
QBCore.Functions.CreateCallback('bnd_hideout:server:CheckAccess', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    local allowed, reason = HasHideoutAccess(Player, source)
    cb(allowed, reason)
end)

-- 소굴 데이터 조회 콜백
QBCore.Functions.CreateCallback('bnd_hideout:server:GetHideoutData', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then
        cb({ authorized = false })
        return
    end
    cb(BuildHideoutPayload(Player, source))
end)

-- 관리자 명령어: /hideoutpoint center | gang | pve | launder | market
QBCore.Commands.Add('hideoutpoint', '언더그라운드 중심 및 NPC 위치 설정 (center | gang | pve | launder | market)', {
    { name = 'target', help = 'center, gang(한실장), pve(강실장), launder(진사장), market(장씨)' }
}, true, function(source, args)
    local target = tostring(args[1] or ''):lower()
    local validTargets = {
        center = '소굴 중심(울타리/게이트/프롭 기준점)',
        gang = '조직 브로커(한실장)',
        pve = 'PVE 작전관(강실장)',
        launder = '자금 세탁책(진사장)',
        market = '암시장 무기상(장씨)'
    }

    if not validTargets[target] then
        TriggerClientEvent('QBCore:Notify', source, '사용법: /hideoutpoint [center | gang | pve | launder | market]', 'error')
        return
    end

    local ped = GetPlayerPed(source)
    local coords = GetEntityCoords(ped)
    local heading = GetEntityHeading(ped)

    savedPoints[target] = vector4(coords.x, coords.y, coords.z, heading)
    SavePointsToFile()

    TriggerClientEvent('bnd_hideout:client:UpdatePoints', -1, savedPoints)
    TriggerClientEvent('QBCore:Notify', source, ('[%s] 좌표가 현재 위치로 저장되었습니다.'):format(validTargets[target]), 'success')
end, 'admin')

-- 1. 갱단 창설 이벤트
RegisterNetEvent('bnd_hideout:server:CreateGang', function(data)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local allowed, reason = HasHideoutAccess(Player, src)
    if not allowed then
        TriggerClientEvent('QBCore:Notify', src, reason, 'error')
        return
    end

    -- 갱단 키는 bnd_underground 가 자동으로 만들어요 → 이름만 받아요
    local gangLabel = tostring(data.gangLabel or ''):gsub('^%s*(.-)%s*$', '%1')

    if (utf8.len(gangLabel) or #gangLabel) < 2 then
        TriggerClientEvent('QBCore:Notify', src, '갱단 이름을 2글자 이상 넣어 주세요.', 'error')
        return
    end

    if Player.PlayerData.gang and Player.PlayerData.gang.name ~= 'none' then
        TriggerClientEvent('QBCore:Notify', src, '이미 소속된 갱단이 있습니다.', 'error')
        return
    end

    -- 창설은 bnd_underground 가 맡아요: 평판(흉악 이하) · 창설 비용 · 방송국 창설 기사 · qb-core 에 갱단 등록까지
    -- (예전처럼 여기서 바로 만들면 평판 확인도 없고, 서버 재시작하면 갱단이 사라졌어요)
    if GetResourceState('bnd_underground') ~= 'started' then
        TriggerClientEvent('QBCore:Notify', src, '지금은 갱단을 만들 수 없어요. (bnd_underground 꺼짐)', 'error')
        return
    end
    local ok, applied = pcall(function() return exports['bnd_underground']:ApplyGang(src, gangLabel) end)
    if not ok then
        TriggerClientEvent('QBCore:Notify', src, '갱단 창설 신청 중 오류가 났어요.', 'error')
        return
    end
    TriggerClientEvent('bnd_hideout:client:SyncData', src, BuildHideoutPayload(Player, src))
end)

-- 2. 갱단 조직원 초대 이벤트
RegisterNetEvent('bnd_hideout:server:InviteMember', function(data)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local gang = Player.PlayerData.gang
    if not gang or gang.name == 'none' or not gang.isboss then
        TriggerClientEvent('QBCore:Notify', src, '갱단 보스 권한이 필요합니다.', 'error')
        return
    end

    local targetId = tonumber(data.targetId)
    local TargetPlayer = targetId and QBCore.Functions.GetPlayer(targetId) or nil
    if not TargetPlayer then
        TriggerClientEvent('QBCore:Notify', src, '해당 서버 ID의 시민을 찾을 수 없습니다.', 'error')
        return
    end

    if GetResourceState('bnd_group') == 'started' then   -- 갱단과 사업체 중 하나만
        local okC, conflict = pcall(function() return exports['bnd_group']:GroupConflict(targetId, 'gang') end)
        if okC and conflict then return TriggerClientEvent('QBCore:Notify', src, '상대가 사업체에 다니고 있어서 영입할 수 없어요.', 'error') end
    end
    TargetPlayer.Functions.SetGang(gang.name, 0)
    TriggerClientEvent('QBCore:Notify', src, ('ID %d 시민을 [%s] 조직원으로 영입했습니다.'):format(targetId, gang.label), 'success')
    TriggerClientEvent('QBCore:Notify', targetId, ('[%s] 조직에 영입되었습니다.'):format(gang.label), 'success')
    TriggerClientEvent('bnd_hideout:client:SyncData', src, BuildHideoutPayload(Player, src))
end)

-- 3. PVE 작전 브리핑 개시 (bnd_pve 연동)
RegisterNetEvent('bnd_hideout:server:StartPveBriefing', function(data)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local allowed, reason = HasHideoutAccess(Player, src)
    if not allowed then
        TriggerClientEvent('QBCore:Notify', src, reason, 'error')
        return
    end

    local opId = tostring(data.opId or '')
    local selectedOp = nil
    for _, op in ipairs(Config.PveOperations) do
        if op.id == opId then
            selectedOp = op
            break
        end
    end

    if not selectedOp or selectedOp.hidden then
        TriggerClientEvent('QBCore:Notify', src, '유효하지 않은 작전입니다.', 'error')
        return
    end

    -- 다른 모드가 맡는 작전 (예: bnd_raid 에이전시 본부 털기)
    if selectedOp.resource then
        if GetResourceState(selectedOp.resource) ~= 'started' then
            TriggerClientEvent('QBCore:Notify', src, '지금은 이 작전을 할 수 없어요.', 'error')
            return
        end
        local okR, done, err = pcall(function() return exports[selectedOp.resource]:AssignHeistContract(src, selectedOp.id) end)
        if not okR or not done then
            TriggerClientEvent('QBCore:Notify', src, (okR and err) or '작전을 배정하지 못했어요.', 'error')
        end
        return
    end

    if GetResourceState('bnd_pve') ~= 'started' then
        TriggerClientEvent('QBCore:Notify', src, '지금은 작전이 없어요. (bnd_pve 꺼짐)', 'error')
        return
    end

    -- 필요 인원: 파티 인원 기준 (bnd_party 가 없거나 파티가 없으면 1명)
    local need = tonumber(selectedOp.minMembers) or 1
    if need > 1 then
        local count = 1
        if GetResourceState('bnd_party') == 'started' then
            local okP, members = pcall(function() return exports.bnd_party:GetPartyMembers(src) end)
            if okP and type(members) == 'table' then count = #members end
        end
        if count < need then
            TriggerClientEvent('QBCore:Notify', src, ('이 작전은 파티 %d명 이상이 필요해요. (지금 %d명 · F7 파티)'):format(need, count), 'error')
            return
        end
    end

    local ok, done, err = pcall(function() return exports.bnd_pve:AssignHeistContract(src, selectedOp.siteId) end)
    if not ok or not done then
        TriggerClientEvent('QBCore:Notify', src, (ok and err) or '작전을 배정하지 못했어요. 잠시 뒤 다시 시도해 주세요.', 'error')
        return
    end
    TriggerClientEvent('QBCore:Notify', src, ('[%s] 작전 브리핑이 전송되었습니다. GPS 좌표를 확인하세요.'):format(selectedOp.title), 'success')
end)

-- 4. 검은돈 세탁 이벤트 (bnd_dirtymoney 연동)
RegisterNetEvent('bnd_hideout:server:LaunderMoney', function(data)
    local src = source
    -- 소굴 세탁은 없앴어요. 검은돈 세탁은 언더그라운드 브로커 옆 세탁기(bnd_dirtymoney)에서만 해요.
    if true then
        TriggerClientEvent('QBCore:Notify', src, '검은돈 세탁은 언더그라운드 세탁기에서만 할 수 있어요.', 'error')
        return
    end
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local allowed, reason = HasHideoutAccess(Player, src)
    if not allowed then
        TriggerClientEvent('QBCore:Notify', src, reason, 'error')
        return
    end

    local now = os.time()
    if launderCooldowns[src] and now < launderCooldowns[src] then
        local remain = launderCooldowns[src] - now
        TriggerClientEvent('QBCore:Notify', src, ('세탁기 냉각 중입니다. %d초 후 다시 시도하세요.'):format(remain), 'error')
        return
    end

    local amount = math.floor(tonumber(data.amount) or 0)
    if amount < Config.Launder.MinAmount or amount > Config.Launder.MaxAmount then
        TriggerClientEvent('QBCore:Notify', src, ('세탁 가능 범위는 $%d ~ $%d 입니다.'):format(Config.Launder.MinAmount, Config.Launder.MaxAmount), 'error')
        return
    end

    local currentDirty = GetDirtyMoneyAmount(Player)
    if currentDirty < amount then
        TriggerClientEvent('QBCore:Notify', src, '보유한 검은돈이 부족합니다.', 'error')
        return
    end

    if not exports['qb-inventory']:RemoveItem(src, Config.DirtyMoneyItem, amount, nil, nil, 'bnd-hideout-launder') then
        TriggerClientEvent('QBCore:Notify', src, '검은돈 차감 처리에 실패했습니다.', 'error')
        return
    end

    local fee = math.floor(amount * (Config.Launder.FeePercent / 100))
    local cleanCash = amount - fee
    Player.Functions.AddMoney('cash', cleanCash, 'bnd-hideout-launder')
    launderCooldowns[src] = now + Config.Launder.CooldownSeconds

    TriggerClientEvent('QBCore:Notify', src, ('세탁 완료: 검은돈 $%d → 깨끗한 현금 $%d (수수료 %d%%)'):format(amount, cleanCash, Config.Launder.FeePercent), 'success')
    TriggerClientEvent('bnd_hideout:client:SyncData', src, BuildHideoutPayload(Player, src))
end)

-- 5. 암시장 물품 구매 이벤트
RegisterNetEvent('bnd_hideout:server:BuyBlackMarketItem', function(data)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local allowed, reason = HasHideoutAccess(Player, src)
    if not allowed then
        TriggerClientEvent('QBCore:Notify', src, reason, 'error')
        return
    end

    local itemId = tostring(data.itemId or '')
    local selectedItem = nil
    for _, item in ipairs(Config.BlackMarketItems) do
        if item.id == itemId then
            selectedItem = item
            break
        end
    end

    if not selectedItem or not QBCore.Shared.Items[selectedItem.id] then
        TriggerClientEvent('QBCore:Notify', src, '암시장 목록에 없는 품목입니다.', 'error')
        return
    end

    -- 개수: 여러 개 살 수 있는 분류만 Config.MarketBulk 개까지
    local qty = 1
    for _, c in ipairs(Config.MarketCats) do
        if c.id == (selectedItem.cat or 'gear') and c.bulk then qty = math.max(1, math.min(Config.MarketBulk, math.floor(tonumber(data.qty) or 1))) end
    end
    if (selectedItem.cat or 'gear') ~= 'gear' and not Config.MarketMaterials then
        TriggerClientEvent('QBCore:Notify', src, '제작 재료는 이제 안 팔아요. 강실장의 소탕 작전에서 구하세요.', 'error')
        return
    end
    local total = selectedItem.price * qty

    -- 가방이 꽉 찼으면 돈을 빼기 전에 멈춰요
    local okC, can = pcall(function() return exports['qb-inventory']:CanAddItem(src, selectedItem.id, qty) end)
    if okC and not can then
        TriggerClientEvent('QBCore:Notify', src, '가방이 꽉 차서 살 수 없어요.', 'error')
        return
    end

    if selectedItem.currency == 'dirty_money' and GetResourceState('bnd_dirtymoney') == 'started' then
        -- 검은돈 (검은돈 뭉치 · 거스름돈 포함, bnd_dirtymoney)
        local okR, removed = pcall(function() return exports['bnd_dirtymoney']:RemoveDirtyMoney(src, total, 'bnd-hideout-blackmarket') end)
        if not okR or not removed then
            TriggerClientEvent('QBCore:Notify', src, '검은돈이 부족합니다.', 'error')
            return
        end
    elseif selectedItem.currency == 'dirty_money' then
        if GetDirtyMoneyAmount(Player) < total then
            TriggerClientEvent('QBCore:Notify', src, '검은돈이 부족합니다.', 'error')
            return
        end
        if not exports['qb-inventory']:RemoveItem(src, Config.DirtyMoneyItem, total, nil, nil, 'bnd-hideout-blackmarket') then
            TriggerClientEvent('QBCore:Notify', src, '결제 처리에 실패했습니다.', 'error')
            return
        end
    else
        if not Player.Functions.RemoveMoney('cash', total, 'bnd-hideout-blackmarket') then
            TriggerClientEvent('QBCore:Notify', src, '현금이 부족합니다.', 'error')
            return
        end
    end

    exports['qb-inventory']:AddItem(src, selectedItem.id, qty, false, false, 'bnd-hideout-blackmarket')
    TriggerClientEvent('QBCore:Notify', src, ('암시장 거래 완료: [%s] %d개를 획득했습니다.'):format(selectedItem.name, qty), 'success')
    TriggerClientEvent('bnd_hideout:client:SyncData', src, BuildHideoutPayload(Player, src))
end)
