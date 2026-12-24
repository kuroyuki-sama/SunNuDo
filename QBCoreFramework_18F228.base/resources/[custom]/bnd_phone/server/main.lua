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

local Ready = false
local Calls = {}         -- [통화 번호] = { a = 건 사람 src, b = 받는 사람 src, aNum, bNum, state = 'ringing'|'talking', at }
local InCall = {}        -- [src] = 통화 번호
local NextCall = 1000
local ServiceWait = {}   -- [citizenid..서비스] = 마지막 신고 시각
local Busy = {}          -- [src] = 처리 중인 요청 수 : 한 사람이 요청을 한꺼번에 너무 많이 보내지 못하게

--------------------------------------------------------------------------------
-- 도우미
--------------------------------------------------------------------------------
local function now() return os.time() end

local function trim(s)
    if type(s) ~= 'string' and type(s) ~= 'number' then return '' end
    return (tostring(s):gsub('^%s+', ''):gsub('%s+$', ''))
end

local function ulen(s) return utf8.len(s) or -1 end

-- 글자 수 확인 (빈 글, 깨진 글자, 너무 긴 글은 거절)
local function text(s, max)
    s = trim(s)
    local n = ulen(s)
    if n <= 0 or n > max then return nil end
    return s
end

local function digits(s)
    return (trim(s):gsub('%D', ''))
end

local function fail(msg, code) return { ok = false, error = commas(msg), code = code } end

local function myPhone(P)
    local ci = P and P.PlayerData.charinfo or {}
    return digits(ci.phone or '')
end

local function charName(P)
    local ci = P and P.PlayerData.charinfo or {}
    return (ci.lastname or '') .. (ci.firstname or '')
end

local function onlineByPhone(num)
    if num == '' then return nil end
    for src, P in pairs(QBCore.Functions.GetQBPlayers()) do
        if myPhone(P) == num then return P, src end
    end
end

local function onlineByCid(cid)
    for src, P in pairs(QBCore.Functions.GetQBPlayers()) do
        if P.PlayerData.citizenid == cid then return P, src end
    end
end

-- 전화번호 → citizenid (접속 안 한 사람도 찾음)
local function cidByPhone(num)
    if num == '' then return nil end
    local P = onlineByPhone(num)
    if P then return P.PlayerData.citizenid end
    return MySQL.scalar.await(
        "SELECT citizenid FROM players WHERE JSON_VALID(charinfo) AND JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.phone')) = ? LIMIT 1",
        { num })
end

local function phoneByCid(cid)
    local P = onlineByCid(cid)
    if P then return myPhone(P) end
    local raw = MySQL.scalar.await("SELECT JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.phone')) FROM players WHERE citizenid = ? AND JSON_VALID(charinfo) LIMIT 1", { cid })
    return digits(raw or '')
end

local function push(src, kind, data)
    TriggerClientEvent('bnd_phone:client:push', src, kind, data or {})
end

local function goodUrl(u)
    u = trim(u)
    -- 따옴표 · 띄어쓰기는 주소에서 쓰는 모양(%27 · %22 · %20)으로 바꿔요 (곡 파일 이름에 ' 가 있어도 저장돼요)
    u = u:gsub("'", '%%27'):gsub('"', '%%22'):gsub(' ', '%%20')
    if #u < 10 or #u > 400 then return nil end
    if not u:match('^https://[%w%.%-]+/') then return nil end
    if u:find('[%s<>]') then return nil end
    return u
end

--------------------------------------------------------------------------------
-- 저장 공간 만들기
--------------------------------------------------------------------------------
local TABLES = {
    [[CREATE TABLE IF NOT EXISTS `bnd_traffic_blacklist` (
        `id` INT NOT NULL AUTO_INCREMENT, `citizenid` VARCHAR(64) NOT NULL, `name` VARCHAR(60) NOT NULL DEFAULT '', `phone` VARCHAR(20) NOT NULL DEFAULT '',
        `reason` VARCHAR(160) NOT NULL DEFAULT '', `by_name` VARCHAR(60) NOT NULL DEFAULT '', `created` INT NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`), UNIQUE KEY `cid` (`citizenid`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_org_msgs` (
        `id` INT NOT NULL AUTO_INCREMENT, `org` VARCHAR(20) NOT NULL DEFAULT '', `name` VARCHAR(60) NOT NULL DEFAULT '', `grade` VARCHAR(40) NOT NULL DEFAULT '',
        `body` VARCHAR(300) NOT NULL DEFAULT '', `created` INT NOT NULL DEFAULT 0, PRIMARY KEY (`id`), KEY `org` (`org`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_traffic_msgs` (
        `id` INT NOT NULL AUTO_INCREMENT, `name` VARCHAR(60) NOT NULL DEFAULT '', `grade` VARCHAR(40) NOT NULL DEFAULT '',
        `body` VARCHAR(300) NOT NULL DEFAULT '', `created` INT NOT NULL DEFAULT 0, PRIMARY KEY (`id`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_police_fines` (
        `id` INT NOT NULL AUTO_INCREMENT, `citizenid` VARCHAR(64) NOT NULL, `name` VARCHAR(60) NOT NULL DEFAULT '',
        `officer_cid` VARCHAR(64) NOT NULL DEFAULT '', `officer` VARCHAR(60) NOT NULL DEFAULT '',
        `amount` INT NOT NULL DEFAULT 0, `reason` VARCHAR(120) NOT NULL DEFAULT '', `created` INT NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`), KEY `cid` (`citizenid`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_phone_contacts` (
        `id` INT NOT NULL AUTO_INCREMENT, `owner` VARCHAR(64) NOT NULL,
        `name` VARCHAR(50) NOT NULL, `number` VARCHAR(20) NOT NULL,
        PRIMARY KEY (`id`), KEY `owner` (`owner`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_phone_messages` (
        `id` INT NOT NULL AUTO_INCREMENT, `sender` VARCHAR(30) NOT NULL, `receiver` VARCHAR(20) NOT NULL,
        `body` VARCHAR(1000) NOT NULL, `is_read` TINYINT NOT NULL DEFAULT 0, `created` INT NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`), KEY `sender` (`sender`), KEY `receiver` (`receiver`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_phone_calls` (
        `id` INT NOT NULL AUTO_INCREMENT, `caller` VARCHAR(20) NOT NULL, `receiver` VARCHAR(20) NOT NULL,
        `status` VARCHAR(16) NOT NULL DEFAULT 'missed', `created` INT NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`), KEY `caller` (`caller`), KEY `receiver` (`receiver`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_phone_groups` (
        `id` INT NOT NULL AUTO_INCREMENT, `name` VARCHAR(40) NOT NULL, `owner` VARCHAR(64) NOT NULL,
        `created` INT NOT NULL DEFAULT 0, PRIMARY KEY (`id`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_phone_group_members` (
        `group_id` INT NOT NULL, `citizenid` VARCHAR(64) NOT NULL, `number` VARCHAR(20) NOT NULL DEFAULT '',
        `last_read` INT NOT NULL DEFAULT 0, PRIMARY KEY (`group_id`, `citizenid`), KEY `cid` (`citizenid`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_phone_group_msgs` (
        `id` INT NOT NULL AUTO_INCREMENT, `group_id` INT NOT NULL, `sender` VARCHAR(20) NOT NULL,
        `body` VARCHAR(1000) NOT NULL, `created` INT NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`), KEY `grp` (`group_id`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_phone_gallery` (
        `id` INT NOT NULL AUTO_INCREMENT, `citizenid` VARCHAR(64) NOT NULL, `url` VARCHAR(400) NOT NULL,
        `created` INT NOT NULL DEFAULT 0, PRIMARY KEY (`id`), KEY `cid` (`citizenid`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_phone_notes` (
        `id` INT NOT NULL AUTO_INCREMENT, `citizenid` VARCHAR(64) NOT NULL, `title` VARCHAR(60) NOT NULL DEFAULT '',
        `body` TEXT NOT NULL, `updated` INT NOT NULL DEFAULT 0, PRIMARY KEY (`id`), KEY `cid` (`citizenid`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_phone_recordings` (
        `id` INT NOT NULL AUTO_INCREMENT, `citizenid` VARCHAR(64) NOT NULL, `title` VARCHAR(60) NOT NULL,
        `seconds` INT NOT NULL DEFAULT 0, `place` VARCHAR(80) NOT NULL DEFAULT '', `memo` VARCHAR(1000) NOT NULL DEFAULT '',
        `created` INT NOT NULL DEFAULT 0, PRIMARY KEY (`id`), KEY `cid` (`citizenid`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_phone_bank_log` (
        `id` INT NOT NULL AUTO_INCREMENT, `citizenid` VARCHAR(64) NOT NULL, `amount` INT NOT NULL,
        `label` VARCHAR(120) NOT NULL DEFAULT '', `created` INT NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`), KEY `cid` (`citizenid`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_phone_music` (
        `id` INT NOT NULL AUTO_INCREMENT, `citizenid` VARCHAR(64) NOT NULL, `title` VARCHAR(60) NOT NULL,
        `url` VARCHAR(400) NOT NULL, `created` INT NOT NULL DEFAULT 0, PRIMARY KEY (`id`), KEY `cid` (`citizenid`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_phone_insta_profiles` (
        `citizenid` VARCHAR(64) NOT NULL, `handle` VARCHAR(20) NOT NULL, `bio` VARCHAR(150) NOT NULL DEFAULT '',
        PRIMARY KEY (`citizenid`), UNIQUE KEY `handle` (`handle`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_phone_insta_posts` (
        `id` INT NOT NULL AUTO_INCREMENT, `citizenid` VARCHAR(64) NOT NULL, `image` VARCHAR(400) NOT NULL,
        `caption` VARCHAR(1000) NOT NULL DEFAULT '', `created` INT NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`), KEY `cid` (`citizenid`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_phone_insta_likes` (
        `post_id` INT NOT NULL, `citizenid` VARCHAR(64) NOT NULL, PRIMARY KEY (`post_id`, `citizenid`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_phone_insta_comments` (
        `id` INT NOT NULL AUTO_INCREMENT, `post_id` INT NOT NULL, `citizenid` VARCHAR(64) NOT NULL,
        `body` VARCHAR(500) NOT NULL, `created` INT NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`), KEY `post` (`post_id`)) DEFAULT CHARSET=utf8mb4]],
    -- 뉴스 앱: 기사 댓글 · 조회수
    [[CREATE TABLE IF NOT EXISTS `bnd_press_comments` (
        `id` INT NOT NULL AUTO_INCREMENT, `article_id` INT NOT NULL, `citizenid` VARCHAR(64) NOT NULL, `name` VARCHAR(60) NOT NULL DEFAULT '',
        `body` VARCHAR(300) NOT NULL, `created` INT NOT NULL DEFAULT 0,
        PRIMARY KEY (`id`), KEY `article` (`article_id`)) DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `bnd_press_views` (
        `article_id` INT NOT NULL, `views` INT NOT NULL DEFAULT 0, PRIMARY KEY (`article_id`)) DEFAULT CHARSET=utf8mb4]],
}

CreateThread(function()
    for _, q in ipairs(TABLES) do MySQL.query.await(q) end
    Ready = true
    print('^2[bnd_phone] 휴대폰 저장 공간 준비 완료^7')
end)

local function pressReady()
    local ok, n = pcall(MySQL.scalar.await, "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE() AND table_name = 'bnd_press_articles'")
    return ok and (tonumber(n) or 0) > 0
end

--------------------------------------------------------------------------------
-- 앱 기능들 (휴대폰 화면 → 서버)
--------------------------------------------------------------------------------
local H = {}
PhoneH = H   -- server/upload.lua 가 음악 올리기 rpc 를 더해요

-- 처음 켤 때
H.init = function(src, P)
    local cid, me = P.PlayerData.citizenid, myPhone(P)
    local unreadSms = MySQL.scalar.await('SELECT COUNT(*) FROM bnd_phone_messages WHERE receiver = ? AND is_read = 0', { me }) or 0
    local unreadTalk = MySQL.scalar.await([[
        SELECT COUNT(*) FROM bnd_phone_group_msgs g JOIN bnd_phone_group_members m ON m.group_id = g.group_id
        WHERE m.citizenid = ? AND g.id > m.last_read AND g.sender <> ?]], { cid, me }) or 0
    local missed = MySQL.scalar.await("SELECT COUNT(*) FROM bnd_phone_calls WHERE receiver = ? AND status = 'missed' AND created > ?", { me, now() - 86400 }) or 0
    local jobName = P.PlayerData.job and P.PlayerData.job.name or ''
    return {
        ok = true, phone = me, citizenid = cid,
        contacts = H['contacts.list'](src, P).list,
        badges = { sms = tonumber(unreadSms) or 0, talk = tonumber(unreadTalk) or 0, phone = tonumber(missed) or 0 },
        job = jobName,
        gang = (P.PlayerData.gang and P.PlayerData.gang.name ~= 'none') and P.PlayerData.gang.name or '',
        business = (P.PlayerData.metadata and P.PlayerData.metadata.business and P.PlayerData.metadata.business ~= '') and tostring(P.PlayerData.metadata.business) or '',
        camera = Config.Camera.Provider ~= '',
    }
end

------------------------------------------------------------------ 연락처
H['contacts.list'] = function(_, P)
    local rows = MySQL.query.await('SELECT id, name, number FROM bnd_phone_contacts WHERE owner = ? ORDER BY name ASC', { P.PlayerData.citizenid }) or {}
    return { ok = true, list = rows }
end

H['contacts.save'] = function(src, P, d)
    local name = text(d.name, 20)
    local num = digits(d.number)
    if not name then return fail('이름은 1~20자로 적어 주세요.') end
    if #num < 3 or #num > 15 then return fail('전화번호를 확인해 주세요.') end
    local cid = P.PlayerData.citizenid
    local id = tonumber(d.id) or 0
    if id > 0 then
        MySQL.update.await('UPDATE bnd_phone_contacts SET name = ?, number = ? WHERE id = ? AND owner = ?', { name, num, id, cid })
    else
        local count = MySQL.scalar.await('SELECT COUNT(*) FROM bnd_phone_contacts WHERE owner = ?', { cid }) or 0
        if count >= 300 then return fail('연락처가 너무 많아요.') end
        MySQL.insert.await('INSERT INTO bnd_phone_contacts (owner, name, number) VALUES (?, ?, ?)', { cid, name, num })
    end
    return H['contacts.list'](src, P)
end

H['contacts.delete'] = function(src, P, d)
    MySQL.update.await('DELETE FROM bnd_phone_contacts WHERE id = ? AND owner = ?', { tonumber(d.id) or 0, P.PlayerData.citizenid })
    return H['contacts.list'](src, P)
end

------------------------------------------------------------------ 문자
H['sms.threads'] = function(_, P)
    local me = myPhone(P)
    local rows = MySQL.query.await([[
        SELECT id, sender, receiver, body, is_read, created FROM bnd_phone_messages
        WHERE sender = ? OR receiver = ? ORDER BY id DESC LIMIT 500]], { me, me }) or {}
    local threads, order = {}, {}
    for _, r in ipairs(rows) do
        local other = (r.sender == me) and r.receiver or r.sender
        local t = threads[other]
        if not t then
            t = { number = other, last = r.body, at = r.created, unread = 0 }
            threads[other] = t
            order[#order + 1] = t
        end
        if r.receiver == me and r.sender ~= me and tonumber(r.is_read) == 0 then t.unread = t.unread + 1 end
    end
    return { ok = true, list = order }
end

H['sms.thread'] = function(_, P, d)
    local me = myPhone(P)
    local other = trim(d.number)
    if other == '' or #other > 30 then return fail('잘못된 번호예요.') end
    local rows = MySQL.query.await([[
        SELECT id, sender, body, created FROM bnd_phone_messages
        WHERE (sender = ? AND receiver = ?) OR (sender = ? AND receiver = ?) ORDER BY id DESC LIMIT 100]],
        { me, other, other, me }) or {}
    MySQL.update.await('UPDATE bnd_phone_messages SET is_read = 1 WHERE sender = ? AND receiver = ? AND is_read = 0', { other, me })
    local list = {}
    for i = #rows, 1, -1 do
        local r = rows[i]
        list[#list + 1] = { id = r.id, mine = (r.sender == me), body = r.body, at = r.created }
    end
    return { ok = true, list = list, canReply = other:match('^%d+$') ~= nil }
end

local function deliverSms(fromLabel, toNum, body)
    MySQL.insert.await('INSERT INTO bnd_phone_messages (sender, receiver, body, created) VALUES (?, ?, ?, ?)', { fromLabel, toNum, body, now() })
    local _, tsrc = onlineByPhone(toNum)
    if tsrc then push(tsrc, 'sms', { from = fromLabel, body = body }) end
end

H['sms.send'] = function(src, P, d)
    local me = myPhone(P)
    local to = digits(d.number)
    local body
    if d.media ~= nil then
        -- 갤러리 사진 · 동영상 보내기
        local url = goodUrl(d.media)
        if not url then return fail('보낼 사진 · 동영상 주소가 올바르지 않아요.') end
        body = '@media ' .. url
    else
        body = text(d.body, Config.MessageMax)
        if not body then return fail(('문자는 1~%d자로 써 주세요.'):format(Config.MessageMax)) end
        if body:sub(1, 7) == '@media ' then body = ' ' .. body end   -- 일반 문자를 사진으로 꾸미지 못하게
    end
    if to == '' or #to > 15 then return fail('받는 번호를 확인해 주세요.') end
    if to == me then return fail('나에게는 보낼 수 없어요.') end
    if not cidByPhone(to) then return fail('없는 번호예요.') end
    deliverSms(me, to, body)
    return { ok = true }
end

------------------------------------------------------------------ 전화
local voiceWarned = false
local function setVoice(src, channel)
    if GetResourceState('pma-voice') ~= 'started' then
        if not voiceWarned then
            voiceWarned = true
            print('^1[bnd_phone] pma-voice 가 꺼져 있어서 전화 목소리가 안 들려요. server.cfg 에 ensure pma-voice 를 넣어 주세요.^7')
        end
        return
    end
    local ok, err = pcall(function() exports['pma-voice']:setPlayerCall(src, channel) end)
    if not ok then print(('^1[bnd_phone] 전화 음성 연결 실패: %s^7'):format(tostring(err))) end
end

CreateThread(function()
    Wait(3000)
    if GetResourceState('pma-voice') ~= 'started' then
        print('^1[bnd_phone] pma-voice 가 켜져 있지 않아요 → 전화 목소리가 안 들려요.^7')
    elseif GetConvarInt('voice_enableCalls', 1) ~= 1 then
        print('^1[bnd_phone] server.cfg 의 voice_enableCalls 가 0 이에요 → setr voice_enableCalls 1 로 바꿔 주세요.^7')
    end
end)

-- 스피커폰: 켜 둔 사람 근처에 있는 사람도 통화를 듣고 말할 수 있어요
local Speaker = {}      -- [통화 번호] = { [src] = true }  스피커를 켠 사람
local Extra = {}        -- [통화 번호] = { [src] = true }  근처라서 같이 듣는 사람
local ExtraOf = {}      -- [src] = 통화 번호

local function dropExtra(src, quiet)
    local id = ExtraOf[src]
    if not id then return end
    ExtraOf[src] = nil
    if Extra[id] then Extra[id][src] = nil end
    if not InCall[src] then setVoice(src, 0) end
    if not quiet then push(src, 'speakerNear', { on = false }) end
end

-- reasonB 가 있으면 받는 사람에게는 그 문구를 보내요 ('' = 부재중 전화로 표시)
local function endCall(id, reason, reasonB)
    local c = Calls[id]
    if not c then return end
    Calls[id] = nil
    for s in pairs(Extra[id] or {}) do dropExtra(s) end
    Extra[id], Speaker[id] = nil, nil
    for _, s in ipairs({ c.a, c.b }) do
        if InCall[s] == id then InCall[s] = nil end
        setVoice(s, 0)
        local r = reason
        if s == c.b and reasonB ~= nil then r = reasonB end
        push(s, 'callEnded', { reason = r or '', id = id })
    end
    if c.state == 'ringing' then
        MySQL.insert('INSERT INTO bnd_phone_calls (caller, receiver, status, created) VALUES (?, ?, ?, ?)', { c.aNum, c.bNum, 'missed', c.at })
    end
end

H['call.start'] = function(src, P, d)
    local me = myPhone(P)
    local to = digits(d.number)
    if to == '' or to == me then return fail('번호를 확인해 주세요.') end
    if InCall[src] then return fail('이미 통화 중이에요. 지금 통화를 끊고 다시 걸어 주세요.') end
    local TP, tsrc = onlineByPhone(to)
    if not TP then
        if cidByPhone(to) then
            MySQL.insert('INSERT INTO bnd_phone_calls (caller, receiver, status, created) VALUES (?, ?, ?, ?)', { me, to, 'missed', now() })
            return fail('전화를 받을 수 없어요. (연결 안 됨)')
        end
        return fail('없는 번호예요.')
    end
    if Config.RequireItem then
        local has = false
        for _, it in pairs(TP.PlayerData.items or {}) do
            if it and it.name == Config.ItemName then has = true break end
        end
        if not has then return fail('상대 휴대폰이 꺼져 있어요.') end
    end
    if tsrc == src then return fail('번호를 확인해 주세요.') end
    if InCall[tsrc] then return fail('상대가 통화 중이에요. 잠시 뒤에 다시 걸어 주세요.', 'busy') end
    dropExtra(src) dropExtra(tsrc)
    NextCall = NextCall + 1
    local id = NextCall
    Calls[id] = { a = src, b = tsrc, aNum = me, bNum = to, state = 'ringing', at = now() }
    InCall[src], InCall[tsrc] = id, id
    push(src, 'outgoing', { id = id, to = to })
    push(tsrc, 'incoming', { id = id, from = me })
    -- 원래 GTA 휴대폰처럼: 일정 시간 안 받으면 끊겨요 (받는 사람에게는 부재중 전화)
    SetTimeout((Config.RingSeconds or 20) * 1000, function()
        if Calls[id] and Calls[id].state == 'ringing' then endCall(id, '상대가 받지 않아요.', '') end
    end)
    return { ok = true, id = id }
end

H['call.accept'] = function(src, _, d)
    local id = tonumber(d.id) or 0
    local c = Calls[id]
    if not c or c.b ~= src or c.state ~= 'ringing' then return fail('끊어진 전화예요.') end
    c.state = 'talking'
    c.started = now()
    MySQL.insert('INSERT INTO bnd_phone_calls (caller, receiver, status, created) VALUES (?, ?, ?, ?)', { c.aNum, c.bNum, 'answered', c.at })
    setVoice(c.a, id)
    setVoice(c.b, id)
    push(c.a, 'callStarted', { id = id })
    push(c.b, 'callStarted', { id = id })
    return { ok = true }
end

H['call.end'] = function(src, _, d)
    local id = tonumber(d.id) or InCall[src] or 0
    local c = Calls[id]
    if not c or (c.a ~= src and c.b ~= src) then return { ok = true } end
    local reason = ''
    if c.state == 'ringing' and c.b == src then reason = '상대가 전화를 거절했어요.' end
    if c.state == 'ringing' and c.a == src then
        -- 건 사람이 먼저 끊으면 부재중
    end
    endCall(id, reason)
    return { ok = true }
end

-- 스피커폰 켜기 · 끄기
H['call.speaker'] = function(src, _, d)
    local id = InCall[src]
    local c = id and Calls[id]
    if not c or c.state ~= 'talking' then return fail('통화 중일 때만 쓸 수 있어요.') end
    Speaker[id] = Speaker[id] or {}
    local on = d.on == true
    Speaker[id][src] = on or nil
    if not next(Speaker[id]) then
        for s in pairs(Extra[id] or {}) do dropExtra(s) end
    end
    local other = c.a == src and c.b or c.a
    push(other, 'speakerOther', { on = on })
    return { ok = true, on = on }
end

-- 스피커 근처 사람 정하기 (1초마다)
CreateThread(function()
    while true do
        Wait(1000)
        for id, owners in pairs(Speaker) do
            local c = Calls[id]
            if not c or c.state ~= 'talking' or not next(owners) then goto nextCall end
            local spots = {}
            for o in pairs(owners) do
                local ped = GetPlayerPed(o)
                if ped ~= 0 then spots[#spots + 1] = GetEntityCoords(ped) end
            end
            Extra[id] = Extra[id] or {}
            for _, pid in ipairs(GetPlayers()) do
                local s = tonumber(pid)
                if s and not InCall[s] then
                    local ped = GetPlayerPed(s)
                    local best = 9999.0
                    if ped ~= 0 then
                        local p = GetEntityCoords(ped)
                        for _, q in ipairs(spots) do best = math.min(best, #(p - q)) end
                    end
                    local range = Config.SpeakerRange or 3.0
                    if Extra[id][s] then
                        if best > range * 1.6 then dropExtra(s) end
                    elseif best <= range and not ExtraOf[s] then
                        Extra[id][s], ExtraOf[s] = true, id
                        setVoice(s, id)
                        push(s, 'speakerNear', { on = true })
                    end
                end
            end
            ::nextCall::
        end
    end
end)

H['call.history'] = function(_, P)
    local me = myPhone(P)
    local rows = MySQL.query.await([[
        SELECT id, caller, receiver, status, created FROM bnd_phone_calls
        WHERE caller = ? OR receiver = ? ORDER BY id DESC LIMIT 50]], { me, me }) or {}
    local list = {}
    for _, r in ipairs(rows) do
        local out = r.caller == me
        list[#list + 1] = { number = out and r.receiver or r.caller, out = out, status = r.status, at = r.created }
    end
    return { ok = true, list = list }
end

------------------------------------------------------------------ 톡톡 (그룹 채팅)
local function isMember(gid, cid)
    return (MySQL.scalar.await('SELECT COUNT(*) FROM bnd_phone_group_members WHERE group_id = ? AND citizenid = ?', { gid, cid }) or 0) > 0
end

local function groupMembers(gid)
    return MySQL.query.await('SELECT citizenid, number FROM bnd_phone_group_members WHERE group_id = ?', { gid }) or {}
end

-- 번호 목록 → 실제 사람 목록 (중복 · 없는 번호 빼기)
local function resolveNumbers(numbers, skipCid)
    local out, seen, bad = {}, {}, {}
    if type(numbers) ~= 'table' then return out, bad end
    for i, n in ipairs(numbers) do
        if i > 50 then break end
        local num = digits(n)
        if num ~= '' and not seen[num] then
            seen[num] = true
            local cid = cidByPhone(num)
            if cid and cid ~= skipCid then out[#out + 1] = { cid = cid, number = num }
            elseif not cid then bad[#bad + 1] = num end
        end
    end
    return out, bad
end

H['talk.groups'] = function(_, P)
    local cid = P.PlayerData.citizenid
    local rows = MySQL.query.await([[
        SELECT g.id, g.name, g.owner, m.last_read,
            (SELECT COUNT(*) FROM bnd_phone_group_members x WHERE x.group_id = g.id) AS members,
            (SELECT body FROM bnd_phone_group_msgs y WHERE y.group_id = g.id ORDER BY y.id DESC LIMIT 1) AS last,
            (SELECT MAX(id) FROM bnd_phone_group_msgs z WHERE z.group_id = g.id) AS last_id,
            (SELECT created FROM bnd_phone_group_msgs w WHERE w.group_id = g.id ORDER BY w.id DESC LIMIT 1) AS last_at,
            (SELECT COUNT(*) FROM bnd_phone_group_msgs u WHERE u.group_id = g.id AND u.id > m.last_read) AS unread
        FROM bnd_phone_groups g JOIN bnd_phone_group_members m ON m.group_id = g.id
        WHERE m.citizenid = ? ORDER BY last_id DESC, g.id DESC]], { cid }) or {}
    local list = {}
    for _, r in ipairs(rows) do
        list[#list + 1] = { id = r.id, name = r.name, members = tonumber(r.members) or 0, last = r.last or '',
            at = tonumber(r.last_at) or 0, unread = tonumber(r.unread) or 0, mine = r.owner == cid }
    end
    return { ok = true, list = list }
end

H['talk.create'] = function(src, P, d)
    local cid, me = P.PlayerData.citizenid, myPhone(P)
    local name = text(d.name, 20)
    if not name then return fail('방 이름은 1~20자로 적어 주세요.') end
    local people, bad = resolveNumbers(d.numbers, cid)
    if #people == 0 then return fail('초대할 사람을 한 명 이상 골라 주세요.') end
    if #people + 1 > Config.Talk.MaxMembers then return fail(('한 방에는 %d명까지 들어갈 수 있어요.'):format(Config.Talk.MaxMembers)) end
    local mine = MySQL.scalar.await('SELECT COUNT(*) FROM bnd_phone_group_members WHERE citizenid = ?', { cid }) or 0
    if mine >= Config.Talk.MaxGroups then return fail('들어가 있는 방이 너무 많아요.') end
    local gid = MySQL.insert.await('INSERT INTO bnd_phone_groups (name, owner, created) VALUES (?, ?, ?)', { name, cid, now() })
    if not gid then return fail('방을 만들지 못했어요.') end
    MySQL.insert.await('INSERT INTO bnd_phone_group_members (group_id, citizenid, number) VALUES (?, ?, ?)', { gid, cid, me })
    for _, p in ipairs(people) do
        MySQL.insert.await('INSERT IGNORE INTO bnd_phone_group_members (group_id, citizenid, number) VALUES (?, ?, ?)', { gid, p.cid, p.number })
        local _, s = onlineByCid(p.cid)
        if s then push(s, 'talkInvite', { id = gid, name = name, from = me }) end
    end
    return { ok = true, id = gid, skipped = bad }
end

H['talk.messages'] = function(_, P, d)
    local cid = P.PlayerData.citizenid
    local gid = tonumber(d.id) or 0
    if not isMember(gid, cid) then return fail('들어가 있지 않은 방이에요.') end
    local rows = MySQL.query.await('SELECT id, sender, body, created FROM bnd_phone_group_msgs WHERE group_id = ? ORDER BY id DESC LIMIT 100', { gid }) or {}
    local list, top = {}, 0
    local me = myPhone(P)
    for i = #rows, 1, -1 do
        local r = rows[i]
        if r.id > top then top = r.id end
        list[#list + 1] = { id = r.id, sender = r.sender, mine = r.sender == me, body = r.body, at = r.created }
    end
    if top > 0 then MySQL.update.await('UPDATE bnd_phone_group_members SET last_read = ? WHERE group_id = ? AND citizenid = ?', { top, gid, cid }) end
    local g = MySQL.single.await('SELECT name, owner FROM bnd_phone_groups WHERE id = ?', { gid }) or {}
    local members = {}
    for _, m in ipairs(groupMembers(gid)) do members[#members + 1] = m.number end
    return { ok = true, list = list, name = g.name or '', members = members, owner = g.owner == cid }
end

H['talk.send'] = function(src, P, d)
    local cid, me = P.PlayerData.citizenid, myPhone(P)
    local gid = tonumber(d.id) or 0
    local body = text(d.body, Config.MessageMax)
    if not body then return fail(('메시지는 1~%d자로 써 주세요.'):format(Config.MessageMax)) end
    if not isMember(gid, cid) then return fail('들어가 있지 않은 방이에요.') end
    local mid = MySQL.insert.await('INSERT INTO bnd_phone_group_msgs (group_id, sender, body, created) VALUES (?, ?, ?, ?)', { gid, me, body, now() })
    MySQL.update.await('UPDATE bnd_phone_group_members SET last_read = ? WHERE group_id = ? AND citizenid = ?', { mid or 0, gid, cid })
    local g = MySQL.single.await('SELECT name FROM bnd_phone_groups WHERE id = ?', { gid }) or {}
    for _, m in ipairs(groupMembers(gid)) do
        if m.citizenid ~= cid then
            local _, s = onlineByCid(m.citizenid)
            if s then push(s, 'talk', { id = gid, name = g.name or '', from = me, body = body }) end
        end
    end
    return { ok = true }
end

H['talk.invite'] = function(src, P, d)
    local cid = P.PlayerData.citizenid
    local gid = tonumber(d.id) or 0
    if not isMember(gid, cid) then return fail('들어가 있지 않은 방이에요.') end
    local people, bad = resolveNumbers(d.numbers, cid)
    if #people == 0 then return fail('초대할 사람을 골라 주세요.') end
    local count = MySQL.scalar.await('SELECT COUNT(*) FROM bnd_phone_group_members WHERE group_id = ?', { gid }) or 0
    local g = MySQL.single.await('SELECT name FROM bnd_phone_groups WHERE id = ?', { gid }) or {}
    local added = 0
    for _, p in ipairs(people) do
        if count + added >= Config.Talk.MaxMembers then break end
        if not isMember(gid, p.cid) then
            MySQL.insert.await('INSERT IGNORE INTO bnd_phone_group_members (group_id, citizenid, number) VALUES (?, ?, ?)', { gid, p.cid, p.number })
            added = added + 1
            local _, s = onlineByCid(p.cid)
            if s then push(s, 'talkInvite', { id = gid, name = g.name or '', from = myPhone(P) }) end
        end
    end
    if added == 0 then return fail('새로 초대된 사람이 없어요. (이미 있거나 방이 꽉 찼어요)') end
    MySQL.insert.await('INSERT INTO bnd_phone_group_msgs (group_id, sender, body, created) VALUES (?, ?, ?, ?)',
        { gid, 'system', ('%s님이 %d명을 초대했어요.'):format(myPhone(P), added), now() })
    return { ok = true, added = added, skipped = bad }
end

H['talk.leave'] = function(src, P, d)
    local cid = P.PlayerData.citizenid
    local gid = tonumber(d.id) or 0
    if not isMember(gid, cid) then return { ok = true } end
    MySQL.update.await('DELETE FROM bnd_phone_group_members WHERE group_id = ? AND citizenid = ?', { gid, cid })
    local left = MySQL.scalar.await('SELECT COUNT(*) FROM bnd_phone_group_members WHERE group_id = ?', { gid }) or 0
    if left == 0 then
        MySQL.update.await('DELETE FROM bnd_phone_group_msgs WHERE group_id = ?', { gid })
        MySQL.update.await('DELETE FROM bnd_phone_groups WHERE id = ?', { gid })
    else
        MySQL.insert.await('INSERT INTO bnd_phone_group_msgs (group_id, sender, body, created) VALUES (?, ?, ?, ?)',
            { gid, 'system', ('%s님이 나갔어요.'):format(myPhone(P)), now() })
        -- 방장이 나가면 남은 사람에게 넘기기
        local owner = MySQL.scalar.await('SELECT owner FROM bnd_phone_groups WHERE id = ?', { gid })
        if owner == cid then
            local nextCid = MySQL.scalar.await('SELECT citizenid FROM bnd_phone_group_members WHERE group_id = ? LIMIT 1', { gid })
            if nextCid then MySQL.update.await('UPDATE bnd_phone_groups SET owner = ? WHERE id = ?', { nextCid, gid }) end
        end
    end
    return { ok = true }
end

H['talk.rename'] = function(_, P, d)
    local gid = tonumber(d.id) or 0
    local name = text(d.name, 20)
    if not name then return fail('방 이름은 1~20자로 적어 주세요.') end
    if not isMember(gid, P.PlayerData.citizenid) then return fail('들어가 있지 않은 방이에요.') end
    MySQL.update.await('UPDATE bnd_phone_groups SET name = ? WHERE id = ?', { name, gid })
    return { ok = true }
end

------------------------------------------------------------------ 갤러리
H['gallery.list'] = function(_, P)
    local rows = MySQL.query.await('SELECT id, url, created FROM bnd_phone_gallery WHERE citizenid = ? ORDER BY id DESC LIMIT 200', { P.PlayerData.citizenid }) or {}
    return { ok = true, list = rows }
end

H['gallery.add'] = function(src, P, d)
    local url = goodUrl(d.url)
    if not url then return fail('사진 주소가 올바르지 않아요. (https:// 로 시작해야 해요)') end
    local count = MySQL.scalar.await('SELECT COUNT(*) FROM bnd_phone_gallery WHERE citizenid = ?', { P.PlayerData.citizenid }) or 0
    if count >= 200 then return fail('갤러리가 꽉 찼어요. 사진을 지워 주세요.') end
    MySQL.insert.await('INSERT INTO bnd_phone_gallery (citizenid, url, created) VALUES (?, ?, ?)', { P.PlayerData.citizenid, url, now() })
    return H['gallery.list'](src, P)
end

H['gallery.delete'] = function(src, P, d)
    MySQL.update.await('DELETE FROM bnd_phone_gallery WHERE id = ? AND citizenid = ?', { tonumber(d.id) or 0, P.PlayerData.citizenid })
    return H['gallery.list'](src, P)
end

------------------------------------------------------------------ 선스타그램
local function instaHandle(cid)
    return MySQL.scalar.await('SELECT handle FROM bnd_phone_insta_profiles WHERE citizenid = ?', { cid })
end

H['insta.me'] = function(_, P)
    local row = MySQL.single.await('SELECT handle, bio FROM bnd_phone_insta_profiles WHERE citizenid = ?', { P.PlayerData.citizenid })
    return { ok = true, profile = row }
end

H['insta.setProfile'] = function(src, P, d)
    local handle = trim(d.handle):lower()
    if not handle:match('^[a-z0-9_%.]+$') or #handle < 3 or #handle > 20 then
        return fail('아이디는 영어 소문자, 숫자, _ . 로 3~20자예요.')
    end
    local bio = trim(d.bio)
    if ulen(bio) < 0 or ulen(bio) > 100 then return fail('소개는 100자까지 쓸 수 있어요.') end
    local cid = P.PlayerData.citizenid
    local owner = MySQL.scalar.await('SELECT citizenid FROM bnd_phone_insta_profiles WHERE handle = ?', { handle })
    if owner and owner ~= cid then return fail('이미 누가 쓰고 있는 아이디예요.') end
    MySQL.query.await([[INSERT INTO bnd_phone_insta_profiles (citizenid, handle, bio) VALUES (?, ?, ?)
        ON DUPLICATE KEY UPDATE handle = VALUES(handle), bio = VALUES(bio)]], { cid, handle, bio })
    return H['insta.me'](src, P)
end

local function postRows(where, params, cid)
    local q = [[
        SELECT p.id, p.citizenid, p.image, p.caption, p.created, pr.handle,
            (SELECT COUNT(*) FROM bnd_phone_insta_likes l WHERE l.post_id = p.id) AS likes,
            (SELECT COUNT(*) FROM bnd_phone_insta_likes l2 WHERE l2.post_id = p.id AND l2.citizenid = ?) AS liked,
            (SELECT COUNT(*) FROM bnd_phone_insta_comments c WHERE c.post_id = p.id) AS comments
        FROM bnd_phone_insta_posts p JOIN bnd_phone_insta_profiles pr ON pr.citizenid = p.citizenid
        ]] .. where .. ' ORDER BY p.id DESC LIMIT ' .. math.floor(Config.Insta.FeedSize)
    local args = { cid }
    for _, v in ipairs(params) do args[#args + 1] = v end
    local rows = MySQL.query.await(q, args) or {}
    local list = {}
    for _, r in ipairs(rows) do
        list[#list + 1] = { id = r.id, handle = r.handle, image = r.image, caption = r.caption, at = r.created,
            likes = tonumber(r.likes) or 0, liked = (tonumber(r.liked) or 0) > 0, comments = tonumber(r.comments) or 0,
            mine = r.citizenid == cid }
    end
    return list
end

H['insta.feed'] = function(_, P)
    return { ok = true, list = postRows('', {}, P.PlayerData.citizenid) }
end

H['insta.user'] = function(_, P, d)
    local handle = trim(d.handle):lower()
    local row = MySQL.single.await('SELECT citizenid, handle, bio FROM bnd_phone_insta_profiles WHERE handle = ?', { handle })
    if not row then return fail('없는 계정이에요.') end
    local count = MySQL.scalar.await('SELECT COUNT(*) FROM bnd_phone_insta_posts WHERE citizenid = ?', { row.citizenid }) or 0
    return { ok = true, profile = { handle = row.handle, bio = row.bio, posts = tonumber(count) or 0, mine = row.citizenid == P.PlayerData.citizenid },
        list = postRows('WHERE p.citizenid = ?', { row.citizenid }, P.PlayerData.citizenid) }
end

H['insta.post'] = function(_, P, d)
    local cid = P.PlayerData.citizenid
    if not instaHandle(cid) then return fail('먼저 프로필(아이디)을 만들어 주세요.') end
    local url = goodUrl(d.image)
    if not url then return fail('올릴 사진을 골라 주세요.') end
    local caption = trim(d.caption)
    if ulen(caption) < 0 or ulen(caption) > Config.Insta.CaptionMax then return fail(('글은 %d자까지 쓸 수 있어요.'):format(Config.Insta.CaptionMax)) end
    MySQL.insert.await('INSERT INTO bnd_phone_insta_posts (citizenid, image, caption, created) VALUES (?, ?, ?, ?)', { cid, url, caption, now() })
    -- 다른 사람들에게 새 게시물 알림
    local me = instaHandle(cid)
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if OP.PlayerData.citizenid ~= cid then push(osrc, 'insta', { text = ('@%s 님이 새 게시물을 올렸어요.'):format(me) }) end
    end
    return { ok = true }
end

H['insta.like'] = function(_, P, d)
    local cid, pid = P.PlayerData.citizenid, tonumber(d.id) or 0
    local owner = MySQL.scalar.await('SELECT citizenid FROM bnd_phone_insta_posts WHERE id = ?', { pid })
    if not owner then return fail('지워진 게시물이에요.') end
    local n = MySQL.update.await('DELETE FROM bnd_phone_insta_likes WHERE post_id = ? AND citizenid = ?', { pid, cid })
    local liked = false
    if (tonumber(n) or 0) == 0 then
        MySQL.insert.await('INSERT IGNORE INTO bnd_phone_insta_likes (post_id, citizenid) VALUES (?, ?)', { pid, cid })
        liked = true
        if owner ~= cid then
            local _, s = onlineByCid(owner)
            if s then push(s, 'insta', { text = ('@%s 님이 내 게시물을 좋아해요.'):format(instaHandle(cid) or '누군가') }) end
        end
    end
    local likes = MySQL.scalar.await('SELECT COUNT(*) FROM bnd_phone_insta_likes WHERE post_id = ?', { pid }) or 0
    return { ok = true, liked = liked, likes = tonumber(likes) or 0 }
end

H['insta.comments'] = function(_, P, d)
    local pid = tonumber(d.id) or 0
    local rows = MySQL.query.await([[
        SELECT c.id, c.body, c.created, c.citizenid, pr.handle FROM bnd_phone_insta_comments c
        LEFT JOIN bnd_phone_insta_profiles pr ON pr.citizenid = c.citizenid
        WHERE c.post_id = ? ORDER BY c.id ASC LIMIT 100]], { pid }) or {}
    local list = {}
    for _, r in ipairs(rows) do
        list[#list + 1] = { id = r.id, handle = r.handle or '?', body = r.body, at = r.created, mine = r.citizenid == P.PlayerData.citizenid }
    end
    return { ok = true, list = list }
end

H['insta.comment'] = function(src, P, d)
    local cid, pid = P.PlayerData.citizenid, tonumber(d.id) or 0
    local me = instaHandle(cid)
    if not me then return fail('먼저 프로필(아이디)을 만들어 주세요.') end
    local body = text(d.body, Config.Insta.CommentMax)
    if not body then return fail(('댓글은 1~%d자로 써 주세요.'):format(Config.Insta.CommentMax)) end
    local owner = MySQL.scalar.await('SELECT citizenid FROM bnd_phone_insta_posts WHERE id = ?', { pid })
    if not owner then return fail('지워진 게시물이에요.') end
    MySQL.insert.await('INSERT INTO bnd_phone_insta_comments (post_id, citizenid, body, created) VALUES (?, ?, ?, ?)', { pid, cid, body, now() })
    if owner ~= cid then
        local _, s = onlineByCid(owner)
        if s then push(s, 'insta', { text = ('@%s: %s'):format(me, body) }) end
    end
    return H['insta.comments'](src, P, d)
end

H['insta.delete'] = function(_, P, d)
    local pid = tonumber(d.id) or 0
    local n = MySQL.update.await('DELETE FROM bnd_phone_insta_posts WHERE id = ? AND citizenid = ?', { pid, P.PlayerData.citizenid })
    if (tonumber(n) or 0) > 0 then
        MySQL.update.await('DELETE FROM bnd_phone_insta_likes WHERE post_id = ?', { pid })
        MySQL.update.await('DELETE FROM bnd_phone_insta_comments WHERE post_id = ?', { pid })
    end
    return { ok = true }
end

------------------------------------------------------------------ 뉴스 (bnd_press 기사)
H['news.list'] = function()
    if not pressReady() then return { ok = true, list = {}, missing = true } end
    local rows = MySQL.query.await([[
        SELECT a.id, a.kind, a.title, a.image, a.author_name, a.published_at, LEFT(a.content, 80) AS preview,
            (SELECT v.views FROM bnd_press_views v WHERE v.article_id = a.id) AS views,
            (SELECT COUNT(*) FROM bnd_press_comments c WHERE c.article_id = a.id) AS cmts
        FROM bnd_press_articles a WHERE a.status = 'published' ORDER BY a.published_at DESC, a.id DESC LIMIT 40]]) or {}
    local list = {}
    for _, r in ipairs(rows) do
        list[#list + 1] = { id = r.id, kind = r.kind, title = r.title, image = r.image or '', author = r.author_name or '',
            at = r.published_at, preview = r.preview or '', views = tonumber(r.views) or 0, comments = tonumber(r.cmts) or 0 }
    end
    return { ok = true, list = list }
end

-- 조회수: 같은 사람이 같은 기사를 다시 열면 30분 동안은 안 올라가요
local NewsSeen, NewsCmtAt = {}, {}
local function newsViews(id) return tonumber(MySQL.scalar.await('SELECT views FROM bnd_press_views WHERE article_id = ?', { id })) or 0 end
local function newsComments(id, cid, canDel)
    local rows = MySQL.query.await('SELECT id, citizenid, name, body, created FROM bnd_press_comments WHERE article_id = ? ORDER BY id ASC LIMIT 200', { id }) or {}
    local list = {}
    for _, c in ipairs(rows) do
        list[#list + 1] = { id = c.id, name = c.name, body = c.body, at = c.created, mine = c.citizenid == cid, del = canDel or c.citizenid == cid }
    end
    return list
end
-- 방송국 편집국장(대표)은 아무 댓글이나 지울 수 있어요
local function newsMod(P)
    local j = P and P.PlayerData.job
    return j and j.name == 'reporter' and (j.isboss == true) or false
end

H['news.article'] = function(_, P, d)
    if not pressReady() then return fail('신문사 모드(bnd_press)가 켜져 있지 않아요.') end
    local id = tonumber(d.id) or 0
    local r = MySQL.single.await([[
        SELECT id, kind, title, content, image, author_name, published_at FROM bnd_press_articles
        WHERE id = ? AND status = 'published']], { id })
    if not r then return fail('내려간 기사예요.') end
    local cid = P and P.PlayerData.citizenid or ''
    local key = cid .. ':' .. id
    if not NewsSeen[key] or now() - NewsSeen[key] >= 1800 then
        NewsSeen[key] = now()
        local n = MySQL.update.await('UPDATE bnd_press_views SET views = views + 1 WHERE article_id = ?', { id })
        if (tonumber(n) or 0) == 0 then MySQL.insert.await('INSERT INTO bnd_press_views (article_id, views) VALUES (?, 1)', { id }) end
    end
    return { ok = true, article = { id = r.id, kind = r.kind, title = r.title, content = r.content, image = r.image or '',
        author = r.author_name or '', at = r.published_at, views = newsViews(id) }, comments = newsComments(id, cid, newsMod(P)) }
end

H['news.comment'] = function(_, P, d)
    if not pressReady() then return fail('신문사 모드(bnd_press)가 켜져 있지 않아요.') end
    local cid, id = P.PlayerData.citizenid, tonumber(d.id) or 0
    local body = text(d.body, 200)
    if not body then return fail('댓글은 1~200자로 써 주세요.') end
    if NewsCmtAt[cid] and now() - NewsCmtAt[cid] < 10 then return fail('댓글은 10초에 한 번 쓸 수 있어요.') end
    local ok = MySQL.scalar.await("SELECT COUNT(*) FROM bnd_press_articles WHERE id = ? AND status = 'published'", { id })
    if (tonumber(ok) or 0) == 0 then return fail('내려간 기사예요.') end
    NewsCmtAt[cid] = now()
    MySQL.insert.await('INSERT INTO bnd_press_comments (article_id, citizenid, name, body, created) VALUES (?, ?, ?, ?, ?)', { id, cid, charName(P), body, now() })
    return { ok = true, comments = newsComments(id, cid, newsMod(P)) }
end

H['news.commentDelete'] = function(_, P, d)
    local cid, cmt = P.PlayerData.citizenid, tonumber(d.cid) or 0
    local row = MySQL.single.await('SELECT article_id, citizenid FROM bnd_press_comments WHERE id = ?', { cmt })
    if not row then return fail('이미 지워진 댓글이에요.') end
    if row.citizenid ~= cid and not newsMod(P) then return fail('내 댓글만 지울 수 있어요.') end
    MySQL.update.await('DELETE FROM bnd_press_comments WHERE id = ?', { cmt })
    return { ok = true, comments = newsComments(row.article_id, cid, newsMod(P)) }
end

------------------------------------------------------------------ 뉴스 라이브 (방송국 전체에서 한 번에 하나)
local Live = nil   -- { src, cid, name, title, at, viewers = { [src] = true }, cam = { ... }, camAt }

local function liveCanHost(P)
    local j = P and P.PlayerData.job and P.PlayerData.job.name or ''
    for _, n in ipairs(Config.Live.Jobs or {}) do if n == j then return true end end
    return false
end

local function liveViewers()
    local n = 0
    if Live then for _ in pairs(Live.viewers) do n = n + 1 end end
    return n
end

local function livePublic()
    if not Live then return nil end
    return { title = Live.title, name = Live.name, at = Live.at, elapsed = now() - Live.at, viewers = liveViewers(), host = Live.src }
end

local function setCull(src, r)
    pcall(SetPlayerCullingRadius, src, r + 0.0)
end

local function liveCountPush()
    if not Live then return end
    local n = liveViewers()
    TriggerClientEvent('bnd_phone:client:liveViewers', Live.src, n)
    for v in pairs(Live.viewers) do TriggerClientEvent('bnd_phone:client:liveViewers', v, n) end
end

local function liveLeave(src)
    if not Live or not Live.viewers[src] then return end
    Live.viewers[src] = nil
    setCull(src, 0.0)
    liveCountPush()
end

local function liveEnd(reason)
    if not Live then return end
    local L = Live
    Live = nil
    for v in pairs(L.viewers) do
        setCull(v, 0.0)
        TriggerClientEvent('bnd_phone:client:liveEnded', v, reason)
    end
    TriggerClientEvent('bnd_phone:client:liveHost', L.src, false, reason)
    TriggerClientEvent('bnd_phone:client:liveNotify', -1, nil)
end

H['live.state'] = function(src, P)
    return { ok = true, enabled = Config.Live.Enabled ~= false, live = livePublic(), canHost = liveCanHost(P),
        mine = Live ~= nil and Live.src == src, watching = Live ~= nil and Live.viewers[src] == true }
end

H['live.start'] = function(src, P, d)
    if Config.Live.Enabled == false then return fail('라이브가 꺼져 있어요.') end
    if not liveCanHost(P) then return fail('방송국 사람만 라이브를 할 수 있어요.') end
    if Live then
        if Live.src == src then return fail('이미 라이브 중이에요.') end
        return fail(('지금 %s 기자가 라이브 중이에요. 방송국 라이브는 한 번에 하나만 할 수 있어요.'):format(Live.name))
    end
    local title = text(d.title, 40)
    if not title then return fail('라이브 제목을 1~40자로 적어 주세요.') end
    Live = { src = src, cid = P.PlayerData.citizenid, name = charName(P), title = title, at = now(), viewers = {}, chat = {}, chatAt = {} }
    TriggerClientEvent('bnd_phone:client:liveHost', src, true, livePublic())
    TriggerClientEvent('bnd_phone:client:liveNotify', -1, livePublic())
    return { ok = true, live = livePublic(), mine = true }
end

H['live.stop'] = function(src)
    if not Live or Live.src ~= src then return fail('진행 중인 내 라이브가 없어요.') end
    liveEnd('라이브가 끝났어요.')
    return { ok = true }
end

H['live.watch'] = function(src)
    if not Live then return fail('지금 진행 중인 라이브가 없어요.') end
    if Live.src == src then return fail('내 라이브는 시청할 수 없어요.') end
    Live.viewers[src] = true
    setCull(src, Config.Live.CullRadius or 5000.0)
    local info = livePublic()
    info.cam = Live.cam
    info.chat = Live.chat
    TriggerClientEvent('bnd_phone:client:liveWatch', src, info)
    liveCountPush()
    return { ok = true }
end

-- 기자 카메라 위치 (기자 → 서버 → 시청자들)
RegisterNetEvent('bnd_phone:server:liveCam', function(c)
    local src = source
    if not Live or Live.src ~= src or type(c) ~= 'table' then return end
    local t = GetGameTimer()
    if Live.camAt and t - Live.camAt < 60 then return end
    Live.camAt = t
    local cam = {}
    for _, k in ipairs({ 'x', 'y', 'z', 'rx', 'ry', 'rz', 'fov' }) do
        local v = tonumber(c[k])
        if not v or v ~= v then return end
        cam[k] = v
    end
    Live.cam = cam
    for v in pairs(Live.viewers) do TriggerClientEvent('bnd_phone:client:liveCam', v, cam) end
end)

-- 실시간 댓글 (시청자 · 기자) → 기자와 시청자 모두에게
RegisterNetEvent('bnd_phone:server:liveChat', function(text)
    local src = source
    if not Live or (Live.src ~= src and not Live.viewers[src]) then return end
    local C = Config.Live.Chat or {}
    if C.Enabled == false then return end
    text = tostring(text or ''):gsub('[%c<>]', ' '):gsub('^%s+', ''):gsub('%s+$', '')
    if text == '' then return end
    local max = C.MaxLength or 80
    if utf8.len(text) and utf8.len(text) > max then text = text:sub(1, utf8.offset(text, max + 1) - 1) end
    local t = GetGameTimer()
    if Live.chatAt[src] and t - Live.chatAt[src] < (C.Cooldown or 1500) then
        return TriggerClientEvent('QBCore:Notify', src, '댓글은 조금 천천히 써 주세요.', 'error')
    end
    Live.chatAt[src] = t
    local P = QBCore.Functions.GetPlayer(src)
    local msg = { name = P and charName(P) or ('#' .. src), text = text, host = Live.src == src, at = now() }
    Live.chat[#Live.chat + 1] = msg
    while #Live.chat > (C.Keep or 40) do table.remove(Live.chat, 1) end
    TriggerClientEvent('bnd_phone:client:liveChat', Live.src, msg)
    for v in pairs(Live.viewers) do TriggerClientEvent('bnd_phone:client:liveChat', v, msg) end
end)

RegisterNetEvent('bnd_phone:server:liveLeave', function() liveLeave(source) end)
RegisterNetEvent('bnd_phone:server:liveStop', function()
    local src = source
    if Live and Live.src == src then liveEnd('라이브가 끝났어요.') end
end)

AddEventHandler('playerDropped', function()
    local src = source
    if not Live then return end
    if Live.src == src then liveEnd('기자 연결이 끊겨서 라이브가 끝났어요.') else liveLeave(src) end
end)

-- 직업이 바뀌거나 시간이 다 되면 끝내요
CreateThread(function()
    while true do
        Wait(5000)
        if Live then
            local P = QBCore.Functions.GetPlayer(Live.src)
            if not P or P.PlayerData.citizenid ~= Live.cid then liveEnd('기자 연결이 끊겨서 라이브가 끝났어요.')
            elseif not liveCanHost(P) then liveEnd('기자가 방송국을 떠나서 라이브가 끝났어요.')
            elseif (Config.Live.MaxMinutes or 0) > 0 and now() - Live.at >= Config.Live.MaxMinutes * 60 then
                liveEnd(('라이브 최대 시간(%d분)이 지나서 끝났어요.'):format(Config.Live.MaxMinutes))
            end
        end
    end
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() or not Live then return end
    for v in pairs(Live.viewers) do setCull(v, 0.0) end
end)

------------------------------------------------------------------ 은행
local function bankLog(cid, amount, label)
    MySQL.insert('INSERT INTO bnd_phone_bank_log (citizenid, amount, label, created) VALUES (?, ?, ?, ?)', { cid, amount, label, now() })
end

H['bank.info'] = function(_, P)
    local m = P.PlayerData.money or {}
    local rows = MySQL.query.await('SELECT amount, label, created FROM bnd_phone_bank_log WHERE citizenid = ? ORDER BY id DESC LIMIT 30', { P.PlayerData.citizenid }) or {}
    return { ok = true, bank = math.floor(m.bank or 0), cash = math.floor(m.cash or 0), log = rows,
        name = charName(P), account = P.PlayerData.citizenid }
end

H['bank.transfer'] = function(src, P, d)
    local cid, me = P.PlayerData.citizenid, myPhone(P)
    local to = digits(d.number)
    local amount = math.floor(tonumber(d.amount) or 0)
    if amount < Config.Bank.MinTransfer or amount > Config.Bank.MaxTransfer then
        return fail(('보낼 금액은 %d원 ~ %d원 사이로 적어 주세요.'):format(Config.Bank.MinTransfer, Config.Bank.MaxTransfer))
    end
    local memo = trim(d.memo)
    if ulen(memo) < 0 or ulen(memo) > 20 then return fail('메모는 20자까지예요.') end
    if to == '' or to == me then return fail('받는 사람 전화번호를 확인해 주세요.') end
    local tcid = cidByPhone(to)
    if not tcid then return fail('없는 번호예요.') end
    if tcid == cid then return fail('나에게는 보낼 수 없어요.') end
    if (P.PlayerData.money.bank or 0) < amount then return fail('잔액이 모자라요.') end
    if not P.Functions.RemoveMoney('bank', amount, 'phone-transfer') then return fail('잔액이 모자라요.') end
    local label = memo ~= '' and (' · ' .. memo) or ''
    local TP, tsrc = onlineByCid(tcid)
    if TP then
        TP.Functions.AddMoney('bank', amount, 'phone-transfer')
        push(tsrc, 'bank', { text = commas(('%s 님이 %s원 보냈어요.%s'):format(me, amount, label)) })
    else
        local n = MySQL.update.await([[UPDATE players SET money = JSON_SET(money, '$.bank', CAST(JSON_EXTRACT(money, '$.bank') AS DECIMAL(20,0)) + ?)
            WHERE citizenid = ? AND JSON_VALID(money)]], { amount, tcid })
        if (tonumber(n) or 0) == 0 then
            P.Functions.AddMoney('bank', amount, 'phone-transfer-refund')
            return fail('보내지 못했어요. 돈은 돌려 드렸어요.')
        end
    end
    bankLog(cid, -amount, ('%s 에게 송금%s'):format(to, label))
    bankLog(tcid, amount, ('%s 에게서 받음%s'):format(me, label))
    return H['bank.info'](src, P)
end

------------------------------------------------------------------ 통합 서비스 (호출)
local Requests = {}      -- [호출 번호] = { id, service, reason, label, reasonLabel, src, cid, number, x, y, z, status, worker, workerNum, at }
local NextRequest = 0

local function serviceById(id)
    for _, s in ipairs(Config.Services) do if s.id == id then return s end end
end

local function reasonOf(svc, rid)
    for _, r in ipairs(svc.reasons or {}) do if r.id == rid then return r end end
end

local function jobIn(P, jobs)
    local job = P.PlayerData.job or {}
    if job.onduty == false then return false end
    for _, j in ipairs(jobs or {}) do if job.name == j then return true end end
    return false
end

-- 이 사람이 이 호출을 받을 수 있는 직원인지 (사유에 따로 정한 직업이 있으면 그걸로)
local function canHandle(P, req)
    local svc = serviceById(req.service)
    if not svc then return false end
    local r = reasonOf(svc, req.reason)
    return jobIn(P, (r and r.jobs) or svc.jobs)
end

local function workersFor(svc, reason)
    local list = {}
    local jobs = (reason and reason.jobs) or svc.jobs
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if jobIn(OP, jobs) then list[#list + 1] = { src = osrc, P = OP } end
    end
    return list
end

local function myActiveRequest(cid)
    for _, r in pairs(Requests) do
        if r.cid == cid and (r.status == 'pending' or r.status == 'assigned') then return r end
    end
end

local DONE_HINT = { board = '손님이 내 차에 타면 자동으로 완료돼요', arrive = '호출 위치에 도착하면 자동으로 완료돼요', manual = '일을 마치면 완료를 눌러 주세요' }
local function doneOf(r)
    local svc = serviceById(r.service)
    local rs = svc and reasonOf(svc, r.reason)
    return (rs and rs.done) or (svc and svc.done) or 'arrive'
end

local function hintOf(r)
    local svc = serviceById(r.service)
    local rs = svc and reasonOf(svc, r.reason)
    return (rs and rs.hint) or DONE_HINT[doneOf(r)] or ''
end

local function publicRequest(r)
    return { id = r.id, service = r.service, reason = r.reason, label = r.label, reasonLabel = r.reasonLabel, icon = r.icon,
        number = r.number, body = r.body, status = r.status, workerNum = r.workerNum or '', at = r.at,
        x = r.x, y = r.y, z = r.z, doneHint = hintOf(r) }
end

local orgOnDone = nil     -- 직업 MDT 업무 기록 (아래에서 정해요)
local ServiceDone = {}   -- 직업 MDT: 서비스별 끝난 호출 (최근 60개 · 서버 메모리) [service] = { ... }
local function workerNameOf(r) local W = r.worker and QBCore.Functions.GetPlayer(r.worker) return W and charName(W) or nil end
local function finishRequest(r, status, msg)
    r.status = status
    r.closedAt = now()
    if r.service then
        local L = ServiceDone[r.service] or {}
        ServiceDone[r.service] = L
        table.insert(L, 1, { id = r.id, reason = r.reason, reasonLabel = r.reasonLabel, status = status, worker = workerNameOf(r), at = r.closedAt })
        if #L > 60 then L[#L] = nil end
        if status == 'done' and r.worker and orgOnDone then pcall(orgOnDone, r) end
    end
    push(r.src, 'svcUpdate', { request = publicRequest(r), text = msg })
    if r.worker and r.worker ~= r.src then push(r.worker, 'svcUpdate', { request = publicRequest(r), text = msg, worker = true }) end
end

-- 오래된 호출 정리
CreateThread(function()
    while true do
        Wait(30000)
        local t = now()
        for id, r in pairs(Requests) do
            if r.status == 'pending' and t - r.at > Config.ServiceExpire then
                finishRequest(r, 'expired', '받을 수 있는 직원이 없어서 호출이 취소됐어요.')
            end
            if r.closedAt and t - r.closedAt > 600 then Requests[id] = nil end
        end
    end
end)

H['service.list'] = function(_, P)
    local list, iWork = {}, false
    for _, s in ipairs(Config.Services) do
        local online = #workersFor(s)
        local reasons = {}
        for _, r in ipairs(s.reasons or {}) do
            reasons[#reasons + 1] = { id = r.id, label = r.label, icon = r.icon, online = #workersFor(s, r) }
        end
        if jobIn(P, s.jobs) then iWork = true end
        list[#list + 1] = { id = s.id, label = s.label, sub = s.sub or '', icon = s.icon, color = s.color or '#555', kind = s.kind or 'call',
            online = online, reasons = reasons }
    end
    local mine = myActiveRequest(P.PlayerData.citizenid)
    return { ok = true, list = list, mine = mine and publicRequest(mine) or false, worker = iWork }
end

H['service.request'] = function(src, P, d)
    local svc = serviceById(d.id)
    if not svc then return fail('없는 기관이에요.') end
    local reason = reasonOf(svc, d.reason)
    if not reason then return fail('호출 사유를 골라 주세요.') end
    local body = trim(d.body)
    if ulen(body) < 0 or ulen(body) > 150 then return fail('추가 내용은 150자까지예요.') end
    local cid = P.PlayerData.citizenid
    local cur = myActiveRequest(cid)
    if cur then return fail(('이미 진행 중인 호출이 있어요. (%s · %s)'):format(cur.label, cur.reasonLabel)) end
    local workers = workersFor(svc, reason)
    if #workers == 0 then return fail(('지금 %s 근무자가 없어요.'):format(reason.label)) end
    local c = GetEntityCoords(GetPlayerPed(src))
    NextRequest = NextRequest + 1
    local r = { id = NextRequest, service = svc.id, reason = reason.id, label = svc.label, reasonLabel = reason.label, icon = reason.icon or svc.icon,
        src = src, cid = cid, number = myPhone(P), body = body, x = c.x + 0.0, y = c.y + 0.0, z = c.z + 0.0,
        status = 'pending', at = now() }
    Requests[r.id] = r
    for _, w in ipairs(workers) do
        if w.src ~= src then push(w.src, 'svcNew', publicRequest(r)) end
    end
    return { ok = true, request = publicRequest(r) }
end

H['service.cancel'] = function(src, P)
    local r = myActiveRequest(P.PlayerData.citizenid)
    if not r then return { ok = true } end
    finishRequest(r, 'cancelled', '호출을 취소했어요.')
    return { ok = true }
end

H['service.status'] = function(_, P, d)
    local r = Requests[tonumber(d.id) or 0]
    if not r or r.cid ~= P.PlayerData.citizenid then return fail('없는 호출이에요.') end
    return { ok = true, request = publicRequest(r) }
end

-- 직원용: 내가 받을 수 있는 호출 목록
H['service.manage'] = function(src, P)
    local list = {}
    for _, r in pairs(Requests) do
        if (r.status == 'pending' and canHandle(P, r) and not (r.declined and r.declined[src])) or (r.status == 'assigned' and r.worker == src) then
            local e = publicRequest(r)
            e.mine = r.worker == src
            list[#list + 1] = e
        end
    end
    table.sort(list, function(a, b)
        if a.mine ~= b.mine then return a.mine end
        return a.at > b.at
    end)
    local iWork = false
    for _, s in ipairs(Config.Services) do if jobIn(P, s.jobs) then iWork = true end end
    return { ok = true, list = list, worker = iWork }
end

H['service.accept'] = function(src, P, d)
    local r = Requests[tonumber(d.id) or 0]
    if not r or r.status ~= 'pending' then return fail('이미 다른 직원이 받았거나 취소된 호출이에요.') end
    if not canHandle(P, r) then return fail('이 호출을 받을 수 있는 직원이 아니에요.') end
    if r.src == src then return fail('내 호출은 내가 받을 수 없어요.') end
    r.status = 'assigned'
    r.worker = src
    r.workerNum = myPhone(P)
    push(r.src, 'svcUpdate', { request = publicRequest(r), text = '직원이 배정됐어요. 곧 도착해요.' })
    return { ok = true, request = publicRequest(r) }
end

H['service.finish'] = function(src, _, d)
    local r = Requests[tonumber(d.id) or 0]
    if not r or r.status ~= 'assigned' or r.worker ~= src then return fail('내가 맡은 호출이 아니에요.') end
    finishRequest(r, 'done', '서비스가 완료됐어요. 이용해 주셔서 고마워요.')
    return { ok = true }
end

-- 다른 모드에서 쓰는 것 (예: bnd_mechanic 이 수리를 마치면 호출 완료)
--   exports.bnd_phone:GetAssignedRequest(직원 src, 기관 id, 사유 id) → { id, src = 호출한 사람 src } 또는 nil
--   exports.bnd_phone:FinishRequest(호출 번호, 안내 문구)
exports('GetAssignedRequest', function(workerSrc, serviceId, reasonId)
    for _, r in pairs(Requests) do
        if r.status == 'assigned' and r.worker == workerSrc and (not serviceId or r.service == serviceId) and (not reasonId or r.reason == reasonId) then
            return { id = r.id, src = r.src, x = r.x, y = r.y, z = r.z }
        end
    end
    return nil
end)
exports('FinishRequest', function(id, msg)
    local r = Requests[tonumber(id) or 0]
    if not r or r.status ~= 'assigned' then return false end
    finishRequest(r, 'done', msg or '서비스가 완료됐어요. 이용해 주셔서 고마워요.')
    return true
end)

-- 직원이 호출을 거부 (내 목록에서 빠지고, 근무 중인 직원이 모두 거부하면 호출이 끝나요)
H['service.decline'] = function(src, P, d)
    local r = Requests[tonumber(d.id) or 0]
    if not r or r.status ~= 'pending' then return fail('이미 처리된 호출이에요.') end
    if not canHandle(P, r) then return fail('이 호출을 받을 수 있는 직원이 아니에요.') end
    r.declined = r.declined or {}
    r.declined[src] = true
    local svc = serviceById(r.service)
    local left = 0
    for _, w in ipairs(workersFor(svc, reasonOf(svc, r.reason))) do
        if w.src ~= r.src and not r.declined[w.src] then left = left + 1 end
    end
    if left == 0 then
        finishRequest(r, 'declined', '지금은 받을 수 있는 직원이 없어요. 잠시 뒤에 다시 호출해 주세요.')
    end
    return { ok = true }
end

-- 자동 완료: 택시는 손님이 기사 차에 타면, 경찰 · EMS 등은 직원이 호출 위치에 도착하면
CreateThread(function()
    while true do
        Wait(2000)
        for _, r in pairs(Requests) do
            if r.status == 'assigned' and r.worker then
                local kind = doneOf(r)
                local wped = GetPlayerPed(r.worker)
                if wped and wped ~= 0 then
                    if kind == 'board' then
                        local cped = GetPlayerPed(r.src)
                        local veh = cped ~= 0 and GetVehiclePedIsIn(cped, false) or 0
                        if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == wped then
                            finishRequest(r, 'done', '손님이 탑승했어요. 호출을 완료했어요.')
                        end
                    elseif kind == 'arrive' then
                        local wc = GetEntityCoords(wped)
                        local dx, dy = wc.x - r.x, wc.y - r.y
                        if math.sqrt(dx * dx + dy * dy) <= (Config.ServiceArriveRadius or 25.0) then
                            finishRequest(r, 'done', '직원이 도착했어요. 호출을 완료했어요.')
                        end
                    end
                end
            end
        end
    end
end)

-- 직원이 호출을 다시 내려놓기 (다른 직원이 받을 수 있게)
H['service.release'] = function(src, _, d)
    local r = Requests[tonumber(d.id) or 0]
    if not r or r.status ~= 'assigned' or r.worker ~= src then return fail('내가 맡은 호출이 아니에요.') end
    r.status, r.worker, r.workerNum = 'pending', nil, nil
    push(r.src, 'svcUpdate', { request = publicRequest(r), text = '담당 직원이 바뀌어요. 다시 배정 중이에요.' })
    return { ok = true }
end

------------------------------------------------------------------ 경찰 업무 앱
local function PA() return Config.PoliceApp or { Job = 'police', ChiefGrade = 4 } end
local function isPolice(P) local j = P and P.PlayerData.job or {} return j.name == PA().Job end
local function isChief(P)
    local j = P and P.PlayerData.job or {}
    local g = j.grade or {}
    return isPolice(P) and (j.isboss or g.isboss or (tonumber(g.level) or 0) >= (PA().ChiefGrade or 4))
end
local function polApi(fn, ...)
    if GetResourceState('bnd_police') ~= 'started' then return nil end
    local args = { ... }
    local ok, a, b = pcall(function() return exports.bnd_police[fn](exports.bnd_police, table.unpack(args)) end)
    if ok then return a, b end
end

local WEAPON_NAMES = {}
local function weaponLabel(hash)
    if not hash or hash == 0 or hash == GetHashKey('WEAPON_UNARMED') then return '' end
    if WEAPON_NAMES[hash] == nil then
        local w = QBCore.Shared.Weapons and QBCore.Shared.Weapons[hash]
        WEAPON_NAMES[hash] = w and (w.label or w.name) or '무기'
    end
    return WEAPON_NAMES[hash]
end

local function officerInfo(osrc, OP, detail)
    local j = OP.PlayerData.job or {}
    local md = OP.PlayerData.metadata or {}
    local ped = GetPlayerPed(osrc)
    local c = GetEntityCoords(ped)
    local veh = GetVehiclePedIsIn(ped, false)
    local incTitle = polApi('OfficerIncident', osrc)
    local svcTitle
    for _, r in pairs(Requests) do
        if r.status == 'assigned' and r.worker == osrc then svcTitle = r.label .. ' · ' .. r.reasonLabel end
    end
    local o = {
        src = osrc, name = charName(OP), grade = (j.grade and j.grade.name) or '', level = tonumber(j.grade and j.grade.level) or 0,
        callsign = tostring(md.callsign or ''), onduty = j.onduty == true, number = myPhone(OP),
        x = c.x + 0.0, y = c.y + 0.0, z = c.z + 0.0,
        task = incTitle or svcTitle or '', inCar = veh ~= 0,
        down = (md.isdead or md.inlaststand) and true or false, cuffed = md.ishandcuffed and true or false,
    }
    if detail then
        o.health = math.max(0, GetEntityHealth(ped) - 100)
        o.armor = GetPedArmour(ped)
        o.radio = tonumber(Player(osrc).state.radioChannel) or 0
        o.weapon = weaponLabel(GetSelectedPedWeapon(ped))
        if veh ~= 0 then
            o.vmodel = GetEntityModel(veh)
            o.plate = (GetVehicleNumberPlateText(veh) or ''):gsub('%s+', '')
            o.speed = math.floor(GetEntitySpeed(veh) * 3.6 + 0.5)
            o.driver = GetPedInVehicleSeat(veh, -1) == ped
        end
        o.cid = OP.PlayerData.citizenid
    end
    return o
end

H['police.home'] = function(src, P)
    if not isPolice(P) then return fail('경찰만 쓸 수 있는 앱이에요.') end
    local chief = isChief(P)
    -- 출동: 자동 신고 (bnd_police) + 시민 호출 (서비스 앱 · 경찰)
    local inc = {}
    for _, i in ipairs(polApi('GetIncidents') or {}) do
        local mine = false
        for _, r in ipairs(i.responders or {}) do if r.src == src then mine = true end end
        i.kind, i.mine, i.icon = 'inc', mine, '🚨'
        inc[#inc + 1] = i
    end
    for _, r in pairs(Requests) do
        if r.service == 'police' and (r.status == 'pending' or r.status == 'assigned' or (r.closedAt and now() - r.closedAt < 600)) then
            local wname
            if r.worker then wname = charName(QBCore.Functions.GetPlayer(r.worker)) end
            inc[#inc + 1] = { kind = 'svc', id = r.id, title = '시민 신고 · ' .. r.reasonLabel, msg = r.body or '', icon = r.icon or '📞',
                x = r.x, y = r.y, z = r.z, at = r.at, number = r.number,
                status = (r.status == 'pending' and 'open') or (r.status == 'assigned' and 'open') or 'closed',
                responders = r.worker and { { src = r.worker, name = wname or '' } } or {}, mine = r.worker == src, pending = r.status == 'pending' }
        end
    end
    table.sort(inc, function(a, b)
        if (a.status == 'open') ~= (b.status == 'open') then return a.status == 'open' end
        return a.at > b.at
    end)
    -- 인원
    local roster, onCount = {}, 0
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if isPolice(OP) then
            local on = (OP.PlayerData.job or {}).onduty == true
            if on then onCount = onCount + 1 end
            if on or chief or PA().ShowOffDutyToAll then roster[#roster + 1] = officerInfo(osrc, OP, chief) end
        end
    end
    table.sort(roster, function(a, b)
        if a.onduty ~= b.onduty then return a.onduty end
        if a.level ~= b.level then return a.level > b.level end
        return a.name < b.name
    end)
    -- 청장: 접속 안 한 경찰까지
    local offline
    if chief then
        offline = {}
        local online = {}
        for _, o in ipairs(roster) do online[o.cid or ''] = true end
        local rows = MySQL.query.await("SELECT citizenid, charinfo, job, last_updated FROM players WHERE JSON_VALID(job) AND JSON_UNQUOTE(JSON_EXTRACT(job, '$.name')) = ? LIMIT 80", { PA().Job }) or {}
        for _, row in ipairs(rows) do
            if not online[row.citizenid] then
                local ci = json.decode(row.charinfo or '{}') or {}
                local jb = json.decode(row.job or '{}') or {}
                offline[#offline + 1] = { name = (ci.lastname or '') .. (ci.firstname or ''), grade = jb.grade and jb.grade.name or '', number = digits(ci.phone or ''),
                    last = tostring(row.last_updated or '') }
            end
        end
    end
    local j = P.PlayerData.job or {}
    local wl = polApi('WantedList') or { wanted = {}, requests = {} }
    local myReq = 0
    for _, q in ipairs(wl.requests or {}) do if chief or q.bySrc == src then myReq = myReq + 1 end end
    return { ok = true, chief = chief, me = { name = charName(P), grade = j.grade and j.grade.name or '', onduty = j.onduty == true, src = src },
        incidents = inc, roster = roster, offline = offline, onCount = onCount, wantedCount = #(wl.wanted or {}), reqCount = myReq }
end

-- 수배령
H['police.wanted'] = function(src, P)
    if not isPolice(P) then return fail('경찰만 쓸 수 있는 앱이에요.') end
    local r = polApi('WantedList') or { wanted = {}, requests = {} }
    for _, w in ipairs(r.wanted) do w.canClear = isChief(P) or w.bySrc == src w.bySrc = nil end
    for _, q in ipairs(r.requests) do q.mine = q.bySrc == src q.bySrc = nil end
    if not isChief(P) then   -- 일반 경찰은 내 요청만 봐요
        local mine = {}
        for _, q in ipairs(r.requests) do if q.mine then mine[#mine + 1] = q end end
        r.requests = mine
    end
    return { ok = true, chief = isChief(P), wanted = r.wanted, requests = r.requests, minutes = (Config.PoliceApp and Config.PoliceApp.WantedMinutes) or { 10, 30, 60, 120 } }
end
H['police.players'] = function(src, P)
    if not isPolice(P) then return fail('경찰만 쓸 수 있어요.') end
    local list = {}
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if osrc ~= src then list[#list + 1] = { id = osrc, name = charName(OP), job = (OP.PlayerData.job or {}).label or '' } end
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return { ok = true, list = list }
end
-- 벌금: 가까이 있는 사람 · 빠른 선택 · 최근 기록
local function fineCfg() return (Config.PoliceApp and Config.PoliceApp.Fine) or { Max = 5000000, Range = 15.0, OfficerCut = 10, Presets = {} } end
local function wonStr(n) return (tostring(math.floor(n)):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')) end

H['police.fines'] = function(src, P)
    if not isPolice(P) then return fail('경찰만 쓸 수 있어요.') end
    local F = fineCfg()
    local my = GetEntityCoords(GetPlayerPed(src))
    local near = {}
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if osrc ~= src then
            local d = #(my - GetEntityCoords(GetPlayerPed(osrc)))
            local md = OP.PlayerData.metadata or {}
            local lic = type(md.licences) == 'table' and md.licences.driver == true and 'has' or (md.bnd_lic == 'revoked' and 'revoked' or 'none')
            if d <= F.Range then near[#near + 1] = { id = osrc, name = charName(OP), dist = math.floor(d + 0.5), lic = lic } end
        end
    end
    table.sort(near, function(a, b) return a.dist < b.dist end)
    local recent = MySQL.query.await('SELECT name, officer, amount, reason, created FROM bnd_police_fines ORDER BY id DESC LIMIT 30') or {}
    return { ok = true, near = near, presets = F.Presets or {}, max = F.Max, range = F.Range, cut = F.OfficerCut or 0, recent = recent }
end

H['police.fine'] = function(src, P, d)
    if not isPolice(P) then return fail('경찰만 벌금을 물릴 수 있어요.') end
    if (P.PlayerData.job or {}).onduty == false then return fail('출근한 뒤에 벌금을 물릴 수 있어요.') end
    local F = fineCfg()
    local target = tonumber(d.target)
    local amount = math.floor(tonumber(d.amount) or 0)
    local reason = text(d.reason, 60)
    if not target or target == src then return fail('벌금을 물릴 사람을 골라 주세요.') end
    if not reason then return fail('사유를 적어 주세요.') end
    if amount < 1000 or amount > F.Max then return fail(('금액은 1,000원 ~ %s원이에요.'):format(wonStr(F.Max))) end
    local T = QBCore.Functions.GetPlayer(target)
    if not T then return fail('대상을 찾을 수 없어요.') end
    if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(GetPlayerPed(target))) > F.Range + 2.0 then
        return fail('대상이 너무 멀리 있어요. 가까이 가서 물려 주세요.')
    end
    -- 계좌에서 빠져요 (마이너스 가능)
    T.Functions.RemoveMoney('bank', amount, 'police-fine')
    local cut = math.floor(amount * (F.OfficerCut or 0) / 100)
    if cut > 0 then P.Functions.AddMoney('bank', cut, 'police-fine-cut') end
    MySQL.insert.await('INSERT INTO bnd_police_fines (citizenid, name, officer_cid, officer, amount, reason, created) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { T.PlayerData.citizenid, charName(T), P.PlayerData.citizenid, charName(P), amount, reason, now() })
    local tnum = myPhone(T)
    if tnum and tnum ~= '' then
        deliverSms('선누도 경찰청', tnum, ('[벌금 고지] %s\n금액 %s원 · 계좌에서 빠졌어요.\n담당 %s'):format(reason, wonStr(amount), charName(P)))
    end
    TriggerClientEvent('QBCore:Notify', target, ('경찰에게 벌금 %s원을 받았어요. (%s)'):format(wonStr(amount), reason), 'error', 9000)
    return { ok = true, message = ('%s 님에게 벌금 %s원을 물렸어요.%s'):format(charName(T), wonStr(amount), cut > 0 and (' (징수한 %s원이 내 계좌로)'):format(wonStr(cut)) or '') }
end

-- 운전면허 취소 · 되돌리기 (가까이 있는 사람, 근무 중 경찰)
-- 이름으로 면허 찾기 (접속 중이면 거리 상관없이 · 접속 안 한 사람도)
local function licOf(md)
    md = type(md) == 'table' and md or {}
    if type(md.licences) == 'table' and md.licences.driver == true then return 'has' end
    return md.bnd_lic == 'revoked' and 'revoked' or 'none'
end
H['police.licSearch'] = function(src, P, d)
    if not isPolice(P) then return fail('경찰만 쓸 수 있어요.') end
    local q = (trim(d.q):gsub('%s', ''))
    if ulen(q) < 2 then return fail('이름을 2글자 이상 적어 주세요.') end
    local list, seen = {}, {}
    for _, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        local nm = charName(OP)
        if nm:find(q, 1, true) and OP.PlayerData.source ~= src then
            seen[OP.PlayerData.citizenid] = true
            list[#list + 1] = { cid = OP.PlayerData.citizenid, name = nm, online = true, lic = licOf(OP.PlayerData.metadata) }
        end
    end
    local rows = MySQL.query.await([[SELECT citizenid, charinfo, metadata FROM players WHERE JSON_VALID(charinfo)
        AND CONCAT(IFNULL(JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.lastname')), ''), IFNULL(JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.firstname')), '')) LIKE ? LIMIT 20]], { '%' .. q .. '%' }) or {}
    for _, r in ipairs(rows) do
        if not seen[r.citizenid] and r.citizenid ~= P.PlayerData.citizenid then
            local ci = json.decode(r.charinfo or '{}') or {}
            local okM, md = pcall(json.decode, r.metadata or '{}')
            list[#list + 1] = { cid = r.citizenid, name = (ci.lastname or '') .. (ci.firstname or ''), online = false, lic = licOf(okM and md or {}) }
        end
    end
    return { ok = true, list = list }
end

-- 접속 안 한 사람 면허: DB 에서 바로 바꿔요 (취소 · 경찰이 취소한 것만 되돌리기)
local function licOffline(cid, on)
    local raw = MySQL.scalar.await('SELECT metadata FROM players WHERE citizenid = ? LIMIT 1', { cid })
    if not raw then return false, '그 사람을 찾을 수 없어요.' end
    local okM, md = pcall(json.decode, raw)
    if not okM or type(md) ~= 'table' then return false, '그 사람 정보를 읽지 못했어요.' end
    md.licences = type(md.licences) == 'table' and md.licences or {}
    if on then
        if md.licences.driver == true then return false, '이미 면허가 있어요.' end
        if md.bnd_lic ~= 'revoked' then return false, '경찰이 취소한 면허만 되돌릴 수 있어요. (시험을 안 본 사람)' end
        md.licences.driver, md.bnd_lic, md.bnd_lic_date = true, 'passed', os.date('%Y.%m.%d')
    else
        if md.licences.driver ~= true then return false, '이미 면허가 없어요.' end
        md.licences.driver, md.bnd_lic, md.bnd_lic_date = false, 'revoked', ''
    end
    MySQL.update.await('UPDATE players SET metadata = ? WHERE citizenid = ?', { json.encode(md), cid })
    return true, on and '운전면허를 되돌렸어요. (접속 안 한 사람)' or '운전면허를 취소했어요. 다음에 접속하면 면허가 없어요.'
end

H['police.license'] = function(src, P, d)
    if not isPolice(P) then return fail('경찰만 쓸 수 있어요.') end
    if (P.PlayerData.job or {}).onduty == false then return fail('출근한 뒤에 쓸 수 있어요.') end
    -- 이름으로 찾은 사람 (거리 상관없음)
    if d.cid then
        local cid = tostring(d.cid)
        if cid == P.PlayerData.citizenid then return fail('자기 면허는 바꿀 수 없어요.') end
        if GetResourceState('bnd_license') ~= 'started' then return fail('운전면허 모드(bnd_license)가 꺼져 있어요.') end
        local T = onlineByCid(cid)
        local ok, msg
        if T then
            local okC
            okC, ok, msg = pcall(function() return exports['bnd_license']:PoliceSetLicense(T.PlayerData.source, d.on == true) end)
            if not okC then return fail('면허를 바꾸지 못했어요.') end
        else
            ok, msg = licOffline(cid, d.on == true)
        end
        if not ok then return fail(msg or '면허를 바꾸지 못했어요.') end
        return { ok = true, message = msg }
    end
    local target = tonumber(d.target)
    if not target or target == src or not QBCore.Functions.GetPlayer(target) then return fail('대상을 골라 주세요.') end
    if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(GetPlayerPed(target))) > fineCfg().Range + 2.0 then
        return fail('대상이 너무 멀리 있어요. 가까이 가서 해 주세요.')
    end
    if GetResourceState('bnd_license') ~= 'started' then return fail('운전면허 모드(bnd_license)가 꺼져 있어요.') end
    local okC, ok, msg = pcall(function() return exports['bnd_license']:PoliceSetLicense(target, d.on == true) end)
    if not okC then return fail('면허를 바꾸지 못했어요.') end
    if not ok then return fail(msg or '면허를 바꾸지 못했어요.') end
    return { ok = true, message = msg }
end

H['police.wantedRequest'] = function(src, P, d)
    if not isPolice(P) then return fail('경찰만 쓸 수 있어요.') end
    local ok, why = polApi('WantedRequest', src, tonumber(d.target), tostring(d.reason or ''), tonumber(d.minutes))
    if not ok then return fail(why or '요청하지 못했어요.') end
    return { ok = true, issued = why == 'issued' }
end
H['police.wantedDecide'] = function(src, P, d)
    if not isChief(P) then return fail('청장만 승인할 수 있어요.') end
    local ok, why = polApi('WantedDecide', src, tonumber(d.id), d.approve == true)
    if not ok then return fail(why or '처리하지 못했어요.') end
    return { ok = true }
end
H['police.wantedClear'] = function(src, P, d)
    if not isPolice(P) then return fail('경찰만 쓸 수 있어요.') end
    local ok, why = polApi('WantedClear', src, tostring(d.cid or ''))
    if not ok then return fail(why or '해제하지 못했어요.') end
    return { ok = true }
end

H['police.respond'] = function(src, P, d)
    if not isPolice(P) or not (P.PlayerData.job or {}).onduty then return fail('출근한 경찰만 출동할 수 있어요.') end
    if d.kind == 'svc' then return H['service.accept'](src, P, d) end
    local ok, why = polApi('Respond', tonumber(d.id), src)
    if not ok then return fail(why or '출동할 수 없어요.') end
    -- 같이 출동 중인 동료에게 알림
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if osrc ~= src and isPolice(OP) and (OP.PlayerData.job or {}).onduty then
            push(osrc, 'policeInfo', { text = ('%s 경관이 "%s" 출동했어요.'):format(charName(P), why and why.title or '신고') })
        end
    end
    return { ok = true }
end

H['police.close'] = function(src, P, d)
    if not isPolice(P) then return fail('경찰만 쓸 수 있어요.') end
    local chief = isChief(P)
    if d.kind == 'svc' then
        local r = Requests[tonumber(d.id) or 0]
        if chief and r and r.service == 'police' and (r.status == 'pending' or r.status == 'assigned') then
            finishRequest(r, 'done', '경찰청에서 신고를 종결했어요.')
            return { ok = true }
        end
        return H['service.finish'](src, P, d)
    end
    local ok, why = polApi('CloseIncident', tonumber(d.id), src, chief)
    if not ok then return fail(why or '종결할 수 없어요.') end
    return { ok = true }
end

------------------------------------------------------------------ 직업 MDT 공통 (교통정비공사 · 경찰청 · EMS · 방송국)
--   org: traffic · police · ems · press  →  직업 이름 · 서비스 호출 이름
local ORGS = {
    traffic = { job = 'traffic', service = 'traffic' },
    police  = { job = function() return PA().Job end, service = 'police' },
    ems     = { job = 'ambulance', service = 'ems' },
    press   = { job = 'reporter', service = 'press' },
}
local function orgJob(org) local o = ORGS[org] if not o then return nil end return type(o.job) == 'function' and o.job() or o.job end
local function inOrg(P, org) local j = orgJob(org) return j and P and (P.PlayerData.job or {}).name == j end
local function orgBoss(P, org)
    if not inOrg(P, org) then return false end
    if org == 'police' then return isChief(P) end
    local j = P.PlayerData.job or {}
    return j.isboss == true or (j.grade and j.grade.isboss == true)
end
local TJOB = 'traffic'
local function isTraffic(P) return inOrg(P, 'traffic') end
local function isTrafficBoss(P) return orgBoss(P, 'traffic') end
local function ostats(P, org)
    local m = (P.PlayerData.metadata or {})[org == 'traffic' and 'bnd_traffic' or ('bnd_org_' .. org)]
    return type(m) == 'table' and m or {}
end
-- 업무 기록: exports.bnd_phone:OrgStat(src, org, 항목, 수) · (예전) TrafficStat(src, 항목, 수)
local function addOrgStat(src, org, field, n)
    local P = QBCore.Functions.GetPlayer(tonumber(src) or -1)
    if not inOrg(P, org) then return end
    local m = {}
    for k, v in pairs(ostats(P, org)) do m[k] = v end
    m[field] = (tonumber(m[field]) or 0) + (tonumber(n) or 1)
    if not m.joined then m.joined = now() end
    P.Functions.SetMetaData(org == 'traffic' and 'bnd_traffic' or ('bnd_org_' .. org), m)
end
exports('OrgStat', addOrgStat)
orgOnDone = function(r)
    for org, o in pairs(ORGS) do if o.service == r.service then addOrgStat(r.worker, org, 'calls', 1) end end
end
exports('TrafficStat', function(src, field, n) return addOrgStat(src, 'traffic', field, n) end)
local function skillOf(n)
    if n >= 150 then return '장인' elseif n >= 50 then return '베테랑' elseif n >= 10 then return '숙련' end
    return '견습'
end
local function zoneOf(c)
    local z = ''
    if GetResourceState('bnd_zones') == 'started' then pcall(function() z = exports['bnd_zones']:GetZoneName(c.x, c.y) or '' end) end
    return z
end
local function noticeKey(org) return org == 'traffic' and 'traffic_notice' or ('org_notice_' .. org) end

H['org.dash'] = function(src, P, d)
    local org = tostring(d.org or 'traffic')
    if not ORGS[org] or not inOrg(P, org) then return fail('이 직업의 MDT 를 쓸 수 없어요.') end
    local m = ostats(P, org)
    if not m.joined then
        local nm = {} for k, v in pairs(m) do nm[k] = v end
        nm.joined = now()
        P.Functions.SetMetaData(org == 'traffic' and 'bnd_traffic' or ('bnd_org_' .. org), nm) m = nm
    end
    local j = P.PlayerData.job or {}
    local stats = {}
    for k, v in pairs(m) do stats[k] = v end
    local works = (tonumber(m.repair) or 0) + (tonumber(m.rides) or 0) + (tonumber(m.revives) or 0) + (tonumber(m.calls) or 0)
    local me = { name = charName(P), grade = j.grade and j.grade.name or '', onduty = j.onduty == true, skill = skillOf(works), joined = m.joined, stats = stats,
        callsign = tostring((P.PlayerData.metadata or {}).callsign or ''),
        repair = tonumber(m.repair) or 0, rides = tonumber(m.rides) or 0, tires = tonumber(m.tires) or 0, income = tonumber(m.income) or 0 }
    -- 서비스 호출: 진행 · 종료
    local svc = ORGS[org].service
    local active = {}
    for _, r in pairs(Requests) do
        if r.service == svc and (r.status == 'pending' or r.status == 'assigned') then
            active[#active + 1] = { id = r.id, reason = r.reason, reasonLabel = r.reasonLabel, status = r.status, worker = workerNameOf(r), at = r.at, mine = r.worker == src, icon = r.icon }
        end
    end
    table.sort(active, function(a, b) return a.at > b.at end)
    -- 인원
    local job = orgJob(org)
    local roster, on, off = {}, 0, 0
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if inOrg(OP, org) then
            local oj = OP.PlayerData.job or {}
            local duty = oj.onduty == true
            if duty then on = on + 1 else off = off + 1 end
            local task
            for _, r in pairs(Requests) do if r.status == 'assigned' and r.worker == osrc then task = r.reasonLabel end end
            if org == 'police' then task = polApi('OfficerIncident', osrc) or task end
            local omd = OP.PlayerData.metadata or {}
            roster[#roster + 1] = { name = charName(OP), grade = oj.grade and oj.grade.name or '', level = tonumber(oj.grade and oj.grade.level) or 0,
                onduty = duty, zone = zoneOf(GetEntityCoords(GetPlayerPed(osrc))), number = myPhone(OP), task = task,
                callsign = tostring(omd.callsign or ''), down = (omd.isdead or omd.inlaststand) and true or false }
        end
    end
    table.sort(roster, function(a, b) if a.onduty ~= b.onduty then return a.onduty end if a.level ~= b.level then return a.level > b.level end return a.name < b.name end)
    local okT, total = pcall(MySQL.scalar.await, "SELECT COUNT(*) FROM players WHERE JSON_VALID(job) AND JSON_UNQUOTE(JSON_EXTRACT(job, '$.name')) = ?", { job })
    if not okT then total = on + off end
    total = math.max(tonumber(total) or 0, on + off)
    local bl
    if org == 'traffic' then bl = MySQL.query.await('SELECT id, name, phone, reason, by_name, created FROM bnd_traffic_blacklist ORDER BY id DESC LIMIT 20') or {} end
    return { ok = true, org = org, boss = orgBoss(P, org), me = me, notice = GetResourceKvpString(noticeKey(org)) or '', noticeAt = tonumber(GetResourceKvpString(noticeKey(org) .. '_at') or '') or 0,
        calls = { active = active, done = ServiceDone[svc] or {} }, roster = roster, counts = { on = on, off = off, offline = math.max(0, total - on - off), total = total },
        blacklist = bl }
end
H['traffic.dash'] = function(src, P, d) return H['org.dash'](src, P, { org = 'traffic' }) end

H['org.notice'] = function(src, P, d)
    local org = tostring(d.org or 'traffic')
    if not ORGS[org] or not orgBoss(P, org) then return fail(org == 'police' and '청장만 공지를 바꿀 수 있어요.' or '사장(보스)만 공지를 바꿀 수 있어요.') end
    local body = tostring(d.text or ''):sub(1, 600)
    SetResourceKvp(noticeKey(org), body)
    SetResourceKvp(noticeKey(org) .. '_at', tostring(now()))
    return { ok = true }
end
H['traffic.notice'] = function(src, P, d) return H['org.notice'](src, P, { org = 'traffic', text = d.text }) end

-- 통신 (조직 단체 대화)
-- 합동 채팅 (경찰청 + EMS): org = 'joint'
local JOINT = { 'police', 'ems' }
local function inJoint(P) for _, o in ipairs(JOINT) do if inOrg(P, o) then return o end end end
local function orgOk(P, org)
    if org == 'joint' then return inJoint(P) ~= nil end
    return ORGS[org] ~= nil and inOrg(P, org)
end
H['org.comms'] = function(src, P, d)
    local org = tostring(d.org or 'traffic')
    if not orgOk(P, org) then return fail('이 직업의 MDT 를 쓸 수 없어요.') end
    local rows = MySQL.query.await('SELECT id, name, grade, body, created FROM bnd_org_msgs WHERE org = ? ORDER BY id DESC LIMIT 60', { org }) or {}
    return { ok = true, list = rows, me = charName(P) }
end
H['org.say'] = function(src, P, d)
    local org = tostring(d.org or 'traffic')
    if not orgOk(P, org) then return fail('이 직업의 MDT 를 쓸 수 없어요.') end
    local body = text(d.text, 280)
    if not body then return fail('내용을 적어 주세요.') end
    local j = P.PlayerData.job or {}
    local grade = j.grade and j.grade.name or ''
    if org == 'joint' then grade = (inJoint(P) == 'police' and '경찰 · ' or 'EMS · ') .. grade end
    MySQL.insert.await('INSERT INTO bnd_org_msgs (org, name, grade, body, created) VALUES (?, ?, ?, ?, ?)', { org, charName(P), grade, body, now() })
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if osrc ~= src and orgOk(OP, org) then push(osrc, 'trafficMsg', { org = org, name = charName(P), text = body }) end
    end
    return { ok = true }
end
H['traffic.comms'] = function(src, P) return H['org.comms'](src, P, { org = 'traffic' }) end
H['traffic.say'] = function(src, P, d) return H['org.say'](src, P, { org = 'traffic', text = d.text }) end

-- 블랙리스트: 직원 누구나 올리고 · 사장만 지워요
H['traffic.blSearch'] = function(src, P, d)
    if not isTraffic(P) then return fail('교통정비공사 직원만 쓸 수 있어요.') end
    local q = text(d.q, 30)
    if not q then return { ok = true, list = {} } end
    local like = '%' .. q .. '%'
    local rows = MySQL.query.await("SELECT citizenid, charinfo FROM players WHERE JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.phone')) LIKE ? OR CONCAT(IFNULL(JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.lastname')), ''), IFNULL(JSON_UNQUOTE(JSON_EXTRACT(charinfo, '$.firstname')), '')) LIKE ? LIMIT 15", { like, like }) or {}
    local list = {}
    for _, r in ipairs(rows) do
        local ci = json.decode(r.charinfo or '{}') or {}
        local b = MySQL.single.await('SELECT reason, by_name, created FROM bnd_traffic_blacklist WHERE citizenid = ?', { r.citizenid })
        list[#list + 1] = { cid = r.citizenid, name = (ci.lastname or '') .. (ci.firstname or ''), phone = digits(ci.phone or ''), black = b }
    end
    return { ok = true, list = list }
end
H['traffic.blAdd'] = function(src, P, d)
    if not isTraffic(P) then return fail('교통정비공사 직원만 쓸 수 있어요.') end
    local cid, reason = text(d.cid, 64), text(d.reason, 150)
    if not cid or not reason then return fail('대상과 사유를 정해 주세요.') end
    local row = MySQL.single.await('SELECT charinfo FROM players WHERE citizenid = ?', { cid })
    if not row then return fail('그런 사람이 없어요.') end
    local ci = json.decode(row.charinfo or '{}') or {}
    MySQL.insert.await('INSERT INTO bnd_traffic_blacklist (citizenid, name, phone, reason, by_name, created) VALUES (?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE reason = VALUES(reason), by_name = VALUES(by_name), created = VALUES(created)',
        { cid, (ci.lastname or '') .. (ci.firstname or ''), digits(ci.phone or ''), reason, charName(P), now() })
    return { ok = true }
end
H['traffic.blRemove'] = function(src, P, d)
    if not isTrafficBoss(P) then return fail('사장(보스)만 블랙리스트에서 지울 수 있어요.') end
    MySQL.update.await('DELETE FROM bnd_traffic_blacklist WHERE id = ?', { tonumber(d.id) or 0 })
    return { ok = true }
end

-- 추격 포기 (출근한 경찰 누구나): 같은 사건의 용의자 추적을 모두 끝내요
H['police.giveup'] = function(src, P, d)
    if not isPolice(P) or not (P.PlayerData.job or {}).onduty then return fail('출근한 경찰만 추격을 포기할 수 있어요.') end
    local ok, n, title = polApi('GiveUpPursuit', tonumber(d.id), src)
    if not ok then return fail(n or '추격을 포기할 수 없어요.') end
    for osrc, OP in pairs(QBCore.Functions.GetQBPlayers()) do
        if osrc ~= src and isPolice(OP) and (OP.PlayerData.job or {}).onduty then
            push(osrc, 'policeInfo', { text = ('%s 경관이 "%s" 추격을 포기했어요. (용의자 %d명 추적 끝)'):format(charName(P), title or '사건', n or 0) })
        end
    end
    return { ok = true, message = ('"%s" 추격을 포기했어요. (용의자 %d명 추적 끝)'):format(title or '사건', n or 0) }
end

------------------------------------------------------------------ 내 정보 (스탯)
H['stats.me'] = function(src, P)
    local pd = P.PlayerData
    local md, ci, j = pd.metadata or {}, pd.charinfo or {}, pd.job or {}
    local ped = GetPlayerPed(src)
    local maxH = math.max(1, GetEntityMaxHealth(ped) - 100)
    local out = {
        ok = true,
        name = charName(P), cid = pd.citizenid, phone = myPhone(P), birth = tostring(ci.birthdate or ''), gender = tonumber(ci.gender) == 1 and '여' or '남',
        nationality = tostring(ci.nationality or ''),
        job = j.label or j.name or '', grade = j.grade and j.grade.name or '', onduty = j.onduty == true, jobName = j.name or '',
        cash = (pd.money or {}).cash or 0, bank = (pd.money or {}).bank or 0,
        health = math.max(0, math.min(100, math.floor((GetEntityHealth(ped) - 100) / maxH * 100 + 0.5))), armor = GetPedArmour(ped),
        hunger = math.floor(tonumber(md.hunger) or 100), thirst = math.floor(tonumber(md.thirst) or 100), stress = math.floor(tonumber(md.stress) or 0),
        bac = tonumber(Player(src).state.bac) or 0,
        license = type(md.licences) == 'table' and md.licences.driver == true, licenseState = tostring(md.bnd_lic or ''),
        body = {}, skills = {},
    }
    local gym = type(md.bnd_gym) == 'table' and md.bnd_gym or {}
    for _, k in ipairs({ { 'stamina', '체력', '🏃' }, { 'strength', '근력', '💪' }, { 'lung', '폐활량', '🫁' } }) do
        out.body[#out.body + 1] = { label = k[2], icon = k[3], value = math.floor(tonumber(gym[k[1]]) or 0), max = 100 }
    end
    if GetResourceState('bnd_skill') == 'started' then
        local ok, list = pcall(function() return exports.bnd_skill:All(src) end)
        if ok and type(list) == 'table' then out.skills = list end
    end
    return out
end

-- 기관에 전화: 근무 중이고 통화 중이 아닌 직원에게 연결
H['service.callAgency'] = function(src, P, d)
    local svc = serviceById(d.id)
    if not svc then return fail('없는 기관이에요.') end
    local reason = reasonOf(svc, d.reason)
    for _, w in ipairs(workersFor(svc, reason)) do
        if w.src ~= src and not InCall[w.src] then
            local res = H['call.start'](src, P, { number = myPhone(w.P) })
            if res.ok then res.number = myPhone(w.P) end
            return res
        end
    end
    return fail(('지금 통화할 수 있는 %s 직원이 없어요.'):format(svc.label))
end

-- 기관에 메시지: 근무 중인 직원 모두에게 (위치 포함)
H['service.send'] = function(src, P, d)
    local svc = serviceById(d.id)
    if not svc then return fail('없는 기관이에요.') end
    local body = text(d.body, 200)
    if not body then return fail('내용을 1~200자로 써 주세요.') end
    local key = P.PlayerData.citizenid .. svc.id
    if ServiceWait[key] and now() - ServiceWait[key] < Config.ServiceCooldown then
        return fail(('조금 있다가 다시 보내 주세요. (%d초)'):format(Config.ServiceCooldown - (now() - ServiceWait[key])))
    end
    local workers = workersFor(svc)
    if #workers == 0 then return fail(('지금 %s 근무자가 없어요.'):format(svc.label)) end
    local from = myPhone(P)
    for _, w in ipairs(workers) do
        if w.src ~= src then
            local wnum = myPhone(w.P)
            if wnum ~= '' and wnum ~= from then
                MySQL.insert.await('INSERT INTO bnd_phone_messages (sender, receiver, body, created) VALUES (?, ?, ?, ?)',
                    { from, wnum, ('[%s 앞 메시지] %s'):format(svc.label, body), now() })
                push(w.src, 'sms', { from = from, body = ('[%s] %s'):format(svc.label, body) })
            end
        end
    end
    ServiceWait[key] = now()
    return { ok = true, sent = #workers }
end

------------------------------------------------------------------ 메모
H['notes.list'] = function(_, P)
    local rows = MySQL.query.await('SELECT id, title, body, updated FROM bnd_phone_notes WHERE citizenid = ? ORDER BY updated DESC LIMIT 100', { P.PlayerData.citizenid }) or {}
    return { ok = true, list = rows }
end

H['notes.save'] = function(src, P, d)
    local cid = P.PlayerData.citizenid
    local title = trim(d.title)
    local body = trim(d.body)
    if ulen(title) < 0 or ulen(title) > 40 then return fail('제목은 40자까지예요.') end
    if ulen(body) < 0 or ulen(body) > Config.NoteMax then return fail(('메모는 %d자까지예요.'):format(Config.NoteMax)) end
    if title == '' and body == '' then return fail('빈 메모는 저장하지 않아요.') end
    local id = tonumber(d.id) or 0
    if id > 0 then
        MySQL.update.await('UPDATE bnd_phone_notes SET title = ?, body = ?, updated = ? WHERE id = ? AND citizenid = ?', { title, body, now(), id, cid })
    else
        local count = MySQL.scalar.await('SELECT COUNT(*) FROM bnd_phone_notes WHERE citizenid = ?', { cid }) or 0
        if count >= 100 then return fail('메모가 너무 많아요.') end
        id = MySQL.insert.await('INSERT INTO bnd_phone_notes (citizenid, title, body, updated) VALUES (?, ?, ?, ?)', { cid, title, body, now() }) or 0
    end
    local res = H['notes.list'](src, P)
    res.id = id
    return res
end

H['notes.delete'] = function(src, P, d)
    MySQL.update.await('DELETE FROM bnd_phone_notes WHERE id = ? AND citizenid = ?', { tonumber(d.id) or 0, P.PlayerData.citizenid })
    return H['notes.list'](src, P)
end

------------------------------------------------------------------ 녹음
H['rec.list'] = function(_, P)
    local rows = MySQL.query.await('SELECT id, title, seconds, place, memo, created FROM bnd_phone_recordings WHERE citizenid = ? ORDER BY id DESC LIMIT 100', { P.PlayerData.citizenid }) or {}
    return { ok = true, list = rows }
end

H['rec.save'] = function(src, P, d)
    local cid = P.PlayerData.citizenid
    local title = text(d.title, 30) or os.date('녹음 %m-%d %H:%M')
    local secs = math.floor(tonumber(d.seconds) or 0)
    if secs < 1 or secs > 3600 then return fail('녹음 시간이 올바르지 않아요.') end
    local place = trim(d.place)
    if ulen(place) < 0 or ulen(place) > 60 then place = '' end
    local memo = trim(d.memo)
    if ulen(memo) < 0 or ulen(memo) > 500 then return fail('녹음 내용 메모는 500자까지예요.') end
    local count = MySQL.scalar.await('SELECT COUNT(*) FROM bnd_phone_recordings WHERE citizenid = ?', { cid }) or 0
    if count >= 100 then return fail('녹음이 너무 많아요.') end
    MySQL.insert.await('INSERT INTO bnd_phone_recordings (citizenid, title, seconds, place, memo, created) VALUES (?, ?, ?, ?, ?, ?)',
        { cid, title, secs, place, memo, now() })
    return H['rec.list'](src, P)
end

------------------------------------------------------------------ 선포티파이 (내 음악)
H['music.list'] = function(_, P)
    local rows = MySQL.query.await('SELECT id, title, url FROM bnd_phone_music WHERE citizenid = ? ORDER BY id ASC LIMIT 200', { P.PlayerData.citizenid }) or {}
    local list = {}
    for _, r in ipairs(rows) do
        if not tostring(r.url):lower():find('youtu', 1, true) then   -- 유튜브는 이제 안 돼요 (예전에 넣은 건 안 보여요)
            r.up = tostring(r.url):sub(1, 3) == 'up:'
            list[#list + 1] = r
        end
    end
    return { ok = true, list = list }
end

H['music.add'] = function(src, P, d)
    local cid = P.PlayerData.citizenid
    local title = text(d.title, 40)
    if not title then return fail('곡 이름을 1~40자로 적어 주세요.') end
    local url = goodUrl(d.url)
    if not url then return fail('음악 주소가 올바르지 않아요. (https:// 로 시작해야 해요)') end
    if url:lower():find('youtu', 1, true) then return fail('유튜브 주소는 안 돼요. mp3 파일 주소를 넣거나 내 PC 에서 올려 주세요.') end
    local count = MySQL.scalar.await('SELECT COUNT(*) FROM bnd_phone_music WHERE citizenid = ?', { cid }) or 0
    if count >= Config.Music.MaxTracks then return fail(('곡은 %d개까지 저장할 수 있어요.'):format(Config.Music.MaxTracks)) end
    MySQL.insert.await('INSERT INTO bnd_phone_music (citizenid, title, url, created) VALUES (?, ?, ?, ?)', { cid, title, url, now() })
    return H['music.list'](src, P)
end

H['music.delete'] = function(src, P, d)
    local url = MySQL.scalar.await('SELECT url FROM bnd_phone_music WHERE id = ? AND citizenid = ?', { tonumber(d.id) or 0, P.PlayerData.citizenid })
    MySQL.update.await('DELETE FROM bnd_phone_music WHERE id = ? AND citizenid = ?', { tonumber(d.id) or 0, P.PlayerData.citizenid })
    if url and UploadForget then UploadForget(url) end   -- 올린 곡 파일 (아무도 안 가지면)
    return H['music.list'](src, P)
end

-- 내 곡을 다른 사람에게 보내기 (받은 사람 '내 음악'에 저장 + 문자 알림 · 접속 안 해도 돼요)
H['music.share'] = function(src, P, d)
    local row = MySQL.single.await('SELECT title, url FROM bnd_phone_music WHERE id = ? AND citizenid = ?', { tonumber(d.id) or 0, P.PlayerData.citizenid })
    if not row then return fail('곡을 찾지 못했어요.') end
    local to = digits(d.number)
    if #to < 3 or #to > 15 then return fail('받을 사람 전화번호를 적어 주세요.') end
    if to == myPhone(P) then return fail('내 번호로는 보낼 수 없어요.') end
    local cid = cidByPhone(to)
    if not cid then return fail('없는 번호예요.') end
    if (tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM bnd_phone_music WHERE citizenid = ? AND url = ?', { cid, row.url })) or 0) > 0 then
        return fail('상대가 이미 가지고 있는 곡이에요.')
    end
    if (tonumber(MySQL.scalar.await('SELECT COUNT(*) FROM bnd_phone_music WHERE citizenid = ?', { cid })) or 0) >= Config.Music.MaxTracks then
        return fail('상대 음악 목록이 가득 찼어요.')
    end
    MySQL.insert.await('INSERT INTO bnd_phone_music (citizenid, title, url, created) VALUES (?, ?, ?, ?)', { cid, row.title, row.url, now() })
    deliverSms('선포티파이', to, ('%s님이 곡을 보냈어요 🎵 %s\n선포티파이 › 내 음악에 저장됐어요.'):format(charName(P), row.title))
    return { ok = true }
end

-- 선누도 음악: 서버 폴더(html/music)에 곡 파일이 실제로 있는지 확인해요 (켤 때 서버 콘솔에도 알려요)
local LibState, LibFile = {}, {}
local LibExtra, LibScanAt = {}, 0   -- config 에 안 적었지만 html/music 폴더에 있는 곡 (자동으로 목록에 넣어요)
-- html/music 폴더에 실제로 있는 파일 이름들 (서버 PC 에서 읽기 · 안 되면 빈 목록)
local MusicScanNote = ''
local function musicFolder()
    local out, how, err = {}, nil, nil
    local base = GetResourcePath(GetCurrentResourceName()) or ''
    local dir = base .. '/html/music'
    -- 윈도우인지: 경로가 C:/... 처럼 드라이브 글자로 시작하거나 \ 가 있으면
    local win = base:match('^%a:') ~= nil or base:find('\\', 1, true) ~= nil
    if not win and type(package) == 'table' and type(package.config) == 'string' then win = package.config:sub(1, 1) == '\\' end
    local wdir = dir:gsub('/', '\\')
    local cmd = win and ('dir /b /a-d "' .. wdir .. '"') or ('ls -1 "' .. dir .. '"')
    local function take(line)
        line = tostring(line or ''):gsub('[\r\n]', '')
        local l = line:lower()
        if l:match('%.mp3$') or l:match('%.ogg$') or l:match('%.m4a$') then out[#out + 1] = line end
    end
    -- 1) io.popen
    local ok1, e1 = pcall(function()
        if not (io and io.popen) then error('io.popen 없음') end
        local h = io.popen(cmd)
        if not h then error('io.popen 실패') end
        for line in h:lines() do take(line) end
        h:close()
        how = 'io.popen'
    end)
    -- 2) os.execute 로 목록 파일을 만들고 읽기
    if not how then
        local ok2, e2 = pcall(function()
            if not (os and os.execute and io and io.open) then error('os.execute 없음') end
            local tmp = dir .. '/_list.tmp'
            local wtmp = tmp:gsub('/', '\\')
            os.execute(win and (cmd .. ' > "' .. wtmp .. '"') or (cmd .. ' > "' .. tmp .. '"'))
            local f = io.open(tmp, 'r')
            if not f then error('목록 파일을 못 읽음') end
            for line in f:lines() do take(line) end
            f:close()
            pcall(os.remove, tmp)
            how = 'os.execute'
        end)
        if not ok2 then err = tostring(e1) .. ' / ' .. tostring(e2) end
    end
    MusicScanNote = how and ('폴더에서 음악 파일 %d개 읽음 (%s)'):format(#out, how) or ('폴더 목록을 못 읽었어요: ' .. tostring(err) .. ' · config.lua 의 Library 에 곡을 직접 적어 주세요')
    return out
end
local function squash(x) return (tostring(x or ''):lower():gsub('%.%w+$', ''):gsub('[^%w]', '')) end
local function checkLibrary()
    local folder = musicFolder()
    local res = GetCurrentResourceName()
    local lines, okN, total = {}, 0, 0
    for i, t in ipairs(Config.Music.Library or {}) do
        if type(t) == 'table' and t.file then
            total = total + 1
            -- file 이 없으면 alt 이름 · 흔한 변형(.mp3 두 번 등)도 찾아봐요
            local cands = { t.file }
            for _, a in ipairs(type(t.alt) == 'table' and t.alt or {}) do cands[#cands + 1] = a end
            cands[#cands + 1] = t.file .. '.mp3'
            local found
            for _, f in ipairs(cands) do
                if LoadResourceFile(res, 'html/music/' .. f) ~= nil then found = f break end
            end
            -- 그래도 없으면 폴더 안 파일 중 이름이 비슷한 것 (대소문자 · 띄어쓰기 · 기호 무시, 곡 제목 · 가수 이름으로도)
            if not found then
                local keys = { squash(t.file), squash((t.artist or '') .. (t.title or '')), squash((t.title or '') .. (t.artist or '')) }
                for _, f in ipairs(folder) do
                    local sf = squash(f)
                    for _, k in ipairs(keys) do
                        if k ~= '' and (sf == k or (#k >= 6 and sf:find(k, 1, true))) then found = f break end
                    end
                    if found then break end
                end
                if not found and t.title then
                    local st = squash(t.title)
                    for _, f in ipairs(folder) do if #st >= 4 and squash(f):find(st, 1, true) then found = f break end end
                end
                if found and LoadResourceFile(GetCurrentResourceName(), 'html/music/' .. found) == nil then found = nil end
            end
            local ok = found ~= nil
            LibState[i] = ok
            LibFile[i] = found or t.file
            if ok then okN = okN + 1 end
            lines[#lines + 1] = ('  %s %s  (%s)'):format(ok and '[있음]' or '[없음]', tostring(found or t.file), tostring(t.title or ''))
            if found and found:find('[^%w%._%-]') then
                lines[#lines + 1] = '      ^3↑ 파일 이름에 띄어쓰기 · 특수문자가 있어요. 게임(휴대폰 화면)에서는 못 불러올 수 있으니 영어 소문자 · 숫자 · _ 로 바꿔 주세요 (예: ' .. squash(found) .. '.mp3)^7'
            end
        end
    end
    if #lines > 0 then
        print(('[bnd_phone] 선누도 음악 %d곡 중 %d곡 파일 있음 · 폴더: resources/[custom]/%s/html/music'):format(total, okN, res))
        for _, l in ipairs(lines) do print(l) end
        if okN < total then print('[bnd_phone] [없음] 곡은 위 이름 그대로 html/music 폴더에 넣고 ensure ' .. res .. ' 해 주세요. (윈도우에서 .mp3.mp3 가 되지 않았는지 확인)') end
    end
end
-- 폴더에 넣기만 한 곡: 파일 이름이 곡 이름 ('가수 - 제목.mp3' 면 나눠서)
local function scanExtras()
    LibScanAt = GetGameTimer()
    local used = {}
    for i, t in ipairs(Config.Music.Library or {}) do
        if type(t) == 'table' then
            if LibFile[i] then used[LibFile[i]:lower()] = true end
            if t.file then used[tostring(t.file):lower()] = true end
        end
    end
    local out = {}
    for _, f in ipairs(musicFolder()) do
        if not used[f:lower()] and LoadResourceFile(GetCurrentResourceName(), 'html/music/' .. f) ~= nil then
            local name = f:gsub('%.%w+$', ''):gsub('_', ' ')
            local artist, title = name:match('^(.-)%s+%-%s+(.+)$')
            out[#out + 1] = { title = title or name, artist = artist or '', file = f, bad = f:find('[^%w%._%-]') ~= nil }
        end
    end
    table.sort(out, function(a, b) return a.file:lower() < b.file:lower() end)
    LibExtra = out
    print('[bnd_phone] 선포티파이: ' .. MusicScanNote)
    if #out > 0 then
        print(('[bnd_phone] 선포티파이: config 에 없는 곡 %d개를 폴더에서 찾아 목록에 넣었어요.'):format(#out))
        for _, e in ipairs(out) do print(('  [자동] %s%s'):format(e.file, e.bad and '   ^3← 띄어쓰기 · 특수문자: 영어 소문자 · 숫자 · _ 로 이름을 바꿔야 재생돼요^7' or '')) end
    end
end
CreateThread(function() Wait(4000) checkLibrary() scanExtras() end)

-- 관리자: 음악 폴더 다시 읽기 (새 곡을 넣었을 때 · 결과는 채팅 · 서버 콘솔)
--   ※ 새 파일은 ensure bnd_phone 을 한 번 해야 게임에서 재생돼요 (FiveM 이 모드를 켤 때 파일을 묶어요)
if QBCore.Commands then QBCore.Commands.Add('musicscan', '선포티파이 음악 폴더 다시 읽기 (관리자)', {}, false, function(src)
    checkLibrary()
    scanExtras()
    local names = {}
    for _, e in ipairs(LibExtra) do names[#names + 1] = e.file end
    TriggerClientEvent('QBCore:Notify', src, MusicScanNote .. (#names > 0 and (' · 자동 추가: ' .. table.concat(names, ', ')) or ' · 자동 추가된 곡 없음'), 'primary', 12000)
end, 'admin') end   -- 게임 안 설정(F9)으로 바뀐 이름까지 반영된 뒤에 확인

H['music.lib'] = function()
    local list = {}
    for i, t in ipairs(Config.Music.Library or {}) do
        if type(t) == 'table' and t.file then list[#list + 1] = { title = t.title, artist = t.artist, file = LibFile[i] or t.file, ok = LibState[i] ~= false, bad = (LibFile[i] or t.file):find('[^%w%._%-/]') ~= nil } end
    end
    if GetGameTimer() - LibScanAt > 60000 then scanExtras() end   -- 1분마다 폴더 다시 보기
    for _, e in ipairs(LibExtra) do list[#list + 1] = { title = e.title, artist = e.artist, file = e.file, ok = true, bad = e.bad } end
    return { ok = true, list = list }
end

-- 📢 주변에 틀기: 트는 사람 → 서버 → 모두 (각자 거리에 따라 소리 크기를 정해요)
local Speakers, SpeakerAt = {}, {}

local function libUrl(u)
    if type(u) ~= 'string' then return nil end
    local plain = u:gsub('%%(%x%x)', function(h) return string.char(tonumber(h, 16)) end)
    for i, t in ipairs(Config.Music.Library or {}) do
        if type(t) == 'table' and t.file and (('music/' .. t.file) == plain or ('music/' .. (LibFile[i] or '')) == plain) then return u end
    end
    for _, e in ipairs(LibExtra) do if ('music/' .. e.file) == plain then return u end end
end

local function speakerOut(s)
    return { url = s.url, title = s.title, name = s.name, elapsed = s.pos + (GetGameTimer() - s.startMs) / 1000, vol = s.vol }
end

RegisterNetEvent('bnd_phone:server:speaker', function(d)
    local src = source
    local t = GetGameTimer()
    if SpeakerAt[src] and t - SpeakerAt[src] < 300 then return end
    SpeakerAt[src] = t
    local url = type(d) == 'table' and Config.Music.Speaker ~= false and (libUrl(d.url) or goodUrl(d.url) or (UploadName and UploadName(d.url) and d.url)) or nil
    if not url then
        if Speakers[src] then
            Speakers[src] = nil
            TriggerClientEvent('bnd_phone:client:speaker', -1, src, nil)
        end
        return
    end
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    local pos = tonumber(d.pos) or 0
    if pos ~= pos or pos < 0 or pos > 36000 then pos = 0 end
    local vol = tonumber(d.vol) or 0.85
    if vol ~= vol then vol = 0.85 end
    Speakers[src] = { url = url, title = text(d.title, 40) or '음악', name = charName(P), pos = pos, startMs = t, vol = math.max(0, math.min(1, vol)) }
    TriggerClientEvent('bnd_phone:client:speaker', -1, src, speakerOut(Speakers[src]))
end)

-- 트는 사람이 소리를 줄이고 키우면 → 듣는 사람 소리도 같이 (곡은 끊지 않고 크기만)
local SpkVolAt = {}
RegisterNetEvent('bnd_phone:server:speakerVol', function(v)
    local src = source
    local s = Speakers[src]
    if not s then return end
    local t = GetGameTimer()
    if SpkVolAt[src] and t - SpkVolAt[src] < 150 then return end
    SpkVolAt[src] = t
    v = tonumber(v)
    if not v or v ~= v then return end
    s.vol = math.max(0, math.min(1, v))
    TriggerClientEvent('bnd_phone:client:speakerVol', -1, src, s.vol)
end)

-- 새로 들어온 사람에게 지금 틀고 있는 곡들 알려 주기
RegisterNetEvent('bnd_phone:server:speakerSync', function()
    local src = source
    for id, s in pairs(Speakers) do TriggerClientEvent('bnd_phone:client:speaker', src, id, speakerOut(s)) end
end)

AddEventHandler('playerDropped', function()
    local src = source
    SpeakerAt[src] = nil
    if Speakers[src] then
        Speakers[src] = nil
        TriggerClientEvent('bnd_phone:client:speaker', -1, src, nil)
    end
end)

------------------------------------------------------------------ 지하철 (bnd_metro)
local function metro(fn, ...)
    if GetResourceState('bnd_metro') ~= 'started' then return fail('지하철 모드(bnd_metro)가 켜져 있지 않아요.') end
    local args = { ... }
    local ok, res = pcall(function() return exports['bnd_metro'][fn](exports['bnd_metro'], table.unpack(args)) end)
    if not ok or type(res) ~= 'table' then return fail('지하철 정보를 불러오지 못했어요.') end
    return res
end
H['metro.stations'] = function() return metro('Stations') end
-- 홈 위젯: 나와 가장 가까운 역 · 다음 열차
H['metro.near'] = function(src)
    local st = metro('Stations')
    if not st.ok or type(st.stations) ~= 'table' then return st end
    local c, best, bd = GetEntityCoords(GetPlayerPed(src)), nil, math.huge
    for _, s in ipairs(st.stations) do
        local d = (c.x - (tonumber(s.x) or 0)) ^ 2 + (c.y - (tonumber(s.y) or 0)) ^ 2
        if d < bd then best, bd = s, d end
    end
    if not best then return fail('역이 없어요.') end
    local a = metro('Arrivals', best.name)
    if not a.ok then return a end
    return { ok = true, name = best.name, upLabel = st.upLabel, downLabel = st.downLabel, up = a.upStop and a.up or nil, down = a.downStop and a.down or nil }
end

------------------------------------------------------------------ 자전거 (bnd_bike, 따릉이식)
local function bikeApi(fn, ...)
    if GetResourceState('bnd_bike') ~= 'started' then return fail('자전거 모드(bnd_bike)가 켜져 있지 않아요.') end
    local args = { ... }
    local ok, res = pcall(function() return exports['bnd_bike'][fn](exports['bnd_bike'], table.unpack(args)) end)
    if not ok or type(res) ~= 'table' then return fail('자전거 정보를 불러오지 못했어요.') end
    return res
end
H['bike.status'] = function(src) return bikeApi('PhoneStatus', src) end
H['bike.rent'] = function(src, _, d) return bikeApi('PhoneRent', src, tonumber(d.idx) or 0) end
H['bike.lost'] = function(src) return bikeApi('PhoneLost', src) end

------------------------------------------------------------------ 끼임 탈출
local Unstuck = {}   -- [citizenid] = 마지막으로 쓴 시각
H['unstuck.check'] = function(_, P)
    local md = P.PlayerData.metadata or {}
    if md.isdead or md.inlaststand then return fail('기절한 상태에서는 쓸 수 없어요.') end
    if md.ishandcuffed then return fail('수갑을 찬 상태에서는 쓸 수 없어요.') end
    local cid = P.PlayerData.citizenid
    local left = (Unstuck[cid] or 0) + (Config.UnstuckCooldown or 180) - now()
    if left > 0 then return fail(('%d초 뒤에 다시 쓸 수 있어요.'):format(left)) end
    Unstuck[cid] = now()
    return { ok = true, wait = Config.UnstuckWait or 3 }
end
H['metro.arrivals'] = function(_, _, d) return metro('Arrivals', tostring(d.name or '')) end

H['rec.delete'] = function(src, P, d)
    MySQL.update.await('DELETE FROM bnd_phone_recordings WHERE id = ? AND citizenid = ?', { tonumber(d.id) or 0, P.PlayerData.citizenid })
    return H['rec.list'](src, P)
end

--------------------------------------------------------------------------------
-- 휴대폰 화면 요청 받기 (모든 앱이 이 한 통로로 들어와요)
--------------------------------------------------------------------------------
local function runRpc(src, cb, name, data)
    if not Ready then return cb(fail('휴대폰 준비 중이에요. 잠시 후 다시 해 주세요.')) end
    local fn = type(name) == 'string' and H[name]
    local P = QBCore.Functions.GetPlayer(src)
    if not fn or not P then return cb(fail('잘못된 요청이에요.')) end
    if (Busy[src] or 0) >= 4 then return cb(fail('처리 중이에요. 잠시만요.')) end
    Busy[src] = (Busy[src] or 0) + 1
    local ok, res = pcall(fn, src, P, type(data) == 'table' and data or {})
    Busy[src] = math.max(0, (Busy[src] or 1) - 1)
    if not ok then
        print(('^1[bnd_phone] %s 처리 중 오류: %s^7'):format(name, tostring(res)))
        return cb(fail('오류가 났어요. 잠시 후 다시 해 주세요.'))
    end
    cb(res or { ok = true })
end

QBCore.Functions.CreateCallback('bnd_phone:server:rpc', runRpc)

-- 번호 붙은 요청 (여러 요청을 동시에 보내도 답이 섞이지 않아요)
RegisterNetEvent('bnd_phone:server:rpcReq', function(id, name, data)
    local src = source
    if type(id) ~= 'number' and not (type(id) == 'string' and #id <= 24) then return end
    runRpc(src, function(res) TriggerClientEvent('bnd_phone:client:rpcRes', src, id, res) end, name, data)
end)

-- 카메라 업로드 설정 (키는 사진을 찍는 사람 컴퓨터에서 써야 해서 보내 줘요)
QBCore.Functions.CreateCallback('bnd_phone:server:camera', function(_, cb)
    local c = Config.Camera
    if c.Provider == 'fivemanage' and c.FivemanageKey ~= '' then
        return cb({ url = 'https://api.fivemanage.com/api/image', field = 'image', headers = { Authorization = c.FivemanageKey }, kind = 'fivemanage',
            image = { url = 'https://api.fivemanage.com/api/image', field = 'image', headers = { Authorization = c.FivemanageKey } },
            -- 동영상은 예전 /api/video 가 안 받아서 새 파일 업로드(v3)로 올려요 (응답 data.url)
            -- 브라우저(휴대폰 화면)에서 올릴 땐 키를 주소에 붙이는 방식을 써요 (문서 권장)
            video = { url = 'https://api.fivemanage.com/api/v3/file?apiKey=' .. c.FivemanageKey, field = 'file', headers = {} } })
    elseif c.Provider == 'discord' and c.DiscordWebhook ~= '' then
        local hook = c.DiscordWebhook .. (c.DiscordWebhook:find('?', 1, true) and '&' or '?') .. 'wait=true'
        return cb({ url = c.DiscordWebhook, field = 'files[]', headers = {}, kind = 'discord',
            image = { url = hook, field = 'files[]', headers = {} },
            video = { url = hook, field = 'files[]', headers = {} } })
    end
    cb(nil)
end)

AddEventHandler('playerDropped', function()
    local src = source
    Busy[src] = nil
    if InCall[src] then endCall(InCall[src], '상대 연결이 끊겼어요.') end
    dropExtra(src, true)
    for _, r in pairs(Requests) do
        if r.src == src and (r.status == 'pending' or r.status == 'assigned') then
            finishRequest(r, 'cancelled', '호출한 사람이 나가서 호출이 취소됐어요.')
        elseif r.worker == src and r.status == 'assigned' then
            r.status, r.worker, r.workerNum = 'pending', nil, nil
            push(r.src, 'svcUpdate', { request = publicRequest(r), text = '담당 직원 연결이 끊겨서 다시 배정 중이에요.' })
        end
    end
end)

--------------------------------------------------------------------------------
-- QBCore 기본 휴대폰(qb-phone) 메일을 쓰는 모드들과 호환 (은행, 차량 판매점 등)
-- 메일은 보낸 곳 이름으로 문자함에 들어가요. 답장은 안 돼요.
--------------------------------------------------------------------------------
local function mailToSms(cid, mail)
    if type(mail) ~= 'table' then return end
    local from = trim(mail.sender ~= nil and mail.sender or '알림')
    if ulen(from) <= 0 or ulen(from) > 20 then from = '알림' end
    local body = trim((mail.subject and (mail.subject .. '\n') or '') .. tostring(mail.message or ''))
    body = body:gsub('<br%s*/?>', '\n'):gsub('<[^>]+>', '')
    if ulen(body) <= 0 then return end
    if ulen(body) > 900 then body = body:sub(1, 900) end
    local num = phoneByCid(cid)
    if num == '' then return end
    deliverSms(from, num, body)
end

RegisterNetEvent('qb-phone:server:sendNewMail', function(mail)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if P then mailToSms(P.PlayerData.citizenid, mail) end
end)

AddEventHandler('qb-phone:server:sendNewMailToOffline', function(cid, mail)
    if type(cid) == 'string' then mailToSms(cid, mail) end
end)

-- 다른 모드에서 문자 보내기: exports['bnd_phone']:SendMessage('은행', '01012345678', '내용')
exports('SendMessage', function(from, toNumber, body)
    from, toNumber, body = trim(from), digits(toNumber), trim(body)
    if from == '' or toNumber == '' or body == '' then return false end
    deliverSms(from, toNumber, body)
    return true
end)

-- ============================================================
-- 사업체 앱 (bnd_business 연동)
-- ============================================================
-- 배달 주문 (사업체 앱 · 소속이 아닌 사람 · bnd_cook 연동)
local function cookDown() return GetResourceState('bnd_cook') ~= 'started' end
H['deliv.list'] = function(src, P)
    if cookDown() then return { ok = false, error = '요리 모드가 꺼져 있어요.' } end
    return exports.bnd_cook:DeliveryList(src)
end
H['deliv.menu'] = function(src, P, d)
    if cookDown() then return { ok = false, error = '요리 모드가 꺼져 있어요.' } end
    return exports.bnd_cook:DeliveryMenu(src, tonumber(d.ri))
end
H['deliv.order'] = function(src, P, d)
    if cookDown() then return { ok = false, error = '요리 모드가 꺼져 있어요.' } end
    return exports.bnd_cook:DeliveryOrder(src, tonumber(d.ri), d.items)
end
H['deliv.cancel'] = function(src, P, d)
    if cookDown() then return { ok = false, error = '요리 모드가 꺼져 있어요.' } end
    return exports.bnd_cook:DeliveryCancel(src, tonumber(d.id))
end

-- 사업체 정보 조회
H['biz.info'] = function(src, P)
    local cid = P.PlayerData.citizenid
    -- 이제 사업체는 그룹 MDT (bnd_group) 로 관리해요. 예전 화면이 부르면 기본 정보만 돌려줘요
    local bizId = P.PlayerData.metadata and P.PlayerData.metadata.business
    local okI, info = pcall(function() return bizId and exports['bnd_group']:BusinessInfo(bizId) end)
    local res = (okI and info) and { ok = true, business = { id = bizId, label = info.label, count = info.count, balance = info.balance } } or { ok = false, error = '다니는 사업체가 없어요.' }
    if not res.ok then
        return { ok = false, error = res.error or '사업체 정보를 불러오지 못했어요.' }
    end
    return res
end

-- 멤버 초대 (사업체 앱에서 서버 ID 입력)
H['biz.invite'] = function(src, P, data)
    local targetServerId = tonumber(data.serverId)
    local bizId = P.PlayerData.metadata and P.PlayerData.metadata.business
    if not bizId then
        return { ok = false, error = '사업체 소속이 아니에요.' }
    end
    if not targetServerId then
        return { ok = false, error = '서버 ID를 입력해 주세요.' }
    end
    local ok, res = pcall(function()
        return { ok = false, error = '직원 고용은 [사업체] 앱 → 인사에서 해요.' }
    end)
    if not ok then
        print(('^1[bnd_phone] biz.invite 오류: %s^7'):format(tostring(res)))
        return { ok = false, error = '서버 오류가 발생했습니다.' }
    end
    return res
end

-- 멤버 해고
H['biz.kick'] = function(src, P, data)
    local bizId = P.PlayerData.metadata and P.PlayerData.metadata.business
    local citizenId = data.citizenid
    if not bizId then
        return { ok = false, error = '사업체 소속이 아니에요.' }
    end
    local ok, res = pcall(function()
        return { ok = false, error = '해고는 [사업체] 앱 → 인사에서 해요.' }
    end)
    if not ok then
        print(('^1[bnd_phone] biz.kick 오류: %s^7'):format(tostring(res)))
        return { ok = false, error = '서버 오류가 발생했습니다.' }
    end
    return res
end