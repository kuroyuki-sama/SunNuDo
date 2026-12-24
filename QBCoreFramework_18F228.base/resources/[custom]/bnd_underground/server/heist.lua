-- 습격 진행과 경찰 추격전 (서버)
-- 단계: 1 이동 -> 2 경비 처치 -> 3 금고 드릴 -> 4 장물 챙기기 -> 5 탈출

local Active = nil      -- 진행 중인 습격 (한 번에 하나)
local Chase = {}        -- [플레이어 번호] = { citizenid, endsAt, tier, name }
local Cooldowns = {}    -- [단계] = 다시 가능한 시각
local HeistSeq = 0

local function core() return BND.Core() end

function BND.InChase(src)
    return Chase[src] ~= nil
end

exports('InPursuit', function(src) return BND.InChase(tonumber(src)) end)   -- 언더그라운드 출입 막기 (bnd_hideout)

function BND.HeistActive()
    return Active ~= nil
end

function BND.CooldownLeft(tier)
    local t = Cooldowns[tier]
    if not t then return 0 end
    return math.max(0, t - os.time())
end

local function isMember(src)
    if not Active then return false end
    for _, m in ipairs(Active.party) do
        if m == src then return true end
    end
    return false
end

local function partyEvent(name, ...)
    if not Active then return end
    for _, m in ipairs(Active.party) do
        TriggerClientEvent(name, m, ...)
    end
end

local function partyNotify(msg, nType, length)
    if not Active then return end
    for _, m in ipairs(Active.party) do
        BND.Notify(m, msg, nType, length)
    end
end

local function spotPoint(offset)
    return vector3(Active.spot.x + offset.x, Active.spot.y + offset.y, Active.spot.z + offset.z)
end

local function setStage(stage)
    Active.stage = stage
    partyEvent('bnd_ug:client:heistStage', stage)
end

local function endHeist(success, msg, cooldownScale)
    local h = Active
    if not h then return end
    Active = nil
    local tier = Config.Heist.Tiers[h.tier]
    Cooldowns[h.tier] = os.time() + math.floor(tier.cooldown * 60 * (cooldownScale or 1))
    for _, m in ipairs(h.party) do
        TriggerClientEvent('bnd_ug:client:heistEnd', m, success, msg)
    end
end

--------------------------------------------------------------------------------
-- 추격전
--------------------------------------------------------------------------------
local function startChase(members, tierIndex, coords)
    local minutes = Config.Heist.ChaseMinutes
    local endsAt = os.time() + minutes * 60
    local count = 0
    for _, m in ipairs(members) do
        local P = core().Functions.GetPlayer(m)
        if P then
            Chase[m] = { citizenid = P.PlayerData.citizenid, endsAt = endsAt, tier = tierIndex, name = BND.CharName(P) }
            TriggerClientEvent('bnd_ug:client:chaseStart', m, minutes * 60)
            count = count + 1
        end
    end
    if count > 0 then
        BND.AlertPolice('습격 용의자 도주', ('용의자 %d명이 장물을 들고 달아나고 있습니다. %d분 동안 지도에 위치가 표시됩니다.'):format(count, minutes), coords, 'chase')
    end
end

local function caught(src, c)
    local n = BND.CountItem(src, Config.Loot.name)
    if n > 0 then BND.RemoveItem(src, Config.Loot.name, n) end
    Chase[src] = nil
    TriggerClientEvent('bnd_ug:client:chaseEnd', src, false)
    BND.Notify(src, ('경찰에게 잡혀 장물 %d개를 모두 압수당했어요.'):format(n), 'error', 10000)
    BND.AlertPolice('용의자 검거', ('%s 검거 완료. 장물 %d개 압수.'):format(c.name, n), nil, 'info')
end

local function escaped(src, c, Player)
    local bonus = Config.Heist.Tiers[c.tier].cashBonus or 0
    if bonus > 0 then Player.Functions.AddMoney('cash', bonus, 'bnd-heist-bonus') end
    Chase[src] = nil
    TriggerClientEvent('bnd_ug:client:chaseEnd', src, true)
    BND.Notify(src, ('추격을 따돌렸어요! 보너스 현금 %d원. 이제 언더그라운드에서 장물을 팔 수 있어요.'):format(bonus), 'success', 12000)
end

CreateThread(function()
    while true do
        Wait(Config.Heist.ChaseBlipInterval * 1000)
        if next(Chase) then
            local now = os.time()
            local positions = {}
            for src, c in pairs(Chase) do
                local P = core().Functions.GetPlayer(src)
                if not P then
                    Chase[src] = nil
                else
                    local md = P.PlayerData.metadata or {}
                    if md.ishandcuffed or (tonumber(md.injail) or 0) > 0 then
                        caught(src, c)
                    elseif now >= c.endsAt then
                        escaped(src, c, P)
                    else
                        local pos = BND.PlayerCoords(src)
                        if pos then
                            positions[#positions + 1] = { id = src, x = pos.x, y = pos.y, z = pos.z, name = c.name, left = c.endsAt - now }
                        end
                    end
                end
            end
            for _, cop in ipairs(BND.OnDutyPolice()) do
                TriggerClientEvent('bnd_ug:client:chaseBlips', cop, positions)
            end
        end
    end
end)

-- 추격 중 접속을 끊으면 다음 접속 때 장물 압수
AddEventHandler('QBCore:Server:PlayerLoaded', function(Player)
    if not Config.Heist.ConfiscateOnDisconnect or not Player then return end
    local cid = Player.PlayerData.citizenid
    if not GetResourceKvpString('confiscate:' .. cid) then return end
    local src = Player.PlayerData.source
    SetTimeout(5000, function()
        local n = BND.CountItem(src, Config.Loot.name)
        if n > 0 then BND.RemoveItem(src, Config.Loot.name, n) end
        DeleteResourceKvp('confiscate:' .. cid)
        BND.Notify(src, ('추격 중에 사라져서 장물 %d개를 잃었어요.'):format(n), 'error', 10000)
    end)
end)

-- 이 습격에 보안 해킹이 있는지 (단계 표의 hack)
local function needsHack(tier)
    return Config.Heist.Hack ~= nil and Config.Heist.Hack.Enabled == true and tier.hack ~= nil
end

--------------------------------------------------------------------------------
-- 파티 구성
--   bnd_party 가 켜져 있으면: 그 파티 그대로 (파티장만 의뢰 가능, 파티가 없으면 혼자)
--   bnd_party 가 없으면: 의뢰한 사람 주변 PartyRadius m 안의 사람 (경찰 제외)
--------------------------------------------------------------------------------
function BND.UsingPartyMod()
    return Config.Heist.UsePartySystem == true and GetResourceState('bnd_party') == 'started'
end

local function isCop(P)
    local job = P and P.PlayerData.job
    return job ~= nil and job.type == 'leo'
end

local function buildParty(src, QB)
    if BND.UsingPartyMod() then
        local ok, p = pcall(function() return exports.bnd_party:GetParty(src) end)
        if not ok or not p then return { src } end
        if p.leader ~= src then
            return nil, '파티장만 습격을 의뢰할 수 있어요.'
        end
        if #p.members > Config.Heist.MaxParty then
            return nil, ('습격은 최대 %d명까지예요. 파티 인원을 줄여 주세요.'):format(Config.Heist.MaxParty)
        end
        for _, m in ipairs(p.members) do
            local P = QB.Functions.GetPlayer(m)
            if not P then
                return nil, '파티원 중에 접속이 끊긴 사람이 있어요.'
            end
            if isCop(P) then
                return nil, '파티에 경찰이 있으면 습격을 받을 수 없어요.'
            end
            if BND.InChase(m) then
                return nil, '파티원 중에 아직 경찰 추격 중인 사람이 있어요.'
            end
        end
        return p.members
    end

    local party = { src }
    local leaderPos = BND.PlayerCoords(src)
    for other, P in pairs(QB.Functions.GetQBPlayers()) do
        if #party >= Config.Heist.MaxParty then break end
        if other ~= src and not BND.InChase(other) then
            local pos = BND.PlayerCoords(other)
            if not isCop(P) and pos and leaderPos and #(pos - leaderPos) <= Config.Heist.PartyRadius then
                party[#party + 1] = other
            end
        end
    end
    return party
end

--------------------------------------------------------------------------------
-- 습격 시작
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_ug:server:startHeist', function(tierIndex)
    local src = source
    local QB = core()
    local Player = QB.Functions.GetPlayer(src)
    if not Player then return end
    if not BND.NearBroker(src, { 'pve' }) then return end

    tierIndex = tonumber(tierIndex)
    local tier = tierIndex and Config.Heist.Tiers[tierIndex]
    if not tier then return end

    if Player.PlayerData.job and Player.PlayerData.job.type == 'leo' then
        return BND.Notify(src, '경찰은 습격 의뢰를 받을 수 없어요.', 'error')
    end
    if Active then
        return BND.Notify(src, '다른 팀이 이미 습격 중이에요. 끝난 뒤에 다시 오세요.', 'error')
    end
    if BND.InChase(src) then
        return BND.Notify(src, '경찰 추격이 끝난 뒤에 다시 오세요.', 'error')
    end
    local rep = BND.GetRep(Player)
    if rep > tier.maxRep then
        return BND.Notify(src, ('평판이 %d(%s) 이하여야 이 습격을 받을 수 있어요. (지금 %d)'):format(tier.maxRep, Config.RankOf(tier.maxRep).name, rep), 'error', 7000)
    end
    local cd = BND.CooldownLeft(tierIndex)
    if cd > 0 then
        return BND.Notify(src, ('이 습격은 %d분 뒤에 다시 받을 수 있어요.'):format(math.ceil(cd / 60)), 'error')
    end
    if not Config.IgnorePoliceRequirement and #BND.OnDutyPolice() < tier.minPolice then
        return BND.Notify(src, '지금은 판이 너무 조용해. 경찰이 더 깔리면 다시 와. (경찰 인원 부족)', 'error', 7000)
    end

    local spots = BND.GetSpots()
    if #spots == 0 then
        return BND.Notify(src, '습격 장소가 하나도 없어요. 관리자가 /ugaddspot 으로 추가해야 해요.', 'error')
    end

    local party, partyErr = buildParty(src, QB)
    if not party then
        return BND.Notify(src, partyErr, 'error', 6000)
    end
    local spot = spots[math.random(#spots)]

    HeistSeq = HeistSeq + 1
    Active = {
        id = HeistSeq,
        tier = tierIndex,
        leader = src,
        party = party,
        spot = spot,
        stage = 1,
        startedAt = os.time(),
        guardOwner = nil,
        drilling = nil,
        hack = nil,       -- nil: 아직 / 'done': 성공 / 'failed': 실패
        hacking = nil,
        alarmed = false,
        lootTaken = {},
        lootCount = math.min(tier.lootPoints, #Config.Heist.LootOffsets),
    }

    local payload = {
        id = HeistSeq,
        tier = tierIndex,
        label = tier.label,
        spot = { x = spot.x, y = spot.y, z = spot.z, h = spot.h, label = spot.label },
        lootCount = Active.lootCount,
        drill = tier.drill,
        hack = needsHack(tier),
        partySize = #party,
    }
    for _, m in ipairs(party) do
        TriggerClientEvent('bnd_ug:client:heistStart', m, payload, m == src)
    end
    print(('^3[bnd_underground] 습격 시작 #%d: %s / 장소 %s / 파티 %d명^7'):format(HeistSeq, tier.label, spot.label, #party))
end)

--------------------------------------------------------------------------------
-- 단계 진행
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_ug:server:arrived', function()
    local src = source
    if not Active or Active.stage ~= 1 or not isMember(src) then return end
    local pos = BND.PlayerCoords(src)
    if not pos or BND.Dist2D(pos, Active.spot) > Config.Heist.ArriveDistance + 15.0 then return end
    local tier = Config.Heist.Tiers[Active.tier]
    Active.guardOwner = src
    setStage(2)
    TriggerClientEvent('bnd_ug:client:spawnGuards', src, tier.guards, tier.weapon, false)
end)

RegisterNetEvent('bnd_ug:server:guardsCleared', function()
    local src = source
    if not Active or Active.stage ~= 2 or src ~= Active.guardOwner then return end
    setStage(3)
end)

-- 경보: 경찰 알림 + (3단계 이상) 지원 병력. 한 판에 한 번만
local function raiseAlarm(fallbackSrc)
    if not Active or Active.alarmed then return end
    Active.alarmed = true
    local tier = Config.Heist.Tiers[Active.tier]
    BND.AlertPolice('보안 경보', ('%s에서 금고 침입 경보가 울렸습니다.'):format(Active.spot.label), spotPoint(Config.Heist.VaultOffset), 'alarm')
    if (tier.reinforce or 0) > 0 then
        local owner = Active.guardOwner or fallbackSrc
        if not owner or not GetPlayerPed(owner) or GetPlayerPed(owner) == 0 then owner = fallbackSrc end
        if owner then
            TriggerClientEvent('bnd_ug:client:spawnGuards', owner, tier.reinforce, tier.weapon, true)
            partyNotify('지원 병력이 오고 있어요!', 'error')
        end
    end
end

-- 보안 해킹: 서버가 화살표 순서를 정하고, 입력이 맞는지도 서버가 확인해요
RegisterNetEvent('bnd_ug:server:hackStart', function()
    local src = source
    if not Active or Active.stage ~= 3 or not isMember(src) then return end
    local tier = Config.Heist.Tiers[Active.tier]
    if not needsHack(tier) or Active.hack then return end
    if Active.hacking then
        if os.time() - Active.hacking.startedAt <= Active.hacking.limit then
            return BND.Notify(src, '다른 파티원이 해킹하고 있어요.', 'error')
        end
        Active.hacking = nil
    end
    local pos = BND.PlayerCoords(src)
    if not pos or BND.Dist2D(pos, spotPoint(Config.Heist.VaultOffset)) > 4.0 then return end

    local seq = {}
    for i = 1, tier.hack.length do seq[i] = math.random(1, 4) end
    local limit = math.ceil(#seq * Config.Heist.Hack.ShowSeconds) + tier.hack.seconds + 6
    Active.hacking = { src = src, seq = seq, startedAt = os.time(), limit = limit }
    TriggerClientEvent('bnd_ug:client:hackBegin', src, seq, Config.Heist.Hack.ShowSeconds, tier.hack.seconds)
end)

RegisterNetEvent('bnd_ug:server:hackResult', function(inputs)
    local src = source
    if not Active or Active.stage ~= 3 or not Active.hacking or Active.hacking.src ~= src then return end
    local h = Active.hacking
    Active.hacking = nil

    local ok = type(inputs) == 'table' and #inputs == #h.seq and (os.time() - h.startedAt) <= h.limit
    if ok then
        for i, v in ipairs(h.seq) do
            if tonumber(inputs[i]) ~= v then
                ok = false
                break
            end
        end
    end

    if ok then
        Active.hack = 'done'
        partyEvent('bnd_ug:client:hackState', 'done')
        partyNotify(('해킹 성공! 드릴을 켜도 경보가 %d초 늦게 울려요.'):format(Config.Heist.Hack.AlarmDelay), 'success', 8000)
    else
        Active.hack = 'failed'
        partyEvent('bnd_ug:client:hackState', 'failed')
        partyNotify('해킹 실패! 경보가 울렸어요. 이제 드릴로 강제로 뚫어야 해요.', 'error', 8000)
        raiseAlarm(src)
    end
end)

RegisterNetEvent('bnd_ug:server:drillStart', function()
    local src = source
    if not Active or Active.stage ~= 3 or not isMember(src) then return end
    if Active.drilling then
        return BND.Notify(src, '다른 파티원이 이미 드릴을 설치하고 있어요.', 'error')
    end
    local pos = BND.PlayerCoords(src)
    if not pos or BND.Dist2D(pos, spotPoint(Config.Heist.VaultOffset)) > 4.0 then return end

    local tier = Config.Heist.Tiers[Active.tier]
    if needsHack(tier) and not Active.hack then
        return BND.Notify(src, '먼저 금고 옆 보안 장치를 해킹하세요.', 'error')
    end

    Active.drilling = { src = src, startedAt = os.time() }
    TriggerClientEvent('bnd_ug:client:drillApproved', src, tier.drill)

    if Active.hack == 'done' and not Active.alarmed then
        local id = Active.id
        local delay = Config.Heist.Hack.AlarmDelay
        partyNotify(('드릴 작동 시작! 보안이 꺼져 있어서 %d초 뒤에 경보가 울려요.'):format(delay), 'primary', 8000)
        SetTimeout(delay * 1000, function()
            if Active and Active.id == id and Active.stage <= 4 then raiseAlarm(src) end
        end)
    else
        partyNotify('드릴 작동 시작! 보안 경보가 울렸어요. 드릴이 끝날 때까지 버티세요.', 'primary', 8000)
        raiseAlarm(src)
    end
end)

RegisterNetEvent('bnd_ug:server:drillCancel', function()
    local src = source
    if Active and Active.drilling and Active.drilling.src == src then
        Active.drilling = nil
    end
end)

RegisterNetEvent('bnd_ug:server:drillDone', function()
    local src = source
    if not Active or Active.stage ~= 3 or not Active.drilling or Active.drilling.src ~= src then return end
    local tier = Config.Heist.Tiers[Active.tier]
    if os.time() - Active.drilling.startedAt < tier.drill - 3 then return end
    Active.drilling = nil
    setStage(4)
end)

RegisterNetEvent('bnd_ug:server:takeLoot', function(index)
    local src = source
    index = tonumber(index)
    if not Active or Active.stage ~= 4 or not isMember(src) or not index then return end
    if index < 1 or index > Active.lootCount then return end
    if Active.lootTaken[index] then
        return BND.Notify(src, '이미 다른 파티원이 챙겼어요.', 'error')
    end
    local pos = BND.PlayerCoords(src)
    if not pos or BND.Dist2D(pos, spotPoint(Config.Heist.LootOffsets[index])) > 4.0 then return end

    Active.lootTaken[index] = src
    local tier = Config.Heist.Tiers[Active.tier]
    if not BND.AddItem(src, Config.Loot.name, tier.lootPerPoint) then
        BND.Notify(src, '가방이 꽉 차서 장물을 못 챙겼어요!', 'error')
    end
    partyEvent('bnd_ug:client:lootTaken', index)

    local taken = 0
    for i = 1, Active.lootCount do
        if Active.lootTaken[i] then taken = taken + 1 end
    end
    if taken >= Active.lootCount then
        setStage(5)
    end
end)

local function finishHeist()
    local h = Active
    if not h then return end
    local tier = Config.Heist.Tiers[h.tier]
    local members = h.party
    local spotCoords = vector3(h.spot.x, h.spot.y, h.spot.z)
    Active = nil
    Cooldowns[h.tier] = os.time() + tier.cooldown * 60

    for _, m in ipairs(members) do
        local P = core().Functions.GetPlayer(m)
        if P then
            local before = BND.GetRep(P)
            local after = BND.AddRep(m, -tier.repLoss) or before
            TriggerClientEvent('bnd_ug:client:heistEnd', m, true, ('습격 성공! 평판이 %s 하락했습니다. 지금부터 %d분 동안 경찰에게 쫓겨요!'):format(BND.RepWord(after - before), Config.Heist.ChaseMinutes))
        end
    end
    startChase(members, h.tier, spotCoords)
    print(('^3[bnd_underground] 습격 #%d 탈출 성공, 추격전 시작^7'):format(h.id))
end

-- 탈출 확인 / 제한 시간
CreateThread(function()
    while true do
        Wait(2000)
        if Active then
            local elapsed = os.time() - Active.startedAt
            local limit = Config.Heist.TimeLimit * 60
            if Active.stage <= 3 and elapsed > limit then
                endHeist(false, '제한 시간이 지나서 습격이 실패했어요.', 0.5)
            elseif Active.stage >= 4 and elapsed > limit + 600 then
                finishHeist()
            elseif Active.stage == 5 then
                for _, m in ipairs(Active.party) do
                    local pos = BND.PlayerCoords(m)
                    if pos and BND.Dist2D(pos, Active.spot) > Config.Heist.EscapeDistance then
                        finishHeist()
                        break
                    end
                end
            end
        end
    end
end)

--------------------------------------------------------------------------------
-- 포기 / 나가기
--------------------------------------------------------------------------------
BND.Core().Commands.Add('heistcancel', '진행 중인 습격 포기하기 (파티장, 금고를 열기 전까지만)', {}, false, function(source)
    local src = source
    if not Active or Active.leader ~= src then
        return BND.Notify(src, '내가 파티장인 습격이 없어요.', 'error')
    end
    if Active.stage > 3 then
        return BND.Notify(src, '금고를 연 뒤에는 포기할 수 없어요. 탈출하세요!', 'error')
    end
    endHeist(false, '파티장이 습격을 포기했어요.', 0.5)
end, 'user')

AddEventHandler('playerDropped', function()
    local src = source

    if Chase[src] then
        if Config.Heist.ConfiscateOnDisconnect then
            SetResourceKvp('confiscate:' .. Chase[src].citizenid, '1')
        end
        BND.AlertPolice('용의자 신호 끊김', ('%s의 위치 신호가 끊겼습니다.'):format(Chase[src].name), nil, 'info')
        Chase[src] = nil
    end

    if not Active or not isMember(src) then return end
    for i, m in ipairs(Active.party) do
        if m == src then
            table.remove(Active.party, i)
            break
        end
    end
    if #Active.party == 0 then
        Active = nil
        return
    end
    if Active.leader == src then
        Active.leader = Active.party[1]
        BND.Notify(Active.leader, '파티장이 나가서 당신이 새 파티장이 됐어요.', 'primary')
    end
    if Active.drilling and Active.drilling.src == src then
        Active.drilling = nil
        partyNotify('드릴을 설치하던 사람이 나갔어요. 다시 설치하세요.', 'error')
    end
    if Active.hacking and Active.hacking.src == src then
        Active.hacking = nil
        partyNotify('해킹하던 사람이 나갔어요. 다시 해킹하세요.', 'error')
    end
    if Active.stage == 2 and Active.guardOwner == src then
        setStage(3)
    end
end)
