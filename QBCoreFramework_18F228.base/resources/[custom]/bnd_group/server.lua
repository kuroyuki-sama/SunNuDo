-- 선누도 그룹 시스템 (봉누도2식 그룹 MDT 서버)
--  · 갱단: QBCore 갱단(PlayerData.gang)이 소속 기준 · 키 = 갱 이름
--  · 사업체(합법): 플레이어 metadata.business = 사업체 id 가 소속 기준 · 키 = 'biz:' .. id (bnd_business 가 만들어요)
--  · 갱단과 사업체는 하나만 할 수 있어요 (Config.OneGroupOnly · false 면 둘 다 가능). MDT 요청마다 data._kind ('gang' | 'business') 로 골라요
--  · 저장: bnd_group/groups.json
local QBCore = exports['qb-core']:GetCoreObject()
local RES = GetCurrentResourceName()

local G = {}          -- [gangKey] = 그룹
local Duty = {}       -- [citizenid] = true (근무 중)
local Invites, InviteSeq = {}, 0
local dirty = false

--------------------------------------------------------------------------------
-- 저장
--------------------------------------------------------------------------------
do
    local raw = LoadResourceFile(RES, 'groups.json')
    local ok, data = pcall(json.decode, raw or '{}')
    if ok and type(data) == 'table' then G = data end
end
local function save() dirty = true end
CreateThread(function()
    while true do
        Wait(3000)
        if dirty then
            dirty = false
            SaveResourceFile(RES, 'groups.json', json.encode(G), -1)
        end
    end
end)
AddEventHandler('onResourceStop', function(r) if r == RES and dirty then SaveResourceFile(RES, 'groups.json', json.encode(G), -1) end end)

--------------------------------------------------------------------------------
-- 도우미
--------------------------------------------------------------------------------
local function now() return os.time() end
local function clean(s, n) return tostring(s or ''):gsub('[%c<>]', ' '):gsub('^%s+', ''):gsub('%s+$', ''):sub(1, n or 200) end
local function charName(P)
    local ci = P and P.PlayerData.charinfo or {}
    local n = (ci.lastname or '') .. (ci.firstname or '')
    return n ~= '' and n or '이름 없음'
end
local function trim(list, n) while #list > n do table.remove(list, 1) end end
local function gangOf(P) local g = P and P.PlayerData.gang or {} return (g.name and g.name ~= 'none') and g.name or nil end
local function bizOf(P) local b = P and P.PlayerData.metadata and P.PlayerData.metadata.business return (b and b ~= '' and b ~= false) and tostring(b) or nil end
-- 갱단과 사업체 중 하나만: kind('gang' | 'business') 에 들어가려는데 다른 쪽에 이미 있으면 true
local function conflictOf(P, kind)
    if Config.OneGroupOnly == false or not P then return false end
    if kind == 'business' then return gangOf(P) ~= nil end
    return bizOf(P) ~= nil
end
local function conflictText(kind)
    return kind == 'business' and '갱단에 들어가 있으면 사업체를 할 수 없어요. 먼저 갱단에서 나오세요.' or '사업체에 다니면 갱단을 할 수 없어요. 먼저 사업체에서 퇴사하세요.'
end
local function bizKey(id) return 'biz:' .. tostring(id) end
-- 이 그룹에 지금 소속인지 (갱단은 갱 이름 · 사업체는 metadata.business)
local function belongs(g, P)
    if g.type == 'business' then return bizOf(P) ~= nil and bizKey(bizOf(P)) == g.key end
    return gangOf(P) == g.key
end
-- 갱단 이름: 언더그라운드에서 새로 만든 갱단(ug…)은 이 모드가 처음 받은 QBCore 사본에 없어서
-- 이름 대신 키(ug9707419552)가 보였어요 → qb-core 에서 최신 목록을 다시 받아요 (찾으면 기억)
local LabelCache = {}
local function gangLabel(key, P)
    if not key or key == 'none' then return key end
    if LabelCache[key] then return LabelCache[key] end
    local label
    local ok, core = pcall(function() return exports['qb-core']:GetCoreObject() end)
    local def = ok and core and core.Shared and core.Shared.Gangs and core.Shared.Gangs[key]
    if def and def.label then label = def.label end
    if not label then
        local g = QBCore.Shared.Gangs and QBCore.Shared.Gangs[key]
        label = g and g.label or nil
    end
    if not label and P and P.PlayerData.gang and P.PlayerData.gang.name == key and P.PlayerData.gang.label and P.PlayerData.gang.label ~= key then
        label = P.PlayerData.gang.label
    end
    if label and label ~= key then LabelCache[key] = label return label end
    return key
end

local function newGroup(key, P)
    local typ = 'gang'
    local ranks = {}
    for i, r in ipairs(Config.DefaultRanks[typ] or Config.DefaultRanks.gang) do
        ranks[i] = { id = r.id, name = r.name, boss = r.boss == true, perms = r.perms or {} }
    end
    G[key] = { key = key, label = gangLabel(key), type = typ, emoji = '', rate = Config.DefaultRate, balance = 0,
        ranks = ranks, members = {}, notices = {}, posts = {}, chat = {}, log = {}, ledger = {}, seq = 0, created = now() }
    save()
    return G[key]
end

local function nextId(g) g.seq = (g.seq or 0) + 1 return g.seq end
local function addLog(g, text) g.log[#g.log + 1] = { at = now(), text = text } trim(g.log, Config.KeepLog) save() end
local function rankById(g, id) for i, r in ipairs(g.ranks) do if r.id == id then return r, i end end end
local function lowestRank(g) return g.ranks[#g.ranks] end
local function bossRank(g) for _, r in ipairs(g.ranks) do if r.boss then return r end end end

-- QBCore 갱 등급 → 우리 계급 (처음 들어온 사람)
local function rankForGrade(g, P)
    local gr = P.PlayerData.gang and P.PlayerData.gang.grade or {}
    if gr.isboss then return bossRank(g).id end
    local lvl = tonumber(gr.level) or 0
    -- 아래에서부터 등급 수만큼 올라가요 (boss 제외)
    local idx = math.max(2, #g.ranks - lvl)
    return g.ranks[idx].id
end

-- 우리 계급 → QBCore 갱 등급 (두목 = 최고 등급, 나머지는 아래에서부터)
local function gradeForRank(g, rankId)
    local def = QBCore.Shared.Gangs and QBCore.Shared.Gangs[g.key]
    local top = 0
    if def and def.grades then for k in pairs(def.grades) do top = math.max(top, tonumber(k) or 0) end end
    local r, i = rankById(g, rankId)
    if not r then return 0 end
    if r.boss then return top end
    return math.max(0, math.min(top - 1, #g.ranks - i))
end

-- 이 사람의 그룹 (없으면 만들고, 처음 보면 구성원으로 넣어요)
--   kind: 'gang'(기본) · 'business'
local function groupOf(P, kind)
    if kind == 'business' then
        local id = bizOf(P)
        local g = id and G[bizKey(id)]
        if not g then
            if id then P.Functions.SetMetaData('business', nil) end   -- 없어진 사업체 (폐업 · 예전 방식) 소속은 지워요
            return nil
        end
        local cid = P.PlayerData.citizenid
        local m = g.members[cid]
        if not m then
            g.members[cid] = { rank = lowestRank(g).id, name = charName(P), joined = now() }
            m = g.members[cid]
            save()
        end
        if not rankById(g, m.rank) then m.rank = lowestRank(g).id end
        m.name = charName(P)
        return g, m
    end
    local key = gangOf(P)
    if not key then return nil end
    local g = G[key] or newGroup(key, P)
    local cid = P.PlayerData.citizenid
    local m = g.members[cid]
    if not m then
        g.members[cid] = { rank = rankForGrade(g, P), name = charName(P), joined = now() }
        addLog(g, ('%s 님이 그룹에 들어왔어요.'):format(charName(P)))
        m = g.members[cid]
    end
    if not rankById(g, m.rank) then m.rank = lowestRank(g).id end
    m.name = charName(P)
    if g.label == g.key or not g.label then
        local l = gangLabel(key, P)
        if l ~= g.label then g.label = l save() end
    end
    return g, m
end

local function permsOf(g, m)
    local r = rankById(g, m.rank) or lowestRank(g)
    if r.boss then return { notice = true, hire = true, fire = true, rank = true, account = true, admin = true, boss = true } end
    local p = {}
    for k, v in pairs(r.perms or {}) do p[k] = v == true end
    return p
end

local function onlineByCid()
    local map = {}
    for s, OP in pairs(QBCore.Functions.GetQBPlayers()) do map[OP.PlayerData.citizenid] = { src = s, P = OP } end
    return map
end

-- QBCore 기준으로 구성원 목록 맞추기 (나간 사람 정리 · 접속 안 한 사람 포함)
local function syncMembers(g)
    if g.type == 'business' then
        -- 사업체: 구성원 목록이 기준 · 접속한 사람의 metadata 가 다르면 (다른 곳으로 옮겼거나 해산) 빼요
        for cid, o in pairs(onlineByCid()) do
            if g.members[cid] and not belongs(g, o.P) then g.members[cid] = nil Duty[cid] = nil save() end
        end
        return
    end
    local rows = MySQL.query.await("SELECT citizenid, charinfo FROM players WHERE JSON_VALID(gang) AND JSON_UNQUOTE(JSON_EXTRACT(gang, '$.name')) = ?", { g.key }) or {}
    local inDb = {}
    for _, row in ipairs(rows) do
        inDb[row.citizenid] = true
        if not g.members[row.citizenid] then
            local ci = json.decode(row.charinfo or '{}') or {}
            g.members[row.citizenid] = { rank = lowestRank(g).id, name = (ci.lastname or '') .. (ci.firstname or ''), joined = now() }
        end
    end
    local on = onlineByCid()
    for cid in pairs(g.members) do
        local o = on[cid]
        local still = (o and gangOf(o.P) == g.key) or (not o and inDb[cid])
        if not still then g.members[cid] = nil Duty[cid] = nil save() end
    end
end

local function memberCount(g) local n = 0 for _ in pairs(g.members) do n = n + 1 end return n end

local function pushMembers(g, kind, data, exceptCid)
    for cid, o in pairs(onlineByCid()) do
        if g.members[cid] and belongs(g, o.P) and cid ~= exceptCid then
            TriggerClientEvent('bnd_group:client:update', o.src, kind, data)
        end
    end
end

-- QBCore 갱 등급 바꾸기 (온라인 · 오프라인)
local function setGang(cid, key, grade)
    local o = onlineByCid()[cid]
    if o then o.P.Functions.SetGang(key, grade) return end
    local gang = { name = key, label = key ~= 'none' and gangLabel(key) or '무소속', isboss = false, grade = { level = grade, name = '' } }
    if key ~= 'none' then
        local def = QBCore.Shared.Gangs and QBCore.Shared.Gangs[key]
        local gd = def and def.grades and def.grades[tostring(grade)]
        if gd then gang.grade.name = gd.name gang.isboss = gd.isboss == true gang.grade.isboss = gd.isboss == true end
    end
    MySQL.update.await('UPDATE players SET gang = ? WHERE citizenid = ?', { json.encode(gang), cid })
end

-- 사업체 소속 바꾸기 (온라인 · 오프라인) · id = nil 이면 빼요
local function badgeRefresh(src)
    if GetResourceState('bnd_identity') == 'started' then SetTimeout(300, function() TriggerEvent('bnd_id:server:refreshBadges', src) end) end
end
local function setBiz(cid, id)
    local o = onlineByCid()[cid]
    if o then o.P.Functions.SetMetaData('business', id or nil) badgeRefresh(o.src) return end
    if id then
        MySQL.update.await("UPDATE players SET metadata = JSON_SET(metadata, '$.business', ?) WHERE citizenid = ?", { id, cid })
    else
        MySQL.update.await("UPDATE players SET metadata = JSON_REMOVE(metadata, '$.business') WHERE citizenid = ? AND JSON_VALID(metadata)", { cid })
    end
end
-- 그룹 종류에 맞게 소속 정하기 / 빼기
local function setMembership(g, cid, rankId)
    if g.type == 'business' then setBiz(cid, rankId and g.key:sub(5) or nil) return end
    if rankId then setGang(cid, g.key, gradeForRank(g, rankId)) else setGang(cid, 'none', 0) end
end

local function fail(msg) return { ok = false, error = msg } end

--------------------------------------------------------------------------------
-- MDT 요청
--------------------------------------------------------------------------------
local H = {}

local function cookBid(g) return tostring(g.key):sub(5) end   -- 'biz:ID' → ID
local function cookIsRestaurant(g)
    if g.type ~= 'business' or GetResourceState('bnd_cook') ~= 'started' then return false end
    local ok, ri = pcall(function() return exports.bnd_cook:CookRestaurantOf(cookBid(g)) end)
    return ok and ri ~= nil
end

-- 폐차 수리 탭 (튜닝샵 사업체만 · bnd_salvage 연동)
local function salvageShop(g) return g.type == 'business' and cookBid(g) == 'tuning' and GetResourceState('bnd_salvage') == 'started' end

local function overview(src, P, g, m)
    syncMembers(g)
    local on = onlineByCid()
    local list = {}
    for cid, mm in pairs(g.members) do
        local r, idx = rankById(g, mm.rank)
        local o = on[cid]
        list[#list + 1] = { cid = cid, name = mm.name, rank = mm.rank, rankName = r and r.name or '', order = idx or 99, boss = r and r.boss or false,
            online = o ~= nil, duty = Duty[cid] == true, joined = mm.joined, me = cid == P.PlayerData.citizenid,
            phone = o and o.P.PlayerData.charinfo and o.P.PlayerData.charinfo.phone or nil }
    end
    table.sort(list, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        if a.online ~= b.online then return a.online end
        return a.name < b.name
    end)
    local ranks = {}
    for i, r in ipairs(g.ranks) do ranks[i] = { id = r.id, name = r.name, boss = r.boss, perms = r.perms or {} } end
    local myRank = rankById(g, m.rank)
    return {
        ok = true, cook = cookIsRestaurant(g), salvage = salvageShop(g), key = g.key, label = g.label, type = g.type, emoji = g.emoji or '', balance = g.balance, rate = g.rate,
        account = Config.Account ~= false or (g.balance or 0) > 0,
        max = Config.MaxMembers, members = list, count = #list, ranks = ranks, perms = permsOf(g, m), permLabels = Config.PermLabels,
        me = { cid = P.PlayerData.citizenid, name = m.name, rank = m.rank, rankName = myRank and myRank.name or '', duty = Duty[P.PlayerData.citizenid] == true, joined = m.joined },
        notices = { table.unpack(g.notices, math.max(1, #g.notices - 2)) },
        postCount = #g.posts, chatCount = #g.chat, maxRate = Config.MaxRate,
    }
end

H.overview = function(src, P, g, m) return overview(src, P, g, m) end

H.duty = function(src, P, g, m)
    if g.type == 'gang' then return fail('갱단은 근무가 없어요.') end
    local cid = P.PlayerData.citizenid
    Duty[cid] = not Duty[cid] or nil
    pushMembers(g, 'members', {})
    return { ok = true, duty = Duty[cid] == true }
end

-- 공지
H.notices = function(src, P, g, m) return { ok = true, list = g.notices } end
H['notice.add'] = function(src, P, g, m, d)
    if not permsOf(g, m).notice then return fail('공지는 사장이나 간부만 쓸 수 있어요.') end
    local title, body = clean(d.title, 60), clean(d.body, 1200)
    if #title < 2 or #body < 2 then return fail('제목과 내용을 적어 주세요.') end
    local n = { id = nextId(g), title = title, body = body, by = m.name, at = now() }
    g.notices[#g.notices + 1] = n
    trim(g.notices, Config.KeepPosts)
    addLog(g, ('%s 님이 공지 "%s"를 올렸어요.'):format(m.name, title))
    pushMembers(g, 'notice', { title = title }, P.PlayerData.citizenid)
    return { ok = true }
end
H['notice.del'] = function(src, P, g, m, d)
    if not permsOf(g, m).notice then return fail('권한이 없어요.') end
    for i, n in ipairs(g.notices) do if n.id == tonumber(d.id) then table.remove(g.notices, i) save() return { ok = true } end end
    return fail('이미 지워진 공지예요.')
end

-- 사내 게시판: 사용자 요청으로 뺐어요 (12-12). 아래 요청은 남겨 두지만 MDT 에서 부르지 않아요
H.posts = function(src, P, g, m)
    local me, admin = P.PlayerData.citizenid, permsOf(g, m).admin
    local out = {}
    for i = #g.posts, 1, -1 do
        local p = g.posts[i]
        out[#out + 1] = { id = p.id, title = p.title, body = p.body, anon = p.anon, at = p.at, by = p.anon and '익명' or p.byName,
            mine = p.by == me, canDel = p.by == me or admin, comments = p.comments or {} }
    end
    return { ok = true, list = out }
end
H['post.add'] = function(src, P, g, m, d)
    local title, body = clean(d.title, 60), clean(d.body, 1500)
    if #title < 2 or #body < 2 then return fail('제목과 내용을 적어 주세요.') end
    g.posts[#g.posts + 1] = { id = nextId(g), title = title, body = body, anon = d.anon == true, by = P.PlayerData.citizenid, byName = m.name, at = now(), comments = {} }
    trim(g.posts, Config.KeepPosts)
    save()
    return { ok = true }
end
H['post.comment'] = function(src, P, g, m, d)
    local text = clean(d.text, 300)
    if #text < 1 then return fail('댓글을 적어 주세요.') end
    for _, p in ipairs(g.posts) do
        if p.id == tonumber(d.id) then
            p.comments = p.comments or {}
            p.comments[#p.comments + 1] = { by = d.anon == true and '익명' or m.name, text = text, at = now() }
            trim(p.comments, 50)
            save()
            return { ok = true }
        end
    end
    return fail('글을 찾을 수 없어요.')
end
H['post.del'] = function(src, P, g, m, d)
    for i, p in ipairs(g.posts) do
        if p.id == tonumber(d.id) then
            if p.by ~= P.PlayerData.citizenid and not permsOf(g, m).admin then return fail('내 글만 지울 수 있어요.') end
            table.remove(g.posts, i) save()
            return { ok = true }
        end
    end
    return fail('이미 지워진 글이에요.')
end

-- 전체 채팅방
H.chat = function(src, P, g, m)
    local me = P.PlayerData.citizenid
    local out = {}
    for i, c in ipairs(g.chat) do out[i] = { id = c.id, name = c.name, text = c.text, at = c.at, mine = c.by == me } end
    return { ok = true, list = out }
end
H['chat.send'] = function(src, P, g, m, d)
    local text = clean(d.text, 300)
    if #text < 1 then return fail('메시지를 적어 주세요.') end
    local c = { id = nextId(g), by = P.PlayerData.citizenid, name = m.name, text = text, at = now() }
    g.chat[#g.chat + 1] = c
    trim(g.chat, Config.KeepChat)
    save()
    pushMembers(g, 'chat', { name = m.name, text = text, label = g.label, biz = g.type == 'business' }, P.PlayerData.citizenid)
    return { ok = true }
end

-- 공용 계좌
H.account = function(src, P, g, m)
    local out = {}
    for i = #g.ledger, math.max(1, #g.ledger - 60), -1 do out[#out + 1] = g.ledger[i] end
    return { ok = true, balance = g.balance, rate = g.rate, maxRate = Config.MaxRate, ledger = out, canManage = permsOf(g, m).account == true, disabled = Config.Account == false }
end
local function ledger(g, kind, amount, by, note)
    g.ledger[#g.ledger + 1] = { at = now(), kind = kind, amount = amount, by = by, note = note, balance = g.balance }
    trim(g.ledger, Config.KeepLog)
    save()
end
H['account.rate'] = function(src, P, g, m, d)
    if Config.Account == false then return fail('공용 계좌 기능이 꺼져 있어요.') end
    if not permsOf(g, m).account then return fail('공용 계좌는 사장이나 권한 있는 사람만 관리해요.') end
    local r = math.floor(tonumber(d.rate) or -1)
    if r < 0 or r > Config.MaxRate then return fail(('0~%d%% 사이로 정해 주세요.'):format(Config.MaxRate)) end
    g.rate = r
    addLog(g, ('%s 님이 공용 계좌 입금 비율을 %d%%로 바꿨어요.'):format(m.name, r))
    return { ok = true }
end
H['account.withdraw'] = function(src, P, g, m, d)
    if not permsOf(g, m).account then return fail('출금 권한이 없어요.') end
    local a = math.floor(tonumber(d.amount) or 0)
    if a <= 0 then return fail('금액을 적어 주세요.') end
    if a > g.balance then return fail('공용 계좌 잔액이 모자라요.') end
    local to = d.to == 'bank' and 'bank' or 'cash'
    g.balance = g.balance - a
    P.Functions.AddMoney(to, a, 'bnd-group-withdraw')
    ledger(g, 'out', a, m.name, to == 'bank' and '출금 (예금)' or '출금 (현금)')
    addLog(g, ('%s 님이 공용 계좌에서 %s원을 출금했어요.'):format(m.name, a))
    return { ok = true }
end
H['account.deposit'] = function(src, P, g, m, d)
    if Config.Account == false then return fail('공용 계좌 기능이 꺼져 있어요. (남은 잔액 출금만 돼요)') end
    local a = math.floor(tonumber(d.amount) or 0)
    if a <= 0 then return fail('금액을 적어 주세요.') end
    local from = d.from == 'bank' and 'bank' or 'cash'
    if (P.PlayerData.money[from] or 0) < a then return fail(from == 'bank' and '예금이 모자라요.' or '현금이 모자라요.') end
    if not P.Functions.RemoveMoney(from, a, 'bnd-group-deposit') then return fail('입금하지 못했어요.') end
    g.balance = g.balance + a
    ledger(g, 'in', a, m.name, from == 'bank' and '입금 (예금)' or '입금 (현금)')
    return { ok = true }
end

-- 인사 관리
H.players = function(src, P, g, m)
    if not permsOf(g, m).hire then return fail('고용 권한이 없어요.') end
    local list = {}
    for s, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        local free = g.type == 'business' and not bizOf(OP) or (g.type ~= 'business' and not gangOf(OP))
        if free and s ~= src and not conflictOf(OP, g.type) then list[#list + 1] = { id = s, name = charName(OP) } end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return { ok = true, list = list }
end
H.hire = function(src, P, g, m, d)
    if not permsOf(g, m).hire then return fail('고용 권한이 없어요.') end
    syncMembers(g)
    if memberCount(g) >= Config.MaxMembers then return fail(('그룹은 최대 %d명이에요.'):format(Config.MaxMembers)) end
    local T = QBCore.Functions.GetPlayer(tonumber(d.target) or -1)
    if not T then return fail('접속 중인 사람만 고용할 수 있어요.') end
    if g.type == 'business' then
        if bizOf(T) then return fail('이미 다른 사업체에 다니는 사람이에요.') end
    elseif gangOf(T) then return fail('이미 다른 그룹에 있는 사람이에요.') end
    -- 갱단인 걸 사장에게 알려 주지 않도록 이유는 뭉뚱그려 말해요
    if conflictOf(T, g.type) then return fail('이미 다른 사업체나 조직에 소속된 사람이라 고용할 수 없어요.') end
    -- 갱단은 평판 조건 (봉누도2: 악명 · 흉악 · 극악만 가입)
    if g.type == 'gang' and GetResourceState('bnd_underground') == 'started' then
        local okRep, rep = pcall(function() return exports.bnd_underground:GetRep(T.PlayerData.source) end)
        local need = Config.GangJoinMaxRep or -200
        if okRep and tonumber(rep) and tonumber(rep) > need then return fail('갱단은 평판이 악명 이하인 사람만 들어올 수 있어요.') end
    end
    InviteSeq = InviteSeq + 1
    Invites[InviteSeq] = { key = g.key, from = src, fromName = m.name, target = T.PlayerData.source, untilT = now() + Config.InviteSeconds }
    TriggerClientEvent('bnd_group:client:invite', T.PlayerData.source, { id = InviteSeq, from = m.name, label = g.label, seconds = Config.InviteSeconds })
    return { ok = true }
end
RegisterNetEvent('bnd_group:server:inviteAnswer', function(id, yes)
    local src = source
    local inv = Invites[tonumber(id) or 0]
    if not inv or inv.target ~= src then return end
    Invites[id] = nil
    local g = G[inv.key]
    local T = QBCore.Functions.GetPlayer(src)
    if not g or not T or now() > inv.untilT then return end
    if not yes then
        TriggerClientEvent('QBCore:Notify', inv.from, ('%s 님이 제안을 거절했어요.'):format(charName(T)), 'error')
        return
    end
    syncMembers(g)
    local taken = g.type == 'business' and bizOf(T) or (g.type ~= 'business' and gangOf(T))
    if memberCount(g) >= Config.MaxMembers or taken then return TriggerClientEvent('QBCore:Notify', src, '들어갈 수 없어요. (정원 또는 이미 소속)', 'error') end
    if conflictOf(T, g.type) then return TriggerClientEvent('QBCore:Notify', src, conflictText(g.type), 'error', 8000) end
    local r = lowestRank(g)
    if g.type == 'business' then T.Functions.SetMetaData('business', g.key:sub(5)) badgeRefresh(T.PlayerData.source) else T.Functions.SetGang(g.key, gradeForRank(g, r.id)) end
    g.members[T.PlayerData.citizenid] = { rank = r.id, name = charName(T), joined = now() }
    addLog(g, ('%s 님이 %s 님을 고용했어요. (%s)'):format(inv.fromName, charName(T), r.name))
    TriggerClientEvent('QBCore:Notify', src, g.type == 'business' and ('%s에 입사했어요! 휴대폰의 사업체 앱을 열어 보세요.'):format(g.label) or ('%s에 들어왔어요! 휴대폰의 갱단 앱을 열어 보세요.'):format(g.label), 'success', 7000)
    pushMembers(g, 'members', {})
end)

H['member.rank'] = function(src, P, g, m, d)
    if not permsOf(g, m).rank then return fail('직급 변경 권한이 없어요.') end
    local t = g.members[tostring(d.cid or '')]
    local r = rankById(g, tostring(d.rank or ''))
    if not t or not r then return fail('잘못된 요청이에요.') end
    if r.boss then return fail('두목 · 사장 계급은 넘길 수 없어요.') end
    local cur = rankById(g, t.rank)
    if cur and cur.boss then return fail('두목 · 사장의 계급은 바꿀 수 없어요.') end
    if tostring(d.cid) == P.PlayerData.citizenid and not permsOf(g, m).boss then return fail('내 계급은 직접 바꿀 수 없어요.') end
    t.rank = r.id
    if g.type ~= 'business' then setGang(d.cid, g.key, gradeForRank(g, r.id)) else local o = onlineByCid()[d.cid] if o then badgeRefresh(o.src) end end
    addLog(g, ('%s 님이 %s 님의 계급을 %s(으)로 바꿨어요.'):format(m.name, t.name, r.name))
    return { ok = true }
end
H['member.fire'] = function(src, P, g, m, d)
    if not permsOf(g, m).fire then return fail('해고 권한이 없어요.') end
    local cid = tostring(d.cid or '')
    local t = g.members[cid]
    if not t then return fail('구성원이 아니에요.') end
    local r = rankById(g, t.rank)
    if r and r.boss then return fail('두목 · 사장은 내보낼 수 없어요.') end
    if cid == P.PlayerData.citizenid then return fail('나 자신은 해고할 수 없어요. "그룹 나가기"를 쓰세요.') end
    g.members[cid] = nil
    Duty[cid] = nil
    setMembership(g, cid, nil)
    addLog(g, ('%s 님이 %s 님을 내보냈어요.'):format(m.name, t.name))
    local o = onlineByCid()[cid]
    if o then TriggerClientEvent('QBCore:Notify', o.src, ('%s에서 내보내졌어요.'):format(g.label), 'error', 7000) end
    return { ok = true }
end
H.leave = function(src, P, g, m)
    local r = rankById(g, m.rank)
    if r and r.boss then return fail('두목 · 사장은 그룹을 나갈 수 없어요.') end
    local cid = P.PlayerData.citizenid
    g.members[cid] = nil
    Duty[cid] = nil
    if g.type == 'business' then P.Functions.SetMetaData('business', nil) badgeRefresh(src) else P.Functions.SetGang('none', 0) end
    addLog(g, ('%s 님이 그룹을 나갔어요.'):format(m.name))
    return { ok = true }
end

-- 사업체 폐업 (사장만): 구성원 모두 빠지고 사업장이 다시 매물로 나와요
local function dissolveBusiness(g, why)
    for cid in pairs(g.members) do
        Duty[cid] = nil
        setBiz(cid, nil)
        local o = onlineByCid()[cid]
        if o then TriggerClientEvent('QBCore:Notify', o.src, ('%s 이(가) 폐업했어요.%s'):format(g.label, why and (' (' .. why .. ')') or ''), 'error', 8000) end
    end
    local id = g.key:sub(5)
    G[g.key] = nil
    save()
    TriggerEvent('bnd_group:server:businessClosed', id)
end
H.dissolve = function(src, P, g, m, d)
    if g.type ~= 'business' then return fail('사업체만 폐업할 수 있어요.') end
    if not permsOf(g, m).boss then return fail('사장만 폐업할 수 있어요.') end
    if (g.balance or 0) > 0 then
        P.Functions.AddMoney('bank', g.balance, 'bnd-group-dissolve')
        TriggerClientEvent('QBCore:Notify', src, ('공용 계좌에 남은 %s원을 내 계좌로 옮겼어요.'):format(g.balance), 'primary', 8000)
    end
    dissolveBusiness(g, nil)
    return { ok = true, closed = true }
end

-- 관리자: 계급 · 권한 · 이모지 · 기록
H['ranks.save'] = function(src, P, g, m, d)
    if not permsOf(g, m).admin then return fail('관리자 권한이 없어요.') end
    if type(d.ranks) ~= 'table' or #d.ranks < 2 then return fail('계급은 2개 이상이어야 해요.') end
    if #d.ranks > Config.MaxRanks then return fail(('계급은 최대 %d개예요.'):format(Config.MaxRanks)) end
    local newRanks, ids, bossSeen = {}, {}, false
    for i, r in ipairs(d.ranks) do
        local name = clean(r.name, 16)
        if #name < 1 then return fail('계급 이름을 적어 주세요.') end
        local old = r.id and rankById(g, tostring(r.id))
        local id = old and old.id or ('r' .. nextId(g))
        local boss = old and old.boss or false
        if boss then bossSeen = true end
        local perms = {}
        if not boss and type(r.perms) == 'table' then for k in pairs(Config.PermLabels) do if r.perms[k] == true then perms[k] = true end end end
        newRanks[i] = { id = id, name = name, boss = boss, perms = perms }
        ids[id] = true
    end
    if not bossSeen then return fail('두목 · 사장 계급은 지울 수 없어요.') end
    if not newRanks[1].boss then return fail('두목 · 사장 계급은 맨 위에 있어야 해요.') end
    g.ranks = newRanks
    for cid, mm in pairs(g.members) do
        if not ids[mm.rank] then mm.rank = lowestRank(g).id end
        if g.type ~= 'business' then setGang(cid, g.key, gradeForRank(g, mm.rank)) end
    end
    addLog(g, ('%s 님이 계급표를 바꿨어요. (%d개)'):format(m.name, #newRanks))
    if GetResourceState('bnd_identity') == 'started' then TriggerEvent('bnd_id:server:refreshBadges') end -- 이름표 계급 이름도 바로 바꿔요
    return { ok = true }
end
H.emoji = function(src, P, g, m, d)
    if not permsOf(g, m).admin then return fail('관리자 권한이 없어요.') end
    local e = tostring(d.emoji or ''):gsub('[%w%s%p]', '')
    if #e > 16 then return fail('이모지는 하나만 넣어 주세요.') end
    g.emoji = e
    addLog(g, ('%s 님이 이름표 이모지를 %s(으)로 바꿨어요.'):format(m.name, e ~= '' and e or '없음'))
    -- 이름표 다시 보내기 (bnd_identity)
    if GetResourceState('bnd_identity') == 'started' then TriggerEvent('bnd_id:server:refreshBadges') end
    return { ok = true }
end
H.log = function(src, P, g, m)
    if not permsOf(g, m).admin then return fail('관리자 권한이 없어요.') end
    local out = {}
    for i = #g.log, 1, -1 do out[#out + 1] = g.log[i] end
    return { ok = true, list = out }
end

-- 요리 메뉴 탭 (식당 사업체만, bnd_cook 연동)
H['cook.menu'] = function(src, P, g, m)
    if not cookIsRestaurant(g) then return fail('식당 사업체가 아니에요.') end
    local info = exports.bnd_cook:CookMenu(cookBid(g))
    if not info then return fail('가게 정보를 불러오지 못했어요.') end
    info.ok = true
    info.canManage = permsOf(g, m).admin == true
    info.canCollect = permsOf(g, m).account == true
    return info
end
H['cook.set'] = function(src, P, g, m, d)
    if not cookIsRestaurant(g) then return fail('식당 사업체가 아니에요.') end
    if not permsOf(g, m).admin then return fail('메뉴와 가격은 사장이나 관리자 권한 직급만 바꿀 수 있어요.') end
    local res = exports.bnd_cook:CookSetMenu(cookBid(g), tostring(d.item or ''), d.on == true, d.price)
    if not res or not res.ok then return fail(res and res.error or '저장하지 못했어요.') end
    addLog(g, ('%s 님이 메뉴를 바꿨어요. (%s)'):format(m.name, tostring(d.item)))
    return { ok = true }
end
H['cook.collect'] = function(src, P, g, m)
    if not cookIsRestaurant(g) then return fail('식당 사업체가 아니에요.') end
    if not permsOf(g, m).account then return fail('금고는 사장이나 계좌 권한 직급만 받을 수 있어요.') end
    local res = exports.bnd_cook:CookCollect(src, cookBid(g))
    if not res or not res.ok then return fail(res and res.error or '받지 못했어요.') end
    return { ok = true, amount = res.amount }
end

-- 폐차 수리 탭 (튜닝샵, 직원 누구나)
for name, fn in pairs({ info = 'Info', start = 'Start', quit = 'Quit' }) do
    H['salvage.' .. name] = function(src, P, g, m)
        if not salvageShop(g) then return fail('튜닝샵 사업체가 아니에요.') end
        local res = exports.bnd_salvage[fn](nil, src)
        if not res or not res.ok then return fail(res and res.error or '처리하지 못했어요.') end
        return res
    end
end

-- 배달 관리 탭 (식당 사업체, 직원 누구나)
local function delivRes(res, fallback)
    if not res or not res.ok then return fail(res and res.error or fallback) end
    return res
end
H['deliv.orders'] = function(src, P, g, m)
    if not cookIsRestaurant(g) then return fail('식당 사업체가 아니에요.') end
    return delivRes(exports.bnd_cook:DeliveryOrders(cookBid(g)), '주문을 불러오지 못했어요.')
end
H['deliv.accept'] = function(src, P, g, m, d)
    if not cookIsRestaurant(g) then return fail('식당 사업체가 아니에요.') end
    local res = delivRes(exports.bnd_cook:DeliveryAccept(cookBid(g), tonumber(d.id)), '수락하지 못했어요.')
    if res.ok then addLog(g, ('%s 님이 배달 주문 #%s을 수락했어요.'):format(m.name, tostring(d.id))) end
    return res
end
H['deliv.reject'] = function(src, P, g, m, d)
    if not cookIsRestaurant(g) then return fail('식당 사업체가 아니에요.') end
    local res = delivRes(exports.bnd_cook:DeliveryReject(cookBid(g), tonumber(d.id)), '거절하지 못했어요.')
    if res.ok then addLog(g, ('%s 님이 배달 주문 #%s을 거절했어요.'):format(m.name, tostring(d.id))) end
    return res
end
H['deliv.start'] = function(src, P, g, m, d)
    if not cookIsRestaurant(g) then return fail('식당 사업체가 아니에요.') end
    return delivRes(exports.bnd_cook:DeliveryStart(src, cookBid(g), tonumber(d.id)), '배달을 시작하지 못했어요.')
end

QBCore.Functions.CreateCallback('bnd_group:server:rpc', function(src, cb, name, data)
    local P = QBCore.Functions.GetPlayer(src)
    local fn = type(name) == 'string' and H[name]
    if not P or not fn then return cb(fail('잘못된 요청이에요.')) end
    data = type(data) == 'table' and data or {}
    local kind = data._kind == 'business' and 'business' or 'gang'
    local g, m = groupOf(P, kind)
    if not g then return cb(fail(kind == 'business' and '다니는 사업체가 없어요.' or '소속된 갱단이 없어요.')) end
    local ok, res = pcall(fn, src, P, g, m, data)
    if not ok then
        print(('^1[bnd_group] %s 오류: %s^7'):format(name, tostring(res)))
        return cb(fail('오류가 났어요. 잠시 후 다시 해 주세요.'))
    end
    cb(res)
end)

--------------------------------------------------------------------------------
-- 번 돈의 일부를 공용 계좌로 (QBCore 돈 이벤트)
--------------------------------------------------------------------------------
local function isEarning(reason)
    reason = tostring(reason or '')
    for _, w in ipairs(Config.SkipWords) do if reason:find(w, 1, true) then return false end end
    for _, p in ipairs(Config.EarnReasons) do if reason:sub(1, #p) == p then return true end end
    return false
end
local function isLegal(reason)
    reason = tostring(reason or '')
    for _, p in ipairs(Config.BusinessEarnReasons or {}) do if reason:sub(1, #p) == p then return true end end
    return false
end
AddEventHandler('QBCore:Server:OnMoneyChange', function(src, mtype, amount, action, reason)
    if Config.Account == false then return end   -- 공용 계좌 꺼짐: 번 돈은 전부 본인 것
    if action ~= 'add' or not isEarning(reason) then return end
    if mtype ~= 'cash' and mtype ~= 'bank' then return end
    local P = QBCore.Functions.GetPlayer(src)
    -- 합법적인 벌이는 사업체로 (다니면) · 나머지는 갱단으로
    local g
    if isLegal(reason) and bizOf(P) then g = G[bizKey(bizOf(P))] end
    if not g then local key = gangOf(P) g = key and G[key] end
    if not g or (g.rate or 0) <= 0 then return end
    local cut = math.floor((tonumber(amount) or 0) * g.rate / 100)
    if cut <= 0 then return end
    if not P.Functions.RemoveMoney(mtype, cut, 'bnd-group-share') then return end
    g.balance = (g.balance or 0) + cut
    ledger(g, 'auto', cut, charName(P), ('수익 %d%% 자동 입금'):format(g.rate))
    TriggerClientEvent('QBCore:Notify', src, ('번 돈의 %d%% (%s원)가 %s 공용 계좌로 들어갔어요.'):format(g.rate, cut, g.label), 'primary', 4000)
end)

--------------------------------------------------------------------------------
-- 다른 모드에서 쓰는 것
--------------------------------------------------------------------------------
exports('EmojiOf', function(key) local g = key and G[key] return g and g.emoji ~= '' and g.emoji or nil end)
-- 이름표용: 갱단 이름 · 내 계급 (bnd_identity)
exports('TagOf', function(src)
    local P = QBCore.Functions.GetPlayer(src)
    local key = gangOf(P)
    if not key then return nil end
    local g, m = groupOf(P)
    if not g then return nil end
    local r = m and rankById(g, m.rank)
    return { label = g.label or gangLabel(key, P), rank = r and r.name or '', emoji = g.emoji ~= '' and g.emoji or nil }
end)
-- 이름표용: 사업체 이름 · 내 직급 (bnd_identity · 시민 색 그대로)
exports('BusinessTag', function(src)
    local P = QBCore.Functions.GetPlayer(src)
    if not bizOf(P) then return nil end
    local g = G[bizKey(bizOf(P))]
    local m = g and g.members[P.PlayerData.citizenid]
    if not g then return nil end
    local r = m and rankById(g, m.rank)
    return { label = g.label, rank = r and r.name or '', emoji = g.emoji ~= '' and g.emoji or nil }
end)
exports('GroupOf', function(src) local P = QBCore.Functions.GetPlayer(src) local key = gangOf(P) return key and G[key] end)
exports('Deposit', function(key, amount, note)
    local g = G[key]
    amount = math.floor(tonumber(amount) or 0)
    if not g or amount <= 0 then return false end
    g.balance = g.balance + amount
    ledger(g, 'in', amount, '시스템', tostring(note or '입금'))
    return true
end)
exports('IsOnDuty', function(cid) return Duty[cid] == true end)

-- 사업체 (bnd_business)
-- 새 사업체: 산 사람이 사장 · 키 'biz:'..id
exports('CreateBusiness', function(src, id, label, partners)
    local P = QBCore.Functions.GetPlayer(src)
    if not P or not id then return false, '잘못된 요청이에요.' end
    if bizOf(P) then return false, '이미 다니는 사업체가 있어요. 먼저 퇴사하세요.' end
    if conflictOf(P, 'business') then return false, conflictText('business') end
    local key = bizKey(id)
    if G[key] then return false, '이미 주인이 있는 사업장이에요.' end
    local ranks = {}
    for i, r in ipairs(Config.DefaultRanks.business) do ranks[i] = { id = r.id, name = r.name, boss = r.boss == true, perms = r.perms or {} } end
    G[key] = { key = key, label = clean(label, 30), type = 'business', emoji = '', rate = Config.DefaultRate, balance = 0,
        ranks = ranks, members = {}, notices = {}, posts = {}, chat = {}, log = {}, ledger = {}, seq = 0, created = now(), bizId = id }
    G[key].members[P.PlayerData.citizenid] = { rank = ranks[1].id, name = charName(P), joined = now() }
    P.Functions.SetMetaData('business', tostring(id))
    badgeRefresh(src)
    addLog(G[key], ('%s 님이 %s 을(를) 열었어요.'):format(charName(P), G[key].label))
    -- 함께 창업한 사람 (가장 낮은 직급 · 사장이 MDT 에서 직급을 바꿔요)
    for _, s in ipairs(partners or {}) do
        local T = QBCore.Functions.GetPlayer(s)
        if T and s ~= src and not bizOf(T) and not conflictOf(T, 'business') then
            G[key].members[T.PlayerData.citizenid] = { rank = lowestRank(G[key]).id, name = charName(T), joined = now() }
            T.Functions.SetMetaData('business', tostring(id))
            badgeRefresh(s)
            addLog(G[key], ('%s 님이 창업 멤버로 들어왔어요.'):format(charName(T)))
            TriggerClientEvent('QBCore:Notify', s, ('%s 창업 멤버가 됐어요! 휴대폰 [사업체] 앱을 열어 보세요.'):format(G[key].label), 'success', 9000)
        end
    end
    save()
    return true
end)
exports('BusinessInfo', function(id) local g = G[bizKey(id)] if not g then return nil end return { label = g.label, count = (function() local n = 0 for _ in pairs(g.members) do n = n + 1 end return n end)(), balance = g.balance } end)
-- 사업체 공용 계좌에 넣기 (식당 금고 등)
exports('AccountEnabled', function() return Config.Account ~= false end)
exports('BusinessDeposit', function(id, amount, by, note)
    if Config.Account == false then return false end
    local g = G[bizKey(id)]
    amount = math.floor(tonumber(amount) or 0)
    if not g or amount <= 0 then return false end
    g.balance = (g.balance or 0) + amount
    ledger(g, 'in', amount, by or '시스템', note or '입금')
    save()
    return true
end)
-- 이 사람이 다니는 사업체에서 이 권한이 있는지 ('boss' · 'admin' · 'account' ...)
exports('BusinessPerm', function(src, perm)
    local P = QBCore.Functions.GetPlayer(src)
    local g, m = P and groupOf(P, 'business')
    if not g then return false end
    return permsOf(g, m)[perm or 'boss'] == true, g.key:sub(5)
end)
-- 갱단 · 사업체 중복 확인 (다른 모드에서): 막혀야 하면 true, 이유
exports('GroupConflict', function(src, kind)
    if conflictOf(QBCore.Functions.GetPlayer(src), kind) then return true, conflictText(kind) end
    return false
end)
exports('BusinessOf', function(src) local P = QBCore.Functions.GetPlayer(src) return bizOf(P) end)
exports('CloseBusiness', function(id, why) local g = G[bizKey(id)] if g then dissolveBusiness(g, why) return true end return false end)

AddEventHandler('playerDropped', function()
    local P = QBCore.Functions.GetPlayer(source)
    if P then Duty[P.PlayerData.citizenid] = nil end
end)
