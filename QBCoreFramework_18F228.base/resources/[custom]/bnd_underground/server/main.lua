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

-- 서버 파일끼리 함수를 나눠 쓰기 위한 전역 테이블
BND = BND or {}

--------------------------------------------------------------------------------
-- 공통 도우미
--------------------------------------------------------------------------------
function BND.Core()
    return QBCore
end

function BND.Notify(src, msg, nType, length)
    msg = commas(msg)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', length or 5000)
end

function BND.CharName(Player)
    if not Player then return '알 수 없음' end
    local ci = Player.PlayerData.charinfo or {}
    local name = (ci.lastname or '') .. (ci.firstname or '')
    if name == '' then name = GetPlayerName(Player.PlayerData.source) or '알 수 없음' end
    return name
end

function BND.PlayerCoords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

function BND.Dist2D(a, b)
    return #(vector2(a.x, a.y) - vector2(b.x, b.y))
end

local function loadJson(key, default)
    local raw = GetResourceKvpString(key)
    if not raw or raw == '' then return default end
    local ok, data = pcall(json.decode, raw)
    if ok and data ~= nil then return data end
    return default
end

local function saveJson(key, value)
    SetResourceKvp(key, json.encode(value))
end

BND.LoadJson = loadJson
BND.SaveJson = saveJson

--------------------------------------------------------------------------------
-- 평판
--------------------------------------------------------------------------------
function BND.GetRep(Player)
    if not Player then return Config.Rep.Start end
    local value = Player.PlayerData.metadata and Player.PlayerData.metadata[Config.Rep.Key]
    if type(value) ~= 'number' then return Config.Rep.Start end
    return value
end

local function jobOf(Player) return Player.PlayerData.job and Player.PlayerData.job.name or nil end

-- 브로커(언더그라운드) 지도 표시: 우편함에서 '언더그라운드 쪽지' 를 찾은(읽은) 캐릭터에게만
--   (Config.Broker.showBlip = true 면 모두에게)
local function knowsUg(P) return P and P.PlayerData.metadata and P.PlayerData.metadata.bnd_ug_known == true end
local function brokerBlipFor(P)
    return Config.Broker.showBlip == true or knowsUg(P)
end
-- 다른 모드(bnd_crime 쪽지)가 위치를 알려 줘요: exports.bnd_underground:RevealLocation(src, 길안내)
exports('RevealLocation', function(src, route)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return false end
    P.Functions.SetMetaData('bnd_ug_known', true)
    TriggerClientEvent('bnd_ug:client:brokerBlip', src, true)
    if route then TriggerClientEvent('bnd_ug:client:brokerWaypoint', src, Config.Broker.blipAt or Broker) end
    return true
end)
exports('KnowsLocation', function(src) return knowsUg(QBCore.Functions.GetPlayer(src)) end)

-- 갱단원 평판이 일반 이상으로 오르면 갱단에서 자동으로 나가요 (봉누도2 기준)
local function gangKickCheck(Player, rep)
    local limit = Config.Gang.KickAboveRep
    if type(limit) ~= 'number' or not Player or type(rep) ~= 'number' or rep <= limit then return end
    local g = Player.PlayerData.gang
    if not g or not g.name or g.name == 'none' then return end
    local label = g.label or g.name
    Player.Functions.SetGang('none', 0)
    BND.Notify(Player.PlayerData.source, ('평판이 %s 이상이 되어 %s에서 자동으로 나왔어요.'):format(Config.RankOf(limit + 1).name, label), 'error', 10000)
end

function BND.SetRep(src, value)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil end
    local before = Config.ClassOf(BND.GetRep(Player), jobOf(Player))
    value = math.floor(math.max(Config.Rep.Min, math.min(Config.Rep.Max, value)))
    Player.Functions.SetMetaData(Config.Rep.Key, value)
    TriggerClientEvent('bnd_ug:client:brokerBlip', src, brokerBlipFor(Player))
    gangKickCheck(Player, value)
    local after = Config.ClassOf(value, jobOf(Player))
    if after ~= before then
        BND.Notify(src, after < before and ('평판이 올라서 %d등급 시민이 됐어요!'):format(after) or ('평판이 떨어져서 %d등급 시민이 됐어요.'):format(after), after < before and 'success' or 'error', 8000)
    end
    return value
end

-- 평판 변화 알림: 숫자 없이 '소폭 · 대폭' 만 (Config.RepStep.Small 보다 크면 대폭)
function BND.RepWord(delta)
    local small = (Config.RepStep and Config.RepStep.Small) or 20
    return math.abs(delta) > small and '대폭' or '소폭'
end
function BND.RepNotice(src, delta)
    if not delta or delta == 0 then return end
    BND.Notify(src, ('평판이 %s %s했습니다.'):format(BND.RepWord(delta), delta < 0 and '하락' or '상승'), delta < 0 and 'error' or 'success', 6000)
end
exports('RepWord', function(delta) return BND.RepWord(tonumber(delta) or 0) end)

function BND.AddRep(src, delta)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return nil end
    local before = BND.GetRep(Player)
    local after = BND.SetRep(src, before + delta)
    if after and after ~= before then BND.RepNotice(src, after - before) end
    return after
end

-- 접속하지 않은 캐릭터 평판 (DB의 players.metadata 에서 읽고 씀)
local function clampRep(value)
    return math.floor(math.max(Config.Rep.Min, math.min(Config.Rep.Max, value)))
end

local function offlineMeta(citizenid)
    local row = MySQL.single.await('SELECT metadata FROM players WHERE citizenid = ? LIMIT 1', { citizenid })
    if not row then return nil end
    local ok, meta = pcall(json.decode, row.metadata or '{}')
    if not ok or type(meta) ~= 'table' then return nil end
    return meta
end

function BND.GetRepByCitizenId(citizenid)
    if type(citizenid) ~= 'string' or citizenid == '' then return nil end
    local P = QBCore.Functions.GetPlayerByCitizenId(citizenid)
    if P then return BND.GetRep(P) end
    local meta = offlineMeta(citizenid)
    if not meta then return nil end
    local value = meta[Config.Rep.Key]
    if type(value) ~= 'number' then return Config.Rep.Start end
    return value
end

-- 돌려주는 값: { old = 이전 평판, new = 바뀐 평판, online = 접속 중인지 } / 캐릭터가 없으면 nil
function BND.AddRepByCitizenId(citizenid, delta)
    if type(citizenid) ~= 'string' or citizenid == '' or type(delta) ~= 'number' then return nil end
    local P = QBCore.Functions.GetPlayerByCitizenId(citizenid)
    if P then
        local old = BND.GetRep(P)
        local new = BND.SetRep(P.PlayerData.source, old + delta)
        if new and new ~= old then BND.RepNotice(P.PlayerData.source, new - old) end
        return { old = old, new = new, online = true }
    end
    local meta = offlineMeta(citizenid)
    if not meta then return nil end
    local old = type(meta[Config.Rep.Key]) == 'number' and meta[Config.Rep.Key] or Config.Rep.Start
    local new = clampRep(old + delta)
    if new ~= old then
        -- JSON_VALID: metadata 가 깨져 있으면 아예 건드리지 않아요 (통째로 지워지는 것 방지)
        local changed = MySQL.update.await(("UPDATE players SET metadata = JSON_SET(metadata, '$.%s', ?) WHERE citizenid = ? AND JSON_VALID(metadata)"):format(Config.Rep.Key), { new, citizenid })
        if not changed or changed < 1 then return nil end
    end
    return { old = old, new = new, online = false }
end

-- 다른 모드에서 평판을 쓸 수 있게 공개 (예: exports.bnd_underground:AddRep(source, -20))
exports('GetRep', function(src) return BND.GetRep(QBCore.Functions.GetPlayer(src)) end)
exports('AddRep', function(src, delta) return BND.AddRep(src, delta) end)
-- 정해 둔 크기로 평판 깎기: exports.bnd_underground:RepDrop(src, 'small'|'big'|'kill')
exports('RepDrop', function(src, kind)
    local S = Config.RepStep or {}
    local n = ({ small = S.Small, big = S.Big, kill = S.Kill })[tostring(kind or 'small')] or S.Small or 20
    return BND.AddRep(src, -n), n
end)
exports('GetRepByCitizenId', function(citizenid) return BND.GetRepByCitizenId(citizenid) end)
exports('AddRepByCitizenId', function(citizenid, delta) return BND.AddRepByCitizenId(citizenid, delta) end)
-- 신분제 등급 (1 · 2 · 3): 다른 모드(신분증 · 캐릭터 선택)가 써요
exports('ClassOf', function(rep, jobName) return Config.ClassOf(rep, jobName) end)

-- 시청 '평판 확인하기': 내 평판 등급 (숫자는 안 보여 줘요)
QBCore.Functions.CreateCallback('bnd_ug:server:myRep', function(src, cb)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return cb(nil) end
    local rep = BND.GetRep(P)
    local r = Config.RankOf(rep)
    local idx = 1
    for i, x in ipairs(Config.Rep.Ranks) do if x == r then idx = i end end
    cb({ name = r.name, title = r.title, idx = idx, count = #Config.Rep.Ranks,
        class = Config.ClassOf(rep, P.PlayerData.job and P.PlayerData.job.name) })
end)

exports('GetRepConfig', function()
    return { min = Config.Rep.Min, max = Config.Rep.Max, start = Config.Rep.Start, ranks = Config.Rep.Ranks }
end)

function BND.HighestTier(rep)
    local best = 0
    for i, t in ipairs(Config.Heist.Tiers) do
        if rep <= t.maxRep then best = i end
    end
    return best
end

--------------------------------------------------------------------------------
-- 아이템 (장물)
--------------------------------------------------------------------------------
local LootItemData = {
    name = Config.Loot.name,
    label = Config.Loot.label,
    weight = Config.Loot.weight,
    type = 'item',
    image = Config.Loot.image,
    unique = false,
    useable = false,
    shouldClose = true,
    combinable = nil,
    description = Config.Loot.description,
}

CreateThread(function()
    local ok, reason = exports['qb-core']:AddItem(Config.Loot.name, LootItemData)
    if ok then
        print(('^2[bnd_underground] 아이템 등록 완료: %s^7'):format(Config.Loot.label))
    else
        print(('^3[bnd_underground] 아이템 등록 건너뜀 (%s): %s^7'):format(tostring(reason), Config.Loot.name))
    end
end)

local function itemBox(src, action, amount)
    TriggerClientEvent('qb-inventory:client:ItemBox', src, LootItemData, action, amount)
end

function BND.CountItem(src, name)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return 0 end
    local total = 0
    for _, item in pairs(Player.PlayerData.items or {}) do
        if item and item.name == name then
            total = total + (item.amount or 0)
        end
    end
    return total
end

function BND.AddItem(src, name, amount, info)
    if GetResourceState('qb-inventory') == 'started' then
        local ok, res = pcall(function()
            return exports['qb-inventory']:AddItem(src, name, amount, false, info, 'bnd_underground')
        end)
        if ok then
            if res then itemBox(src, 'add', amount) end
            return res and true or false
        end
    end
    local Player = QBCore.Functions.GetPlayer(src)
    if Player and Player.Functions.AddItem then
        local ok, res = pcall(Player.Functions.AddItem, name, amount, false, info)
        if ok and res then
            itemBox(src, 'add', amount)
            return true
        end
    end
    return false
end

function BND.RemoveItem(src, name, amount)
    if GetResourceState('qb-inventory') == 'started' then
        local ok, res = pcall(function()
            return exports['qb-inventory']:RemoveItem(src, name, amount, false, 'bnd_underground')
        end)
        if ok then
            if res then itemBox(src, 'remove', amount) end
            return res and true or false
        end
    end
    local Player = QBCore.Functions.GetPlayer(src)
    if Player and Player.Functions.RemoveItem then
        local ok, res = pcall(Player.Functions.RemoveItem, name, amount)
        if ok and res then
            itemBox(src, 'remove', amount)
            return true
        end
    end
    return false
end

--------------------------------------------------------------------------------
-- 경찰
--------------------------------------------------------------------------------
function BND.OnDutyPolice()
    local list = {}
    for src, Player in pairs(QBCore.Functions.GetQBPlayers()) do
        local job = Player.PlayerData.job
        if job and job.type == 'leo' and job.onduty then
            list[#list + 1] = src
        end
    end
    return list
end

function BND.AlertPolice(title, msg, coords, kind)
    local c = coords and { x = coords.x, y = coords.y, z = coords.z } or nil
    for _, src in ipairs(BND.OnDutyPolice()) do
        TriggerClientEvent('bnd_ug:client:policeAlert', src, title, msg, c, kind)
    end
end

--------------------------------------------------------------------------------
-- 브로커 위치
--------------------------------------------------------------------------------
-- 'broker_ug': 언더그라운드(클럽하우스)로 옮기면서 새 이름 · 예전 'broker' (데이비스 뒷골목에 저장된 자리)는 안 써요
local Broker = loadJson('broker_ug', nil) or {
    x = Config.Broker.coords.x,
    y = Config.Broker.coords.y,
    z = Config.Broker.coords.z,
    h = Config.Broker.coords.w,
}

function BND.GetBroker()
    return Broker
end

-- 브로커 옆 세탁기 자리 (bnd_dirtymoney 가 세탁할 때 가까이 있는지 확인해요)
exports('GetWasher', function()
    if not Config.Washer or Config.Washer.Enabled == false then return nil end
    return Config.WasherPos(Broker)
end)

-- 언더그라운드 일 하는 자리 근처인지: 브로커(켜져 있을 때) 또는 언더그라운드 NPC (keys: 'gang' 한실장 · 'pve' 강실장 · 'market' 장씨, 비우면 셋 다)
function BND.NearBroker(src, keys)
    local c = BND.PlayerCoords(src)
    if not c then return false end
    if Config.Broker.enabled ~= false and BND.Dist2D(c, Broker) <= Config.Broker.interactDistance + 5.0 then return true end
    if GetResourceState('bnd_hideout') ~= 'started' then return false end
    for _, k in ipairs(keys or { 'gang', 'pve', 'market' }) do
        local ok, point = pcall(function() return exports['bnd_hideout']:GetPoint(k) end)
        if ok and point and point.x and point.y and math.abs((c.z or 0) - (point.z or 0)) < 5.0
            and #(vector2(c.x, c.y) - vector2(point.x, point.y)) <= 7.0 then return true end
    end
    return false
end

exports('NearBroker', function(src, keys) return BND.NearBroker(src, keys) end)   -- bnd_illegal (불법 사업체 인수)

QBCore.Functions.CreateCallback('bnd_ug:server:getBroker', function(src, cb)
    cb(Broker, brokerBlipFor(QBCore.Functions.GetPlayer(src)))
end)

-- 브로커가 지금 어디 있는지 (관리자): 좌표 안내 + 지도에 경로
QBCore.Commands.Add('ugbroker', '언더그라운드 브로커 위치 확인 · 지도 경로 (관리자)', {}, false, function(source)
    local b = Broker
    BND.Notify(source, ('브로커 위치: %.1f, %.1f, %.1f (지도에 경로를 찍었어요)'):format(b.x, b.y, b.z), 'primary')
    TriggerClientEvent('bnd_ug:client:brokerWaypoint', source, b)
end, 'admin')

QBCore.Commands.Add('ugsetbroker', '지금 서 있는 곳으로 언더그라운드 브로커를 옮겨요 (관리자)', {}, false, function(source)
    local src = source
    local ped = GetPlayerPed(src)
    local c = GetEntityCoords(ped)
    Broker = { x = c.x, y = c.y, z = c.z - 1.0, h = GetEntityHeading(ped) }
    saveJson('broker_ug', Broker)
    TriggerClientEvent('bnd_ug:client:setBroker', -1, Broker)
    BND.Notify(src, '언더그라운드 브로커를 이 자리로 옮겼어요.', 'success')
end, 'admin')

-- 세탁기 자리 정하기: 바라보는 방향 앞 1m (off = 다시 브로커 옆)
QBCore.Commands.Add('ugsetwasher', '검은돈 세탁기를 바라보는 곳 앞 1m 로 옮겨요 · off 면 브로커 옆으로 (관리자)', { { name = 'off', help = '비우면 지금 자리, off 면 브로커 옆' } }, false, function(source, args)
    local src = source
    local function set(path, v)
        if GetResourceState('bnd_dev') == 'started' and pcall(function() return exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), path, v) end) then return true end
        return false
    end
    if (args[1] or ''):lower() == 'off' then
        if not set('Washer.UseCoords', false) then return BND.Notify(src, 'bnd_dev 가 꺼져 있어서 바꿀 수 없어요. config.lua 에서 UseCoords = false 로 해 주세요.', 'error') end
        return BND.Notify(src, '검은돈 세탁기를 다시 브로커 옆으로 돌렸어요.', 'success')
    end
    local ped = GetPlayerPed(src)
    local c, h = GetEntityCoords(ped), GetEntityHeading(ped)
    local r = math.rad(h)
    local v = { x = c.x - math.sin(r) * 1.0, y = c.y + math.cos(r) * 1.0, z = c.z - 1.0, w = (h + 180.0) % 360.0 }   -- 세탁기 앞면이 나를 봐요
    if not set('Washer.Coords', v) or not set('Washer.UseCoords', true) then
        return BND.Notify(src, ('bnd_dev 가 꺼져 있어서 저장할 수 없어요. config.lua 에 Coords = vector4(%.2f, %.2f, %.2f, %.1f), UseCoords = true 로 넣어 주세요.'):format(v.x, v.y, v.z, v.w), 'error', 12000)
    end
    BND.Notify(src, '검은돈 세탁기를 이 앞으로 옮겼어요.', 'success')
end, 'admin')

--------------------------------------------------------------------------------
-- 습격 장소
--------------------------------------------------------------------------------
local CustomSpots = loadJson('spots', {})
local SpotSeq = tonumber(GetResourceKvpString('spot_seq') or '0') or 0

function BND.GetSpots()
    local list = {}
    if Config.Heist.UseDefaultSpots then
        for i, s in ipairs(Config.Heist.Spots) do
            list[#list + 1] = { id = 'd' .. i, label = s.label, x = s.coords.x, y = s.coords.y, z = s.coords.z, h = s.coords.w, custom = false }
        end
    end
    for _, s in ipairs(CustomSpots) do
        list[#list + 1] = s
    end
    return list
end

QBCore.Commands.Add('ugaddspot', '지금 서 있는 곳을 습격 장소로 추가해요 (관리자)', {
    { name = '이름', help = '장소 이름 (예: 항구 창고)' },
}, false, function(source, args)
    local src = source
    local ped = GetPlayerPed(src)
    local c = GetEntityCoords(ped)
    SpotSeq = SpotSeq + 1
    SetResourceKvp('spot_seq', tostring(SpotSeq))
    local label = table.concat(args, ' ')
    if label == '' then label = ('추가 장소 %d'):format(SpotSeq) end
    CustomSpots[#CustomSpots + 1] = { id = 'c' .. SpotSeq, label = label, x = c.x, y = c.y, z = c.z - 1.0, h = GetEntityHeading(ped), custom = true }
    saveJson('spots', CustomSpots)
    BND.Notify(src, ('습격 장소 추가: %s (번호 c%d)'):format(label, SpotSeq), 'success')
end, 'admin')

QBCore.Commands.Add('ugspots', '습격 장소 목록 보기 (관리자)', {}, false, function(source)
    local src = source
    for _, s in ipairs(BND.GetSpots()) do
        TriggerClientEvent('chat:addMessage', src, {
            color = { 180, 180, 180 },
            args = { '[습격 장소] ' .. s.id, ('%s  (%.1f, %.1f, %.1f)'):format(s.label, s.x, s.y, s.z) },
        })
    end
end, 'admin')

QBCore.Commands.Add('ugdelspot', '추가한 습격 장소 지우기 (관리자)', {
    { name = '번호', help = '/ugspots 에 나오는 c로 시작하는 번호 (예: c1)' },
}, true, function(source, args)
    local src = source
    local id = args[1]
    for i, s in ipairs(CustomSpots) do
        if s.id == id then
            table.remove(CustomSpots, i)
            saveJson('spots', CustomSpots)
            BND.Notify(src, ('습격 장소 %s(%s)를 지웠어요.'):format(id, s.label), 'success')
            return
        end
    end
    BND.Notify(src, '그 번호의 추가 장소가 없어요. 기본 장소는 config.lua 에서 끄세요.', 'error')
end, 'admin')

--------------------------------------------------------------------------------
-- 평판 명령어
--------------------------------------------------------------------------------
QBCore.Commands.Add('rep', '내 평판 보기', {}, false, function(source)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end
    local rep = BND.GetRep(Player)
    local rank = Config.RankOf(rep)
    local tier = BND.HighestTier(rep)
    local tierText = tier > 0 and ('습격 %d단계까지 가능'):format(tier) or '습격 불가'
    local gangText = rep <= Config.Gang.MaxRep and ' · 갱 설립 가능' or ''
    local cls = Config.ClassOf(rep, jobOf(Player))
    BND.Notify(src, ('%d등급 시민 · 평판 %d · %s(%s) · %s%s'):format(cls, rep, rank.name, rank.title, tierText, gangText), 'primary', 8000)
end, 'user')

QBCore.Commands.Add('setrep', '플레이어 평판 바꾸기 (관리자)', {
    { name = 'ID', help = '플레이어 번호' },
    { name = '값', help = ('평판 값 (%d ~ %d)'):format(Config.Rep.Min, Config.Rep.Max) },
}, true, function(source, args)
    local src = source
    local target = tonumber(args[1])
    local value = tonumber(args[2])
    if not target or not value or not QBCore.Functions.GetPlayer(target) then
        BND.Notify(src, '플레이어 번호나 값이 잘못됐어요.', 'error')
        return
    end
    local newValue = BND.SetRep(target, value)
    local rank = Config.RankOf(newValue)
    BND.Notify(src, ('%d번 플레이어 평판을 %d(%s)로 바꿨어요.'):format(target, newValue, rank.name), 'success')
    BND.Notify(target, ('평판이 %d · %s(%s)로 바뀌었어요.'):format(newValue, rank.name, rank.title), 'primary')
end, 'admin')

--------------------------------------------------------------------------------
-- 언더그라운드 메뉴 정보
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_ug:server:getMenuData', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb(nil) end
    local rep = BND.GetRep(Player)
    local police = #BND.OnDutyPolice()
    local tiers = {}
    for i, t in ipairs(Config.Heist.Tiers) do
        tiers[i] = {
            label = t.label,
            maxRep = t.maxRep,
            minPolice = t.minPolice,
            unlocked = rep <= t.maxRep,
            enoughPolice = Config.IgnorePoliceRequirement or police >= t.minPolice,
            cooldown = BND.CooldownLeft and BND.CooldownLeft(i) or 0,
        }
    end
    -- 장물 가방 + 장물 팔기에서 같이 사는 물건 (마약 등)
    local lootCount = BND.CountItem(source, Config.Loot.name)
    local lootValue = lootCount * Config.Loot.price
    for _, f in ipairs(Config.Fence or {}) do
        local n = BND.CountItem(source, f.item)
        lootCount = lootCount + n
        lootValue = lootValue + n * f.price
    end
    cb({
        rep = rep,
        tiers = tiers,
        loot = lootCount,
        lootValue = lootValue,
        price = Config.Loot.price,
        inChase = BND.InChase and BND.InChase(source) or false,
        heistActive = BND.HeistActive and BND.HeistActive() or false,
        gang = Player.PlayerData.gang,
        gangMaxRep = Config.Gang.MaxRep,
        requireArticle = Config.Gang.RequireArticle,
        partyMode = BND.UsingPartyMod and BND.UsingPartyMod() or false,
    })
end)

--------------------------------------------------------------------------------
-- 장물 팔기
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_ug:server:sellLoot', function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end
    if not BND.NearBroker(src) then return end
    if BND.InChase and BND.InChase(src) then
        BND.Notify(src, '경찰 추격이 끝난 뒤에 팔 수 있어요.', 'error')
        return
    end
    -- 장물 가방 + 같이 사는 물건 (마약 등) 을 한 번에
    local kinds = { { item = Config.Loot.name, label = Config.Loot.label or '장물', price = Config.Loot.price } }
    for _, f in ipairs(Config.Fence or {}) do kinds[#kinds + 1] = f end
    local total, parts = 0, {}
    for _, k in ipairs(kinds) do
        local n = BND.CountItem(src, k.item)
        if n > 0 and BND.RemoveItem(src, k.item, n) then
            total = total + n * k.price
            parts[#parts + 1] = ('%s %d개'):format(k.label, n)
        end
    end
    if total <= 0 then
        BND.Notify(src, '팔 장물이 없어요.', 'error')
        return
    end
    Player.Functions.AddMoney('cash', total, 'bnd-underground-fence')
    local won = tostring(total):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
    BND.Notify(src, ('%s 를 %s원에 넘겼어요.'):format(table.concat(parts, ', '), won), 'success', 8000)
end)

--------------------------------------------------------------------------------
-- 갱단 저장 / 불러오기
--------------------------------------------------------------------------------
local UGGangs = loadJson('gangs', {})

local function registerSavedGangs()
    for key, data in pairs(UGGangs) do
        local ok, reason = exports['qb-core']:AddGang(key, { label = data.label, grades = Config.Gang.Grades })
        if ok then
            print(('^2[bnd_underground] 갱단 불러오기: %s (%s)^7'):format(data.label, key))
        elseif not (type(reason) == 'string' and reason:find('exist')) then
            print(('^1[bnd_underground] 갱단 불러오기 실패: %s (%s) 이유: %s^7'):format(data.label, key, tostring(reason)))
        end
    end
end

CreateThread(registerSavedGangs)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= 'qb-core' then return end
    SetTimeout(2000, function()
        QBCore = exports['qb-core']:GetCoreObject()
        registerSavedGangs()
        exports['qb-core']:AddItem(Config.Loot.name, LootItemData)
    end)
end)

local function allGangs()
    local ok, core = pcall(function() return exports['qb-core']:GetCoreObject() end)
    if ok and core and core.Shared and core.Shared.Gangs then return core.Shared.Gangs end
    return QBCore.Shared.Gangs or {}
end

local function labelTaken(label)
    for _, g in pairs(allGangs()) do
        if g.label == label then return true end
    end
    for _, g in pairs(UGGangs) do
        if g.label == label then return true end
    end
    return false
end

function BND.CountGangMembers(gangName)
    local set = {}
    local rows = MySQL.query.await("SELECT citizenid FROM players WHERE JSON_VALUE(gang, '$.name') = ?", { gangName }) or {}
    for _, r in ipairs(rows) do set[r.citizenid] = true end
    for _, P in pairs(QBCore.Functions.GetQBPlayers()) do
        local cid = P.PlayerData.citizenid
        if P.PlayerData.gang and P.PlayerData.gang.name == gangName then
            set[cid] = true
        else
            set[cid] = nil
        end
    end
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    return n
end

local function createGang(label, ownerSrc)
    local Owner = QBCore.Functions.GetPlayer(ownerSrc)
    if not Owner then return false, '신청자가 접속해 있지 않아요.' end
    local key = ('ug%d%02d'):format(os.time() % 100000000, math.random(0, 99))
    local ok, reason = exports['qb-core']:AddGang(key, { label = label, grades = Config.Gang.Grades })
    if not ok then return false, ('갱단 등록 실패: %s'):format(tostring(reason)) end
    UGGangs[key] = { label = label, owner = Owner.PlayerData.citizenid, created = os.time() }
    saveJson('gangs', UGGangs)
    Owner.Functions.SetGang(key, 3)
    return true, key
end

--------------------------------------------------------------------------------
-- 갱단 창설 신청 (기자 기사 필요)
--------------------------------------------------------------------------------
local Applications = {}
local AppSeq = 0

-- 언론 모드(bnd_press)가 켜져 있으면 창설 기사도 편집국장 승인을 거쳐 신문에 실려야 해요
local function pressRunning()
    return GetResourceState('bnd_press') == 'started'
end

local function reportersOnline()
    local list = {}
    for src, P in pairs(QBCore.Functions.GetQBPlayers()) do
        if P.PlayerData.job and P.PlayerData.job.name == Config.Gang.ReporterJob then
            list[#list + 1] = src
        end
    end
    return list
end

-- 갱단과 사업체 중 하나만 (bnd_group Config.OneGroupOnly)
local function groupConflict(src, kind)
    if GetResourceState('bnd_group') ~= 'started' then return false end
    local ok, hit, why = pcall(function() return exports['bnd_group']:GroupConflict(src, kind) end)
    if ok and hit then return true, why end
    return false
end

local function canFound(Player)
    if BND.GetRep(Player) > Config.Gang.MaxRep then
        return false, ('평판이 %d(%s) 이하여야 갱단을 만들 수 있어요. (지금 %d)'):format(Config.Gang.MaxRep, Config.RankOf(Config.Gang.MaxRep).name, BND.GetRep(Player))
    end
    local gang = Player.PlayerData.gang
    if gang and gang.name and gang.name ~= 'none' then
        return false, '이미 다른 조직에 들어가 있어요. 먼저 /gangleave 로 나와야 해요.'
    end
    local conflict, conflictWhy = groupConflict(Player.PlayerData.source, 'gang')
    if conflict then return false, conflictWhy end
    if Config.Gang.Cost > 0 and (Player.PlayerData.money.cash or 0) < Config.Gang.Cost then
        return false, ('창설 비용 현금 %d원이 필요해요.'):format(Config.Gang.Cost)
    end
    return true
end

local function expireApplications()
    local now = os.time()
    for id, app in pairs(Applications) do
        if now > app.expires then Applications[id] = nil end
    end
end

local function finishFounding(Player, label, reporterName, articleText)
    local src = Player.PlayerData.source
    if Config.Gang.Cost > 0 and not Player.Functions.RemoveMoney('cash', Config.Gang.Cost, 'bnd-gang-found') then
        return false, '창설 비용이 모자라요.'
    end
    local ok, result = createGang(label, src)
    if not ok then
        if Config.Gang.Cost > 0 then Player.Functions.AddMoney('cash', Config.Gang.Cost, 'bnd-gang-found-refund') end
        return false, result
    end
    if reporterName then
        TriggerClientEvent('chat:addMessage', -1, {
            color = { 235, 64, 52 },
            multiline = true,
            args = { ('[선누도방송국 속보] 기자 %s'):format(reporterName), articleText },
        })
        TriggerClientEvent('QBCore:Notify', -1, ('[속보] 신생 조직 "%s" 창설'):format(label), 'primary', 10000)
    end
    BND.Notify(src, ('갱단 "%s"이(가) 만들어졌어요! 당신이 보스예요. /ganginvite [ID] 로 조직원을 모으세요.'):format(label), 'success', 10000)
    return true
end

-- 갱단 창설 신청 (브로커 · 공장지대 소굴 한실장 공통). 돌려주는 값: 신청이 접수됐는지
local function applyGang(src, label)
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return false end
    if not BND.NearBroker(src, { 'gang' }) then return false end
    expireApplications()

    if type(label) ~= 'string' then return end
    label = label:gsub('^%s+', ''):gsub('%s+$', '')
    local len = utf8.len(label) or 0
    if len < Config.Gang.NameMin or len > Config.Gang.NameMax then
        BND.Notify(src, ('갱단 이름은 %d~%d글자로 해 주세요.'):format(Config.Gang.NameMin, Config.Gang.NameMax), 'error')
        return false
    end
    if labelTaken(label) then
        BND.Notify(src, '이미 있는 조직 이름이에요.', 'error')
        return false
    end
    local ok, reason = canFound(Player)
    if not ok then
        BND.Notify(src, reason, 'error', 7000)
        return false
    end
    for _, app in pairs(Applications) do
        if app.citizenid == Player.PlayerData.citizenid then
            BND.Notify(src, ('이미 신청한 갱단(#%d %s)이 있어요. 기자의 기사를 기다려 주세요.'):format(app.id, app.label), 'error', 7000)
            return false
        end
    end

    if not Config.Gang.RequireArticle then
        local done, why = finishFounding(Player, label)
        if not done then BND.Notify(src, why, 'error') end
        return done == true
    end

    AppSeq = AppSeq + 1
    Applications[AppSeq] = {
        id = AppSeq,
        label = label,
        citizenid = Player.PlayerData.citizenid,
        applicant = BND.CharName(Player),
        expires = os.time() + Config.Gang.ApplicationMinutes * 60,
    }
    if pressRunning() then
        BND.Notify(src, ('갱단 창설 신청 #%d "%s" 접수. 기자가 창설 기사를 쓰고 편집국장이 발행하면 갱단이 만들어져요. 발행될 때 접속해 있어야 해요. (%d분 안)'):format(AppSeq, label, Config.Gang.ApplicationMinutes), 'success', 12000)
    else
        BND.Notify(src, ('갱단 창설 신청 #%d "%s" 접수. 방송국 기자가 창설 기사를 내면 갱단이 만들어져요. (%d분 안)'):format(AppSeq, label, Config.Gang.ApplicationMinutes), 'success', 10000)
    end

    local reporters = reportersOnline()
    for _, r in ipairs(reporters) do
        local howTo
        if pressRunning() then
            howTo = '/news > 기사 쓰기 > 갱단 창설 기사로 써 주세요. 편집국장이 발행하면 창설돼요.'
        else
            howTo = ('/gangarticle %d 기사내용 으로 기사를 내면 창설돼요.'):format(AppSeq)
        end
        TriggerClientEvent('chat:addMessage', r, {
            color = { 235, 64, 52 },
            multiline = true,
            args = { '[방송국 제보]', ('갱단 창설 신청 #%d "%s" (신청자 %s). %s'):format(AppSeq, label, Applications[AppSeq].applicant, howTo) },
        })
        BND.Notify(r, ('새 갱단 창설 제보 #%d "%s"'):format(AppSeq, label), 'primary', 8000)
    end
    if #reporters == 0 then
        BND.Notify(src, '지금 접속한 기자가 없어요. 기자가 들어오면 /gangapps 로 신청을 볼 수 있어요.', 'primary', 8000)
    end
    return true
end

RegisterNetEvent('bnd_ug:server:applyGang', function(label) applyGang(source, label) end)
exports('ApplyGang', function(src, label) return applyGang(src, label) end)

-- 갱단 창설 창에 보여 줄 조건
QBCore.Functions.CreateCallback('bnd_ug:server:gangPanel', function(source, cb)
    local Player = QBCore.Functions.GetPlayer(source)
    if not Player then return cb(nil) end
    expireApplications()
    local rep = BND.GetRep(Player)
    local gang = Player.PlayerData.gang
    local inGang = gang and gang.name and gang.name ~= 'none'
    local cash = Player.PlayerData.money.cash or 0
    local pending = nil
    for _, app in pairs(Applications) do
        if app.citizenid == Player.PlayerData.citizenid then pending = { id = app.id, label = app.label, left = math.max(0, app.expires - os.time()) } end
    end
    local rows = {
        { label = ('창설자 평판 %d 이하'):format(Config.Gang.MaxRep), ok = rep <= Config.Gang.MaxRep, text = rep > Config.Gang.MaxRep and ('지금 %d'):format(rep) or nil },
        { label = '다니는 사업체 없음', ok = not groupConflict(source, 'gang'), text = groupConflict(source, 'gang') and '먼저 퇴사' or nil },
        { label = '소속된 조직 없음', ok = not inGang, text = inGang and (gang.label or gang.name) or nil },
    }
    if Config.Gang.Cost > 0 then
        rows[#rows + 1] = { label = ('창설 비용 현금 %s원'):format(tostring(Config.Gang.Cost):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')), ok = cash >= Config.Gang.Cost, text = cash < Config.Gang.Cost and '현금 부족' or nil }
    end
    if Config.Gang.RequireArticle then
        rows[#rows + 1] = { label = '갱단 설립 기사', ok = nil, text = pending and '기사 기다리는 중' or '신청 후 기자가 작성' }
    end
    rows[#rows + 1] = { label = '이미 낸 신청 없음', ok = pending == nil, text = pending and ('#%d %s'):format(pending.id, pending.label) or nil }
    cb({
        rows = rows,
        requireArticle = Config.Gang.RequireArticle,
        minutes = Config.Gang.ApplicationMinutes,
        nameMin = Config.Gang.NameMin, nameMax = Config.Gang.NameMax,
        maxMembers = Config.Gang.MaxMembers,
        pending = pending,
    })
end)

QBCore.Commands.Add('gangapps', '기다리는 갱단 창설 신청 보기 (기자)', {}, false, function(source)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player or Player.PlayerData.job.name ~= Config.Gang.ReporterJob then
        BND.Notify(src, '방송국 기자만 볼 수 있어요.', 'error')
        return
    end
    expireApplications()
    local any = false
    for id, app in pairs(Applications) do
        any = true
        TriggerClientEvent('chat:addMessage', src, {
            color = { 235, 64, 52 },
            args = { ('[신청 #%d]'):format(id), ('"%s" 신청자 %s'):format(app.label, app.applicant) },
        })
    end
    if not any then BND.Notify(src, '기다리는 신청이 없어요.', 'primary') end
end, 'user')

QBCore.Commands.Add('gangarticle', '갱단 창설 기사 내기 (기자)', {
    { name = '신청번호', help = '/gangapps 에 나오는 번호' },
    { name = '기사내용', help = '모두에게 나갈 기사 내용' },
}, true, function(source, args)
    local src = source
    local Reporter = QBCore.Functions.GetPlayer(src)
    if not Reporter or Reporter.PlayerData.job.name ~= Config.Gang.ReporterJob then
        BND.Notify(src, '방송국 기자만 창설 기사를 낼 수 있어요.', 'error')
        return
    end
    if pressRunning() then
        BND.Notify(src, '창설 기사는 /news > 기사 쓰기 > 갱단 창설 기사로 써 주세요. 편집국장이 발행하면 창설돼요.', 'error', 9000)
        return
    end
    expireApplications()
    local id = tonumber(args[1])
    local app = id and Applications[id]
    if not app then
        BND.Notify(src, '그 번호의 신청이 없어요. /gangapps 로 확인해 주세요.', 'error')
        return
    end
    table.remove(args, 1)
    local article = table.concat(args, ' ')
    if utf8.len(article) == nil or utf8.len(article) < 5 then
        BND.Notify(src, '기사 내용을 5글자 이상 써 주세요.', 'error')
        return
    end
    local Applicant = QBCore.Functions.GetPlayerByCitizenId(app.citizenid)
    if not Applicant then
        BND.Notify(src, '신청자가 접속해 있을 때 기사를 내 주세요.', 'error')
        return
    end
    local ok, reason = canFound(Applicant)
    if not ok then
        BND.Notify(src, '신청자가 지금은 창설 조건이 안 돼요.', 'error')
        BND.Notify(Applicant.PlayerData.source, reason, 'error', 7000)
        return
    end
    if labelTaken(app.label) then
        Applications[id] = nil
        BND.Notify(src, '그 사이에 같은 이름의 조직이 생겼어요. 신청을 취소했어요.', 'error')
        return
    end
    local done, why = finishFounding(Applicant, app.label, BND.CharName(Reporter), article)
    if not done then
        BND.Notify(src, why, 'error')
        return
    end
    Applications[id] = nil
    if Config.Gang.ReporterReward > 0 then
        Reporter.Functions.AddMoney('bank', Config.Gang.ReporterReward, 'bnd-gang-article')
        BND.Notify(src, ('창설 기사 원고료 %d원이 입금됐어요.'):format(Config.Gang.ReporterReward), 'success')
    end
end, 'user')

--------------------------------------------------------------------------------
-- 언론 모드(bnd_press)에서 쓰는 기능: 창설 기사가 발행되면 갱단 창설
--   신청 번호는 서버를 다시 켜면 처음부터 다시 매겨져서, 번호 + 신청자 + 이름이 모두 맞을 때만 처리해요.
--------------------------------------------------------------------------------
local function checkApplication(id, citizenid, label)
    expireApplications()
    local app = Applications[tonumber(id) or -1]
    if not app or (citizenid and app.citizenid ~= citizenid) or (label and app.label ~= label) then
        return false, '그 갱단 창설 신청이 없어요. (시간이 지났거나 이미 처리됐어요)'
    end
    local Applicant = QBCore.Functions.GetPlayerByCitizenId(app.citizenid)
    if not Applicant then
        return false, ('신청자 %s님이 접속해 있을 때 발행할 수 있어요.'):format(app.applicant)
    end
    local ok, reason = canFound(Applicant)
    if not ok then
        return false, '신청자가 지금은 창설 조건이 안 돼요. ' .. reason
    end
    if labelTaken(app.label) then
        Applications[app.id] = nil
        return false, '그 사이에 같은 이름의 조직이 생겨서 신청이 취소됐어요.'
    end
    return true, nil, app, Applicant
end

exports('GetGangApplications', function()
    expireApplications()
    local list = {}
    for id, app in pairs(Applications) do
        list[#list + 1] = {
            id = id,
            label = app.label,
            applicant = app.applicant,
            citizenid = app.citizenid,
            minutesLeft = math.max(0, math.ceil((app.expires - os.time()) / 60)),
        }
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end)

exports('CheckGangApplication', function(id, citizenid, label)
    local ok, reason = checkApplication(id, citizenid, label)
    return { ok = ok, reason = reason }
end)

exports('FoundGangFromArticle', function(id, citizenid, label)
    local ok, reason, app, Applicant = checkApplication(id, citizenid, label)
    if not ok then return { ok = false, reason = reason } end
    local done, why = finishFounding(Applicant, app.label)
    if not done then return { ok = false, reason = why } end
    Applications[app.id] = nil
    return { ok = true, label = app.label }
end)

--------------------------------------------------------------------------------
-- 갱단 관리 명령어 (모든 조직에서 사용 가능)
--------------------------------------------------------------------------------
local Invites = {}

local function gangOf(Player)
    local g = Player and Player.PlayerData.gang
    if not g or not g.name or g.name == 'none' then return nil end
    return g
end

local function gangLevel(g)
    return (g and g.grade and tonumber(g.grade.level)) or 0
end

QBCore.Commands.Add('ganginvite', '조직에 사람 초대하기', {
    { name = 'ID', help = '초대할 플레이어 번호' },
}, true, function(source, args)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    local g = gangOf(Player)
    if not g then return BND.Notify(src, '조직에 들어가 있지 않아요.', 'error') end
    if not g.isboss and gangLevel(g) < Config.Gang.InviteMinGrade then
        return BND.Notify(src, '간부 이상만 초대할 수 있어요.', 'error')
    end
    local target = tonumber(args[1])
    local Target = target and QBCore.Functions.GetPlayer(target)
    if not Target then return BND.Notify(src, '그 번호의 플레이어가 없어요.', 'error') end
    if gangOf(Target) then return BND.Notify(src, '상대가 이미 다른 조직에 있어요.', 'error') end
    if groupConflict(target, 'gang') then return BND.Notify(src, '상대가 사업체에 다니고 있어서 초대할 수 없어요.', 'error') end
    local srcC, tgtC = BND.PlayerCoords(src), BND.PlayerCoords(target)
    if not srcC or not tgtC or #(srcC - tgtC) > 10.0 then
        return BND.Notify(src, '초대할 사람이 가까이(10m 안) 있어야 해요.', 'error')
    end
    if BND.CountGangMembers(g.name) >= Config.Gang.MaxMembers then
        return BND.Notify(src, ('조직 인원이 가득 찼어요. (최대 %d명)'):format(Config.Gang.MaxMembers), 'error')
    end
    Invites[target] = { gang = g.name, label = g.label, expires = os.time() + 60 }
    BND.Notify(src, ('%s에게 초대를 보냈어요.'):format(BND.CharName(Target)), 'success')
    BND.Notify(target, ('"%s"에서 초대가 왔어요. 60초 안에 /gangaccept 를 치면 들어가요.'):format(g.label), 'primary', 10000)
end, 'user')

QBCore.Commands.Add('gangaccept', '받은 조직 초대 수락하기', {}, false, function(source)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    local inv = Invites[src]
    Invites[src] = nil
    if not Player or not inv or os.time() > inv.expires then
        return BND.Notify(src, '받은 초대가 없거나 시간이 지났어요.', 'error')
    end
    if gangOf(Player) then return BND.Notify(src, '이미 조직에 들어가 있어요.', 'error') end
    local conflict, why = groupConflict(src, 'gang')
    if conflict then return BND.Notify(src, why, 'error', 8000) end
    if BND.CountGangMembers(inv.gang) >= Config.Gang.MaxMembers then
        return BND.Notify(src, '그 조직은 인원이 가득 찼어요.', 'error')
    end
    Player.Functions.SetGang(inv.gang, 0)
    BND.Notify(src, ('"%s"에 들어갔어요.'):format(inv.label), 'success')
end, 'user')

QBCore.Commands.Add('gangkick', '조직원 내보내기 (보스)', {
    { name = 'ID', help = '내보낼 플레이어 번호' },
}, true, function(source, args)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    local g = gangOf(Player)
    if not g or not g.isboss then return BND.Notify(src, '보스만 내보낼 수 있어요.', 'error') end
    local target = tonumber(args[1])
    local Target = target and QBCore.Functions.GetPlayer(target)
    local tg = gangOf(Target)
    if not tg or tg.name ~= g.name or target == src then
        return BND.Notify(src, '우리 조직원이 아니에요.', 'error')
    end
    Target.Functions.SetGang('none', 0)
    BND.Notify(src, ('%s을(를) 내보냈어요.'):format(BND.CharName(Target)), 'success')
    BND.Notify(target, ('"%s"에서 쫓겨났어요.'):format(g.label), 'error')
end, 'user')

QBCore.Commands.Add('gangpromote', '조직원 등급 바꾸기 (보스)', {
    { name = 'ID', help = '플레이어 번호' },
    { name = '등급', help = '0 조직원, 1 행동대원, 2 간부' },
}, true, function(source, args)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    local g = gangOf(Player)
    if not g or not g.isboss then return BND.Notify(src, '보스만 등급을 바꿀 수 있어요.', 'error') end
    local target = tonumber(args[1])
    local grade = tonumber(args[2])
    local Target = target and QBCore.Functions.GetPlayer(target)
    local tg = gangOf(Target)
    if not tg or tg.name ~= g.name or target == src then
        return BND.Notify(src, '우리 조직원이 아니에요.', 'error')
    end
    if not grade or grade < 0 or grade > 2 then
        return BND.Notify(src, '등급은 0~2 중에서 골라 주세요.', 'error')
    end
    Target.Functions.SetGang(g.name, grade)
    BND.Notify(src, '등급을 바꿨어요.', 'success')
    BND.Notify(target, '조직 등급이 바뀌었어요. /gang 으로 확인해 보세요.', 'primary')
end, 'user')

QBCore.Commands.Add('gangleave', '조직에서 나가기', {}, false, function(source)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    local g = gangOf(Player)
    if not g then return BND.Notify(src, '조직에 들어가 있지 않아요.', 'error') end
    if g.isboss then return BND.Notify(src, '보스는 나갈 수 없어요. 조직을 없애려면 /gangdisband', 'error') end
    Player.Functions.SetGang('none', 0)
    BND.Notify(src, ('"%s"에서 나왔어요.'):format(g.label), 'success')
end, 'user')

QBCore.Commands.Add('gangdisband', '언더그라운드에서 만든 조직 해체하기 (보스)', {}, false, function(source)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    local g = gangOf(Player)
    if not g or not g.isboss then return BND.Notify(src, '보스만 해체할 수 있어요.', 'error') end
    if not UGGangs[g.name] then
        return BND.Notify(src, '운영자가 만든 조직은 해체할 수 없어요.', 'error')
    end
    UGGangs[g.name] = nil
    saveJson('gangs', UGGangs)
    for psrc, P in pairs(QBCore.Functions.GetQBPlayers()) do
        if P.PlayerData.gang and P.PlayerData.gang.name == g.name then
            P.Functions.SetGang('none', 0)
            BND.Notify(psrc, ('"%s"이(가) 해체됐어요.'):format(g.label), 'error', 8000)
        end
    end
    print(('^3[bnd_underground] 갱단 해체: %s (%s). 접속 안 한 조직원은 서버 재시작 후 무소속이 돼요.^7'):format(g.label, g.name))
end, 'user')

AddEventHandler('playerDropped', function()
    Invites[source] = nil
end)

-- 접속할 때도 확인 (접속 안 했을 때 기사 등으로 평판이 오른 경우)
AddEventHandler('QBCore:Server:PlayerLoaded', function(Player)
    if Player then SetTimeout(3000, function() gangKickCheck(Player, BND.GetRep(Player)) end) end
end)
