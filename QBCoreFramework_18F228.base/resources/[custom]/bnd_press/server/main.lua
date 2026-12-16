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

local Ready = false      -- 기사 저장 테이블 준비가 끝났는지
local Busy = {}          -- [기사 번호] = true : 두 사람이 같은 기사를 동시에 처리하지 못하게
local PendingPay = {}    -- [citizenid] = 접속하지 않아서 아직 못 받은 원고료

--------------------------------------------------------------------------------
-- 도우미
--------------------------------------------------------------------------------
local function notify(src, msg, nType, length)
    msg = commas(msg)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', length or 6000)
end

local function charName(P)
    if not P then return '알 수 없음' end
    local ci = P.PlayerData.charinfo or {}
    local name = (ci.lastname or '') .. (ci.firstname or '')
    if name == '' then name = GetPlayerName(P.PlayerData.source) or '알 수 없음' end
    return name
end

local function trim(s)
    if type(s) ~= 'string' and type(s) ~= 'number' then return '' end
    return (tostring(s):gsub('^%s+', ''):gsub('%s+$', ''))
end

local function ulen(s)
    return utf8.len(s) or -1 -- 깨진 글자가 섞이면 -1
end


-- 방송국 MDT 본문 서식은 허용된 태그/스타일만 저장해요.
local function cleanStyle(style)
    if type(style) ~= 'string' then return '' end
    local out = {}
    for k, v in style:gmatch('([%w%-]+)%s*:%s*([^;]+)') do
        k = k:lower():gsub('%s+', '')
        v = v:gsub('^%s+', ''):gsub('%s+$', '')
        if k == 'font-weight' and v == 'bold' then
            out[#out+1] = 'font-weight:700'
        elseif k == 'font-weight' and v == 'normal' then
            out[#out+1] = 'font-weight:400'
        elseif k == 'font-weight' and v:match('^%d+$') and tonumber(v) >= 300 and tonumber(v) <= 900 then
            out[#out+1] = ('font-weight:%d'):format(tonumber(v))
        elseif k == 'font-style' and (v == 'italic' or v == 'normal') then
            out[#out+1] = 'font-style:' .. v
        elseif k == 'text-decoration' and (v == 'underline' or v == 'line-through' or v == 'none') then
            out[#out+1] = 'text-decoration:' .. v
        elseif k == 'font-size' and v:match('^%d+px$') then
            local n = tonumber(v:match('^(%d+)'))
            if n and n >= 10 and n <= 40 then out[#out+1] = ('font-size:%dpx'):format(n) end
        elseif k == 'text-align' and (v == 'left' or v == 'center' or v == 'right' or v == 'justify') then
            out[#out+1] = 'text-align:' .. v
        elseif k == 'color' and v:match('^#%x%x%x%x%x%x$') then
            out[#out+1] = 'color:' .. v:lower()
        end
    end
    return table.concat(out, ';')
end

local function sanitizeRichText(html)
    html = tostring(html or '')
    html = html:gsub('<(.-)>', function(tag)
        local lower = tag:lower():gsub('^%s+', ''):gsub('%s+$', '')
        if lower == 'br' or lower == 'br/' then return '<br>' end
        local close = lower:match('^/%s*([%w]+)')
        if close then
            if close == 'b' or close == 'strong' or close == 'i' or close == 'em' or close == 'u' or close == 's' or close == 'p' or close == 'div' or close == 'ul' or close == 'ol' or close == 'li' or close == 'span' then
                return '</' .. close .. '>'
            end
            return ''
        end
        local name = lower:match('^([%w]+)%s+')
        if name == 'span' or name == 'p' or name == 'div' then   -- 글씨 꾸미기 (크기 · 색 · 정렬 등) 는 style 로
            local style = lower:match('^%w+%s+style%s*=%s*["\'](.-)["\']%s*$')
            local st = cleanStyle(style)
            return st ~= '' and ('<%s style="%s">'):format(name, st) or ('<' .. name .. '>')
        end
        if lower == 'b' or lower == 'strong' or lower == 'i' or lower == 'em' or lower == 'u' or lower == 's' or lower == 'p' or lower == 'div' or lower == 'ul' or lower == 'ol' or lower == 'li' or lower == 'span' then
            return '<' .. lower .. '>'
        end
        return ''
    end)
    return html
end

local function richPlainText(html)
    html = tostring(html or '')
    html = html:gsub('<br%s*/?>', '\n')
    html = html:gsub('</%s*(p|div|li)%s*>', '\n')
    html = html:gsub('<[^>]->', '')
    html = html:gsub('&nbsp;', ' ')
    html = html:gsub('&lt;', '<'):gsub('&gt;', '>'):gsub('&quot;', '"'):gsub('&#39;', "'"):gsub('&amp;', '&')
    return html
end

local function utf8take(s, n)
    if n <= 0 then return '' end
    local ok, pos = pcall(utf8.offset, s, n + 1)
    if ok and pos then return s:sub(1, pos - 1) end
    return s
end

local function isReporter(P)
    local job = P and P.PlayerData.job
    return job ~= nil and job.name == Config.Job
end

local function hasAdmin(src)
    if IsPlayerAceAllowed(src, 'command') then return true end
    for _, perm in ipairs({ 'god', 'admin' }) do
        local ok, allowed = pcall(QBCore.Functions.HasPermission, src, perm)
        if ok and allowed then return true end
    end
    return false
end

local function isEditor(src, P)
    if isReporter(P) then
        local grade = P.PlayerData.job.grade or {}
        if grade.isboss or (tonumber(grade.level) or 0) >= Config.EditorGrade then return true end
    end
    return Config.AdminCanApprove == true and hasAdmin(src)
end

local function fail(msg)
    return { ok = false, error = msg }
end

--------------------------------------------------------------------------------
-- 언더그라운드(평판 · 갱단) 연결
--------------------------------------------------------------------------------
local function ugRunning()
    return GetResourceState('bnd_underground') == 'started'
end

local function ug(fn)
    if not ugRunning() then return nil end
    local ok, res = pcall(fn)
    if not ok then
        print(('^3[bnd_press] bnd_underground 기능을 부르지 못했어요: %s^7'):format(tostring(res)))
        return nil
    end
    return res
end

local function rankName(value, repCfg)
    if type(value) ~= 'number' or type(repCfg) ~= 'table' or type(repCfg.ranks) ~= 'table' then return nil end
    for _, r in ipairs(repCfg.ranks) do
        if value >= r.min and value <= r.max then return r.name end
    end
    return nil
end

--------------------------------------------------------------------------------
-- 기사 저장 테이블 (처음 켤 때 자동으로 만들어요)
--------------------------------------------------------------------------------
CreateThread(function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `bnd_press_articles` (
            `id` INT NOT NULL AUTO_INCREMENT,
            `status` VARCHAR(16) NOT NULL DEFAULT 'pending',
            `kind` VARCHAR(16) NOT NULL DEFAULT 'normal',
            `title` VARCHAR(100) NOT NULL,
            `content` TEXT NOT NULL,
            `image` VARCHAR(400) NOT NULL DEFAULT '',
            `author_cid` VARCHAR(64) NOT NULL,
            `author_name` VARCHAR(100) NOT NULL DEFAULT '',
            `subject_cid` VARCHAR(64) NOT NULL DEFAULT '',
            `subject_name` VARCHAR(100) NOT NULL DEFAULT '',
            `gang_app` INT NOT NULL DEFAULT 0,
            `gang_label` VARCHAR(100) NOT NULL DEFAULT '',
            `scale` VARCHAR(16) NOT NULL DEFAULT '',
            `tone` VARCHAR(16) NOT NULL DEFAULT '',
            `rep_change` INT NOT NULL DEFAULT 0,
            `reviewer_name` VARCHAR(100) NOT NULL DEFAULT '',
            `reject_reason` VARCHAR(300) NOT NULL DEFAULT '',
            `created_at` INT NOT NULL DEFAULT 0,
            `published_at` INT NOT NULL DEFAULT 0,
            PRIMARY KEY (`id`),
            KEY `status_pub` (`status`, `published_at`),
            KEY `subject` (`subject_cid`),
            KEY `author` (`author_cid`)
        ) DEFAULT CHARSET=utf8mb4
    ]])
    Ready = true
    print('^2[bnd_press] 기사 저장 공간 준비 완료^7')
end)

--------------------------------------------------------------------------------
-- 기자 직업 등급 (QBCore 기본 기자 직업은 등급이 하나뿐이라 편집국장 등급을 만들어 줘요)
--------------------------------------------------------------------------------
local function setupJob()
    if not Config.SetupJob then return end
    local ok, res = pcall(function() return exports['qb-core']:UpdateJob(Config.Job, Config.JobSetup) end)
    if ok and res == true then
        print(('^2[bnd_press] %s 직업 등급 설정 완료 (%d등급 이상 = 편집국장)^7'):format(Config.Job, Config.EditorGrade))
        return
    end
    local ok2, res2 = pcall(function() return exports['qb-core']:AddJob(Config.Job, Config.JobSetup) end)
    if ok2 and res2 == true then
        print(('^2[bnd_press] %s 직업 추가 완료 (%d등급 이상 = 편집국장)^7'):format(Config.Job, Config.EditorGrade))
        return
    end
    print('^3[bnd_press] 기자 직업 등급을 자동으로 바꾸지 못했어요. (qb-core가 오래된 버전일 수 있어요)^7')
    print('^3[bnd_press] README 8번대로 jobs.lua 를 직접 고치거나, 그 전까지는 서버 관리자가 데스크에서 승인할 수 있어요.^7')
end

CreateThread(setupJob)

AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= 'qb-core' then return end
    SetTimeout(2000, function()
        QBCore = exports['qb-core']:GetCoreObject()
        setupJob()
    end)
end)

--------------------------------------------------------------------------------
-- 원고료 (접속해 있지 않으면 다음 접속 때 입금)
--------------------------------------------------------------------------------
do
    local raw = GetResourceKvpString('pendingpay')
    if raw and raw ~= '' then
        local ok, data = pcall(json.decode, raw)
        if ok and type(data) == 'table' then PendingPay = data end
    end
end

local function savePay()
    SetResourceKvp('pendingpay', json.encode(PendingPay))
end

local function payAuthor(citizenid, amount, title)
    if not amount or amount <= 0 then return end
    local P = QBCore.Functions.GetPlayerByCitizenId(citizenid)
    if P then
        P.Functions.AddMoney('bank', amount, 'bnd-press-article')
        notify(P.PlayerData.source, ('기사 "%s" 원고료 %d원이 입금됐어요.'):format(title, amount), 'success', 8000)
    else
        PendingPay[citizenid] = (PendingPay[citizenid] or 0) + amount
        savePay()
    end
end

AddEventHandler('QBCore:Server:PlayerLoaded', function(Player)
    local cid = Player and Player.PlayerData and Player.PlayerData.citizenid
    local amount = cid and PendingPay[cid]
    if not amount or amount <= 0 then return end
    PendingPay[cid] = nil
    savePay()
    Player.Functions.AddMoney('bank', amount, 'bnd-press-article')
    local src = Player.PlayerData.source
    SetTimeout(8000, function()
        notify(src, ('접속하지 않은 사이에 발행된 기사의 원고료 %d원이 입금됐어요.'):format(amount), 'success', 8000)
    end)
end)

--------------------------------------------------------------------------------
-- 기사 속 인물 찾기: 플레이어 번호(접속 중) 또는 캐릭터 이름(접속 안 해도 됨)
--------------------------------------------------------------------------------
local function nameFromCharinfo(raw)
    local ok, ci = pcall(json.decode, raw or '{}')
    if not ok or type(ci) ~= 'table' then return nil end
    local name = (ci.lastname or '') .. (ci.firstname or '')
    return name ~= '' and name or nil
end

local function resolveSubject(input)
    input = trim(input)
    if input == '' then return nil end
    local id = tonumber(input)
    if id then
        local P = QBCore.Functions.GetPlayer(id)
        if not P then
            return false, ('%d번 플레이어가 지금 접속해 있지 않아요. 캐릭터 이름으로 적어 주세요.'):format(id)
        end
        return { cid = P.PlayerData.citizenid, name = charName(P) }
    end
    local key = input:gsub('%s+', '')
    local rows = MySQL.query.await([[
        SELECT citizenid, charinfo FROM players
        WHERE REPLACE(CONCAT(IFNULL(JSON_VALUE(charinfo, '$.lastname'), ''), IFNULL(JSON_VALUE(charinfo, '$.firstname'), '')), ' ', '') = ?
           OR REPLACE(CONCAT(IFNULL(JSON_VALUE(charinfo, '$.firstname'), ''), IFNULL(JSON_VALUE(charinfo, '$.lastname'), '')), ' ', '') = ?
        LIMIT 5
    ]], { key, key }) or {}
    if #rows == 0 then
        return false, ('"%s" 이름의 캐릭터를 못 찾았어요. 성과 이름을 붙여 쓰거나 플레이어 번호를 적어 주세요.'):format(input)
    end
    if #rows > 1 then
        return false, ('"%s" 이름이 %d명 있어요. 그 사람의 플레이어 번호로 적어 주세요.'):format(input, #rows)
    end
    return { cid = rows[1].citizenid, name = nameFromCharinfo(rows[1].charinfo) or input }
end

local function validImage(url)
    if url == '' then return true end
    if #url > 400 then return false end
    return url:match("^https://[%w%-%._~:/%?#%[%]@!%$&'%(%)%*%+,;=%%]+$") ~= nil
end

--------------------------------------------------------------------------------
-- 기사 목록 / 내용
--------------------------------------------------------------------------------
local function toClient(row, full)
    local a = {
        id = row.id,
        status = row.status,
        kind = row.kind,
        title = row.title,
        image = row.image,
        author = row.author_name,
        subject = row.subject_name,
        gangLabel = row.gang_label,
        scale = row.scale,
        reviewer = row.reviewer_name,
        createdAt = row.created_at,
        publishedAt = row.published_at,
    }
    if full then
        a.content = sanitizeRichText(row.content)
    else
        a.excerpt = row.excerpt
    end
    return a
end

local function listPublished()
    local limit = math.max(1, math.floor(tonumber(Config.ListLimit) or 40))
    local rows = MySQL.query.await(([[
        SELECT id, status, kind, title, content, image, author_name, subject_name,
               gang_label, scale, reviewer_name, created_at, published_at
        FROM bnd_press_articles
        WHERE status = 'published'
        ORDER BY published_at DESC, id DESC
        LIMIT %d
    ]]):format(limit)) or {}
    local list = {}
    for i, row in ipairs(rows) do
        local plain = richPlainText(row.content or '')
        row.excerpt = utf8take(plain, 140)
        if (utf8.len(plain) or 0) > 140 then row.excerpt = row.excerpt .. '…' end
        list[i] = toClient(row, false)
    end
    return list
end

local function countPending()
    return MySQL.scalar.await("SELECT COUNT(*) FROM bnd_press_articles WHERE status = 'pending'") or 0
end

local function onCooldown(citizenid)
    if (Config.SubjectCooldownHours or 0) <= 0 or citizenid == '' then return false end
    local last = MySQL.scalar.await([[
        SELECT MAX(published_at) FROM bnd_press_articles
        WHERE subject_cid = ? AND status IN ('published', 'removed') AND rep_change <> 0
    ]], { citizenid })
    return type(last) == 'number' and (os.time() - last) < Config.SubjectCooldownHours * 3600
end

local function notifyEditors(msg)
    for src, P in pairs(QBCore.Functions.GetQBPlayers()) do
        if isEditor(src, P) then notify(src, msg, 'primary', 9000) end
    end
end

QBCore.Functions.CreateCallback('bnd_press:server:open', function(source, cb)
    local P = QBCore.Functions.GetPlayer(source)
    if not P then return cb(nil) end
    if not Ready then return cb({ error = '신문을 준비하는 중이에요. 잠시 뒤에 다시 열어 주세요.' }) end
    local editor = isEditor(source, P)
    cb({
        paper = Config.PaperName,
        command = Config.Command,
        me = charName(P),
        role = { reporter = isReporter(P), editor = editor },
        limits = { title = Config.TitleMax, contentMin = Config.ContentMin, content = Config.ContentMax },
        articles = listPublished(),
        pendingCount = editor and countPending() or 0,
    })
end)

QBCore.Functions.CreateCallback('bnd_press:server:list', function(source, cb)
    local P = QBCore.Functions.GetPlayer(source)
    if not P or not Ready then return cb(fail('잠시 뒤에 다시 해 주세요.')) end
    cb({ ok = true, articles = listPublished(), pendingCount = isEditor(source, P) and countPending() or 0 })
end)

QBCore.Functions.CreateCallback('bnd_press:server:article', function(source, cb, data)
    local P = QBCore.Functions.GetPlayer(source)
    local id = tonumber(type(data) == 'table' and data.id or nil)
    if not P or not id or not Ready then return cb(fail('기사를 불러오지 못했어요.')) end
    local row = MySQL.single.await('SELECT * FROM bnd_press_articles WHERE id = ?', { id })
    if not row then return cb(fail('없는 기사예요.')) end
    local editor = isEditor(source, P)
    local mine = row.author_cid == P.PlayerData.citizenid
    if row.status ~= 'published' and not editor and not mine then
        return cb(fail('볼 수 없는 기사예요.'))
    end
    local a = toClient(row, true)
    if editor then
        a.repChange = row.rep_change
        a.tone = row.tone
    end
    a.rejectReason = (mine or editor) and row.reject_reason or ''
    a.canTakedown = editor and row.status == 'published'
    cb({ ok = true, article = a })
end)

--------------------------------------------------------------------------------
-- 기자: 기사 쓰기 / 내 기사 / 검토 취소 / 갱단 창설 신청 목록
--------------------------------------------------------------------------------
SubmitAt = SubmitAt or {}   -- [citizenid] = 마지막으로 기사를 낸 시각
QBCore.Functions.CreateCallback('bnd_press:server:submit', function(source, cb, data)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P or not Ready then return cb(fail('잠시 뒤에 다시 해 주세요.')) end
    if not isReporter(P) then return cb(fail('방송국 기자만 기사를 쓸 수 있어요.')) end
    if type(data) ~= 'table' then return cb(fail('잘못된 요청이에요.')) end

    local title = trim(data.title)
    local content = sanitizeRichText(trim(data.content))
    local plainContent = trim(richPlainText(content))
    local image = trim(data.image)
    local kind = data.kind == 'gang' and 'gang' or 'normal'

    local tl = ulen(title)
    if tl < 2 or tl > Config.TitleMax then
        return cb(fail(('제목은 2~%d글자로 써 주세요.'):format(Config.TitleMax)))
    end
    local cl = ulen(plainContent)
    if cl < Config.ContentMin or cl > Config.ContentMax then
        return cb(fail(('본문은 %d~%d글자로 써 주세요.'):format(Config.ContentMin, Config.ContentMax)))
    end
    if not validImage(image) then
        return cb(fail('사진 주소는 https:// 로 시작하는 인터넷 주소만 넣을 수 있어요.'))
    end

    local cid = P.PlayerData.citizenid
    -- 기사 내기 쿨타임 (개인당) · 회수해도 줄지 않아요
    local cdm = tonumber(Config.SubmitCooldownMinutes) or 0
    if cdm > 0 then
        local lastDb = tonumber(MySQL.scalar.await('SELECT MAX(created_at) FROM bnd_press_articles WHERE author_cid = ?', { cid })) or 0
        local last = math.max(lastDb, SubmitAt[cid] or 0)
        local left = last + cdm * 60 - os.time()
        if left > 0 then
            return cb(fail(('기사는 %d분에 한 번 낼 수 있어요. %d분 %d초 뒤에 다시 내 주세요.'):format(cdm, left // 60, left % 60)))
        end
    end
    local pending = MySQL.scalar.await("SELECT COUNT(*) FROM bnd_press_articles WHERE author_cid = ? AND status = 'pending'", { cid }) or 0
    if pending >= Config.MaxPendingPerAuthor then
        return cb(fail(('검토를 기다리는 기사가 이미 %d개예요. 결과가 나온 뒤에 써 주세요.'):format(pending)))
    end

    local subjectCid, subjectName, gangApp, gangLabel = '', '', 0, ''
    if kind == 'gang' then
        local apps = ug(function() return exports.bnd_underground:GetGangApplications() end)
        if not apps then return cb(fail('언더그라운드 모드가 꺼져 있어서 갱단 창설 기사를 쓸 수 없어요.')) end
        local appId = tonumber(data.gangApp)
        local app = nil
        for _, a in ipairs(apps) do
            if a.id == appId then app = a end
        end
        if not app then return cb(fail('그 갱단 창설 신청이 없어요. 목록을 다시 확인해 주세요.')) end
        local dup = MySQL.scalar.await([[
            SELECT COUNT(*) FROM bnd_press_articles
            WHERE kind = 'gang' AND status = 'pending' AND gang_app = ? AND subject_cid = ? AND gang_label = ?
        ]], { app.id, app.citizenid, app.label }) or 0
        if dup > 0 then return cb(fail('이 신청에 대한 창설 기사가 이미 검토를 기다리고 있어요.')) end
        subjectCid, subjectName, gangApp, gangLabel = app.citizenid, app.applicant, app.id, app.label
    else
        local subject, err = resolveSubject(data.subject)
        if subject == false then return cb(fail(err)) end
        if subject then subjectCid, subjectName = subject.cid, subject.name end
    end

    local authorName = charName(P)
    local id = MySQL.insert.await([[
        INSERT INTO bnd_press_articles
            (status, kind, title, content, image, author_cid, author_name, subject_cid, subject_name, gang_app, gang_label, created_at)
        VALUES ('pending', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ]], { kind, title, content, image, cid, authorName, subjectCid, subjectName, gangApp, gangLabel, os.time() })
    if not id then return cb(fail('기사를 저장하지 못했어요. 서버 콘솔을 확인해 주세요.')) end
    SubmitAt[cid] = os.time()

    notifyEditors(('새 기사 검토 요청 "%s" (기자 %s) · /%s > 데스크'):format(title, authorName, Config.Command))
    cb({ ok = true, id = id, message = '검토 요청을 보냈어요. 편집국장이 발행하면 신문에 실려요.' })
end)

-- 기자 휴대폰 갤러리 (bnd_phone) 의 사진 · 동영상 목록 → 기사에 넣을 때 골라요
QBCore.Functions.CreateCallback('bnd_press:server:gallery', function(source, cb)
    local P = QBCore.Functions.GetPlayer(source)
    if not P then return cb(fail('잠시 뒤에 다시 해 주세요.')) end
    local ok, rows = pcall(function()
        return MySQL.query.await('SELECT url FROM bnd_phone_gallery WHERE citizenid = ? ORDER BY id DESC LIMIT 60', { P.PlayerData.citizenid })
    end)
    if not ok then return cb(fail('휴대폰 갤러리를 찾지 못했어요.')) end
    local list = {}
    for _, r in ipairs(rows or {}) do list[#list + 1] = r.url end
    cb({ ok = true, list = list })
end)

QBCore.Functions.CreateCallback('bnd_press:server:mine', function(source, cb)
    local P = QBCore.Functions.GetPlayer(source)
    if not P or not Ready then return cb(fail('잠시 뒤에 다시 해 주세요.')) end
    local rows = MySQL.query.await([[
        SELECT id, status, kind, title, scale, reject_reason, created_at, published_at, subject_name, gang_label
        FROM bnd_press_articles WHERE author_cid = ? ORDER BY id DESC LIMIT 30
    ]], { P.PlayerData.citizenid }) or {}
    local list = {}
    for i, row in ipairs(rows) do
        list[i] = {
            id = row.id, status = row.status, kind = row.kind, title = row.title, scale = row.scale,
            rejectReason = row.reject_reason, createdAt = row.created_at, publishedAt = row.published_at,
            subject = row.subject_name, gangLabel = row.gang_label,
        }
    end
    cb({ ok = true, articles = list })
end)

QBCore.Functions.CreateCallback('bnd_press:server:withdraw', function(source, cb, data)
    local P = QBCore.Functions.GetPlayer(source)
    local id = tonumber(type(data) == 'table' and data.id or nil)
    if not P or not id or not Ready then return cb(fail('잘못된 요청이에요.')) end
    if Busy[id] then return cb(fail('편집국장이 지금 이 기사를 처리하고 있어요.')) end
    local n = MySQL.update.await("DELETE FROM bnd_press_articles WHERE id = ? AND author_cid = ? AND status = 'pending'", { id, P.PlayerData.citizenid })
    if not n or n < 1 then return cb(fail('취소할 수 없는 기사예요. (이미 처리됐을 수 있어요)')) end
    cb({ ok = true, message = '검토 요청을 취소했어요.' })
end)

QBCore.Functions.CreateCallback('bnd_press:server:gangApps', function(source, cb)
    local P = QBCore.Functions.GetPlayer(source)
    if not P or not isReporter(P) then return cb({ ok = false, available = false, apps = {} }) end
    local apps = ug(function() return exports.bnd_underground:GetGangApplications() end)
    local list = {}
    for i, a in ipairs(apps or {}) do
        list[i] = { id = a.id, label = a.label, applicant = a.applicant, minutesLeft = a.minutesLeft }
    end
    cb({ ok = true, available = apps ~= nil, apps = list })
end)

--------------------------------------------------------------------------------
-- 편집국장: 데스크 (검토 대기 기사) / 발행 · 반려 / 기사 내리기
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_press:server:pending', function(source, cb)
    local P = QBCore.Functions.GetPlayer(source)
    if not P or not Ready then return cb(fail('잠시 뒤에 다시 해 주세요.')) end
    if not isEditor(source, P) then return cb(fail('편집국장만 데스크를 볼 수 있어요.')) end
    local rows = MySQL.query.await("SELECT * FROM bnd_press_articles WHERE status = 'pending' ORDER BY id ASC LIMIT 50") or {}
    local repCfg = ug(function() return exports.bnd_underground:GetRepConfig() end)
    local myCid = P.PlayerData.citizenid
    local list = {}
    for i, row in ipairs(rows) do
        local a = toClient(row, true)
        a.hasSubject = row.subject_cid ~= ''
        if a.hasSubject then
            a.selfSubject = row.subject_cid == myCid or row.subject_cid == row.author_cid
            a.cooldown = onCooldown(row.subject_cid)
            if repCfg then
                a.subjectRep = ug(function() return exports.bnd_underground:GetRepByCitizenId(row.subject_cid) end)
            end
        end
        list[i] = a
    end
    cb({
        ok = true,
        articles = list,
        rep = repCfg,
        amounts = Config.RepChange,
        pay = Config.Pay,
        cooldownHours = Config.SubjectCooldownHours,
    })
end)

local function decide(src, P, id, data)
    local row = MySQL.single.await('SELECT * FROM bnd_press_articles WHERE id = ?', { id })
    if not row or row.status ~= 'pending' then return fail('이미 처리된 기사예요.') end
    local reviewer = charName(P)

    -- 반려
    if data.action == 'reject' then
        local reason = trim(data.reason)
        local rl = ulen(reason)
        if rl < 2 then return fail('반려 이유를 2글자 이상 적어 주세요.') end
        if rl > 200 then return fail('반려 이유는 200글자까지 쓸 수 있어요.') end
        local n = MySQL.update.await([[
            UPDATE bnd_press_articles SET status = 'rejected', reject_reason = ?, reviewer_name = ?
            WHERE id = ? AND status = 'pending'
        ]], { reason, reviewer, id })
        if not n or n < 1 then return fail('이미 처리된 기사예요.') end
        local Author = QBCore.Functions.GetPlayerByCitizenId(row.author_cid)
        if Author then
            notify(Author.PlayerData.source, ('기사 "%s"이(가) 반려됐어요. 이유: %s'):format(row.title, reason), 'error', 12000)
        end
        return { ok = true, message = '기사를 반려했어요.' }
    end

    if data.action ~= 'publish' then return fail('잘못된 요청이에요.') end
    local scale = data.scale == 'scoop' and 'scoop' or 'normal'
    local tone = (data.tone == 'positive' or data.tone == 'negative') and data.tone or 'neutral'

    -- 평판 변화 계산 (화면 미리보기와 같은 규칙)
    local delta = 0
    if tone ~= 'neutral' then delta = (Config.RepChange[scale] or {})[tone] or 0 end
    local note = nil
    if delta ~= 0 then
        if row.subject_cid == '' then
            delta = 0
        elseif row.subject_cid == P.PlayerData.citizenid or row.subject_cid == row.author_cid then
            delta = 0
            note = '자기 자신에 대한 기사라 평판은 바뀌지 않았어요.'
        elseif onCooldown(row.subject_cid) then
            delta = 0
            note = ('최근 %d시간 안에 기사로 평판이 바뀐 사람이라 이번엔 평판이 바뀌지 않았어요.'):format(Config.SubjectCooldownHours)
        elseif not ugRunning() then
            delta = 0
            note = '언더그라운드 모드(평판)가 꺼져 있어서 평판은 바뀌지 않았어요.'
        end
    end

    -- 갱단 창설 기사는 창설이 먼저 돼야 발행
    if row.kind == 'gang' then
        local r = ug(function()
            return exports.bnd_underground:FoundGangFromArticle(row.gang_app, row.subject_cid, row.gang_label)
        end)
        if not r then return fail('언더그라운드 모드가 꺼져 있어서 갱단을 만들 수 없어요.') end
        if not r.ok then return fail(r.reason or '갱단을 만들 수 없어요.') end
    end

    local n = MySQL.update.await([[
        UPDATE bnd_press_articles
        SET status = 'published', scale = ?, tone = ?, rep_change = ?, reviewer_name = ?, published_at = ?
        WHERE id = ? AND status = 'pending'
    ]], { scale, tone, delta, reviewer, os.time(), id })
    if not n or n < 1 then return fail('이미 처리된 기사예요.') end

    -- 평판 바꾸기 (접속하지 않은 사람도 바뀌어요)
    local repResult = nil
    if delta ~= 0 then
        repResult = ug(function() return exports.bnd_underground:AddRepByCitizenId(row.subject_cid, delta) end)
        if not repResult then
            note = '기사 속 인물의 캐릭터를 못 찾아서 평판은 바뀌지 않았어요.'
            MySQL.update.await('UPDATE bnd_press_articles SET rep_change = 0 WHERE id = ?', { id })
        end
    end

    payAuthor(row.author_cid, Config.Pay[scale] or 0, row.title)

    -- 모두에게 속보
    TriggerClientEvent('bnd_press:client:breaking', -1, {
        id = id, title = row.title, scale = scale, kind = row.kind, paper = Config.PaperName,
    })
    TriggerClientEvent('chat:addMessage', -1, {
        color = { 200, 60, 50 },
        multiline = true,
        args = { ('[%s]'):format(Config.PaperName), ('%s%s  (/%s 로 읽기)'):format(scale == 'scoop' and '[특종] ' or '', row.title, Config.Command) },
    })

    -- 기사 속 인물에게 알림
    local repCfg = repResult and ug(function() return exports.bnd_underground:GetRepConfig() end) or nil
    local diffText = nil
    if repResult then
        local diff = repResult.new - repResult.old
        local rank = rankName(repResult.new, repCfg)
        local word = ug(function() return exports.bnd_underground:RepWord(diff) end) or (math.abs(diff) > 20 and '대폭' or '소폭')
        diffText = diff == 0 and '평판 변화 없음' or ('평판 %s %s'):format(word, diff < 0 and '하락' or '상승')
    end
    if row.subject_cid ~= '' then
        local Subject = QBCore.Functions.GetPlayerByCitizenId(row.subject_cid)
        if Subject then
            local msg = ('당신에 대한 기사 "%s"이(가) %s에 실렸어요.'):format(row.title, Config.PaperName)
            if diffText then msg = msg .. ' ' .. diffText end
            notify(Subject.PlayerData.source, msg, (repResult and repResult.new < repResult.old) and 'error' or 'success', 12000)
        end
    end

    -- 쓴 기자에게 알림 (승인한 사람과 다를 때)
    local Author = QBCore.Functions.GetPlayerByCitizenId(row.author_cid)
    if Author and Author.PlayerData.source ~= src then
        notify(Author.PlayerData.source, ('기사 "%s"이(가) 발행됐어요!'):format(row.title), 'success', 8000)
    end

    local summary = '발행했어요.'
    if diffText then summary = ('%s %s %s'):format(summary, row.subject_name, diffText) end
    if row.kind == 'gang' then summary = ('%s 갱단 "%s" 창설 완료.'):format(summary, row.gang_label) end
    if note then summary = summary .. ' ' .. note end
    print(('^2[bnd_press] 기사 #%d 발행 "%s" (승인 %s, 평판 %+d)^7'):format(id, row.title, reviewer, repResult and (repResult.new - repResult.old) or 0))
    return { ok = true, message = summary }
end

QBCore.Functions.CreateCallback('bnd_press:server:decide', function(source, cb, data)
    local src = source
    local P = QBCore.Functions.GetPlayer(src)
    if not P or not Ready then return cb(fail('잠시 뒤에 다시 해 주세요.')) end
    if not isEditor(src, P) then return cb(fail('편집국장만 기사를 발행하거나 반려할 수 있어요.')) end
    local id = tonumber(type(data) == 'table' and data.id or nil)
    if not id then return cb(fail('잘못된 요청이에요.')) end
    if Busy[id] then return cb(fail('다른 사람이 이 기사를 처리하고 있어요.')) end
    Busy[id] = true
    local ok, res = pcall(decide, src, P, id, data)
    Busy[id] = nil
    if not ok then
        print(('^1[bnd_press] 기사 처리 중 오류: %s^7'):format(tostring(res)))
        return cb(fail('처리 중에 오류가 났어요. 서버 콘솔의 빨간 줄을 확인해 주세요.'))
    end
    cb(res)
end)

QBCore.Functions.CreateCallback('bnd_press:server:takedown', function(source, cb, data)
    local P = QBCore.Functions.GetPlayer(source)
    if not P or not Ready then return cb(fail('잠시 뒤에 다시 해 주세요.')) end
    if not isEditor(source, P) then return cb(fail('편집국장만 기사를 내릴 수 있어요.')) end
    local id = tonumber(type(data) == 'table' and data.id or nil)
    if not id then return cb(fail('잘못된 요청이에요.')) end
    local n = MySQL.update.await("UPDATE bnd_press_articles SET status = 'removed' WHERE id = ? AND status = 'published'", { id })
    if not n or n < 1 then return cb(fail('내릴 수 없는 기사예요.')) end
    print(('^3[bnd_press] 기사 #%d 내림 (%s)^7'):format(id, charName(P)))
    cb({ ok = true, message = '기사를 내렸어요. (이미 바뀐 평판은 그대로예요)' })
end)

--------------------------------------------------------------------------------
-- 방송국 출퇴근 · 취재 차량 서버
--------------------------------------------------------------------------------
local Work = Config.Workplace or {}
local WorkStation = Work.Station or {}
local PressCars = {}     -- [citizenid] = { src, plate, net }

local function pressNotify(src, msg, nType)
    TriggerClientEvent('QBCore:Notify', src, msg, nType or 'primary', 5000)
end

local function pressPlayer(src)
    return QBCore.Functions.GetPlayer(src)
end

local function isPress(P, needDuty)
    local j = P and P.PlayerData and P.PlayerData.job
    if not j or j.name ~= (Work.Job or Config.Job) then return false end
    if needDuty and not j.onduty then return false end
    return true
end

local function pressNear(src, point, range)
    local ped = GetPlayerPed(src)
    if ped == 0 or not point then return false end
    return #(GetEntityCoords(ped) - vector3(point.x, point.y, point.z)) < (range or 8.0)
end

local function pressPlateFor(cid)
    local n = 0
    for i = 1, #cid do n = (n * 31 + cid:byte(i)) % 100000 end
    return ((Work.PlatePrefix or 'NEWS') .. ('%05d'):format(n)):sub(1, 8)
end

local function removePressCar(cid, why)
    local c = PressCars[cid]
    if not c then return end
    PressCars[cid] = nil
    if c.net then
        local e = NetworkGetEntityFromNetworkId(c.net)
        if e and e ~= 0 and DoesEntityExist(e) then DeleteEntity(e) end
    end
    if why and c.src and GetPlayerName(c.src) then
        pressNotify(c.src, why, 'error')
    end
    if c.src then TriggerClientEvent('bnd_press:client:workCar', c.src, nil) end
end

local function cidOfPress(src)
    local P = pressPlayer(src)
    return P and P.PlayerData and P.PlayerData.citizenid
end

RegisterNetEvent('bnd_press:server:duty', function()
    local src = source
    local P = pressPlayer(src)
    if not isPress(P) or not pressNear(src, WorkStation.desk, Work.DeskRange or 8.0) then return end
    local on = not P.PlayerData.job.onduty
    P.Functions.SetJobDuty(on)
    TriggerEvent('QBCore:Server:SetDuty', src, on)
    TriggerClientEvent('QBCore:Client:SetDuty', src, on)
    if not on then
        local cid = P.PlayerData.citizenid
        if PressCars[cid] then removePressCar(cid, '퇴근해서 취재 차량을 방송국에 반납했어요.') end
    end
    pressNotify(src, on and '방송국에 출근했어요. 기자 호출을 받을 수 있어요.' or '퇴근했어요.', on and 'success' or 'primary')
end)

QBCore.Functions.CreateCallback('bnd_press:server:takeWorkCar', function(src, cb, index)
    local P = pressPlayer(src)
    if not isPress(P, true) then return cb(false, '출근한 기자만 취재 차량을 받을 수 있어요.') end
    if not pressNear(src, WorkStation.garage, Work.GarageRange or 12.0) then return cb(false, '방송국 취재 차량 주차장에서만 꺼낼 수 있어요.') end
    local i = tonumber(index) or 1
    local spec = Work.VehicleModels and Work.VehicleModels[i]
    if not spec then return cb(false, '고를 수 있는 취재 차량이 없어요. (config.lua)') end
    local cid = P.PlayerData.citizenid
    if PressCars[cid] then removePressCar(cid) end
    local plate = pressPlateFor(cid)
    PressCars[cid] = { src = src, plate = plate }
    cb(true, plate)
end)

RegisterNetEvent('bnd_press:server:workCarSpawned', function(net)
    local src = source
    local cid = cidOfPress(src)
    local c = cid and PressCars[cid]
    if not c or c.src ~= src or type(net) ~= 'number' then return end
    c.net = net
    CreateThread(function()
        local t = GetGameTimer() + 5000
        local e = NetworkGetEntityFromNetworkId(net)
        while (not e or e == 0 or not DoesEntityExist(e)) and GetGameTimer() < t do
            Wait(100)
            e = NetworkGetEntityFromNetworkId(net)
        end
        if e and e ~= 0 and DoesEntityExist(e) then
            if GetResourceState('qb-vehiclekeys') == 'started' then
                pcall(function() exports['qb-vehiclekeys']:GiveKeys(src, c.plate) end)
            end
            Entity(e).state:set('pressOwner', cid, true)
            Entity(e).state:set('pressPlate', c.plate, true)
        end
    end)
    TriggerClientEvent('bnd_press:client:workCar', src, net)
end)

RegisterNetEvent('bnd_press:server:returnWorkCar', function()
    local src = source
    local cid = cidOfPress(src)
    if cid and PressCars[cid] then
        removePressCar(cid)
        pressNotify(src, '취재 차량을 반납했어요.', 'success')
    end
end)

-- 근무 장비: 출근 중이면 없는 것만 주고, 아니면 (받은 적 있을 때만) 걷어가요
local function itemCount(src, name)
    local ok, n = pcall(function() return exports['qb-inventory']:GetItemCount(src, name) end)
    return ok and tonumber(n) or 0
end
local function pressKit(src, P)
    if GetResourceState('qb-inventory') ~= 'started' then return end
    local items = Work.DutyItems or {}
    if #items == 0 then return end
    local meta = P.PlayerData.metadata or {}
    if isPress(P, true) then
        local given = {}
        for _, it in ipairs(items) do
            local need = (it.amount or 1) - itemCount(src, it.name)
            local def = QBCore.Shared.Items[it.name]
            if need > 0 and def and exports['qb-inventory']:AddItem(src, it.name, need, false, nil, 'bnd_press:duty') then
                given[#given + 1] = def.label
                TriggerClientEvent('qb-inventory:client:ItemBox', src, def, 'add', need)
            end
        end
        if not meta.bnd_press_kit then P.Functions.SetMetaData('bnd_press_kit', true) end
        if #given > 0 then pressNotify(src, '취재 장비를 받았어요: ' .. table.concat(given, ', '), 'success') end
    elseif meta.bnd_press_kit then
        for _, it in ipairs(items) do
            local n = itemCount(src, it.name)
            if n > 0 then exports['qb-inventory']:RemoveItem(src, it.name, n, false, 'bnd_press:offduty') end
        end
        P.Functions.SetMetaData('bnd_press_kit', false)
        TriggerClientEvent('qb-newsjob:client:dropAll', src)   -- 들고 있던 카메라 · 마이크도 손에서 내려놔요
        pressNotify(src, '취재 장비를 반납했어요.', 'primary')
    end
end

local function pressCheck(src)
    local P = pressPlayer(src)
    if not P then return end
    pcall(pressKit, src, P)
    local cid = P.PlayerData.citizenid
    if PressCars[cid] and not isPress(P, Work.VehicleNeedDuty ~= false) then
        removePressCar(cid, '근무가 끝나서 취재 차량을 방송국에 반납했어요.')
    end
end

AddEventHandler('QBCore:Server:SetDuty', function(src)
    SetTimeout(300, function() pressCheck(src) end)
end)
AddEventHandler('QBCore:Server:OnJobUpdate', function(src)
    SetTimeout(300, function() pressCheck(src) end)
end)
AddEventHandler('QBCore:Server:PlayerLoaded', function(P)
    local src = P and P.PlayerData and P.PlayerData.source
    if src then SetTimeout(5000, function() pressCheck(src) end) end   -- 기자는 접속하면 바로 근무 중이라
end)
AddEventHandler('QBCore:Server:OnPlayerUnload', function(src)
    local cid = cidOfPress(src)
    if cid then removePressCar(cid) end
end)
AddEventHandler('playerDropped', function()
    local src = source
    local cid = cidOfPress(src)
    if cid then removePressCar(cid) end
end)

CreateThread(function()
    while true do
        Wait(15000)
        for cid, c in pairs(PressCars) do
            local P = QBCore.Functions.GetPlayer(c.src)
            if not P or P.PlayerData.citizenid ~= cid then
                removePressCar(cid)
            elseif not isPress(P, Work.VehicleNeedDuty ~= false) then
                removePressCar(cid, '근무가 끝나서 취재 차량을 방송국에 반납했어요.')
            elseif c.net then
                local e = NetworkGetEntityFromNetworkId(c.net)
                if not e or e == 0 or not DoesEntityExist(e) then
                    PressCars[cid] = nil
                    TriggerClientEvent('bnd_press:client:workCar', c.src, nil)
                end
            end
        end
    end
end)

--------------------------------------------------------------------------------
-- 관리자: 방송국 자리 저장 /presspoint [desk|garage|spawn]
--------------------------------------------------------------------------------
local PressPointKinds = { desk = 'vec4', garage = 'vec3', spawn = 'vec4' }
local PressPointNames = { desk = '방송국 기자 데스크', garage = '취재 차량 주차장', spawn = '취재 차량 나오는 자리' }

QBCore.Commands.Add('presspoint', '방송국 자리를 내 위치로 저장 (관리자)', {
    { name = '종류', help = 'desk (데스크) · garage (주차장) · spawn (취재 차량 자리)' },
}, false, function(src, args)
    local kind = args[1]
    if not PressPointKinds[kind] then
        return pressNotify(src, '예: /presspoint desk · /presspoint garage · /presspoint spawn (취재 차량 자리는 차에 타서)', 'primary')
    end
    local ped = GetPlayerPed(src)
    local veh = GetVehiclePedIsIn(ped, false)
    local ent = (kind == 'spawn' and veh ~= 0) and veh or ped
    local p, w = GetEntityCoords(ent), GetEntityHeading(ent)
    local val = { x = p.x, y = p.y, z = p.z }
    if PressPointKinds[kind] == 'vec4' then val.w = w end
    local path = ('Workplace.Station.%s'):format(kind)
    local saved = false
    if GetResourceState('bnd_dev') == 'started' then
        local ok = pcall(function()
            exports.bnd_dev:CfgSetValue(GetCurrentResourceName(), path, val)
        end)
        saved = ok
    end
    if not saved then
        WorkStation[kind] = PressPointKinds[kind] == 'vec4'
            and vector4(val.x, val.y, val.z, val.w)
            or vector3(val.x, val.y, val.z)
        TriggerClientEvent('bnd_press:client:workPoint', -1, kind, val)
        pressNotify(src, 'bnd_dev가 꺼져 있어서 이번 서버 실행 동안만 바뀌어요.', 'error')
    else
        WorkStation[kind] = PressPointKinds[kind] == 'vec4'
            and vector4(val.x, val.y, val.z, val.w)
            or vector3(val.x, val.y, val.z)
        TriggerClientEvent('bnd_press:client:workPoint', -1, kind, val)
    end
    pressNotify(src, ('%s 를 지금 자리로 바꿨어요.'):format(PressPointNames[kind]), 'success')
    print(('[bnd_press] %s 님이 %s = %.2f, %.2f, %.2f, %.1f'):format(GetPlayerName(src), path, val.x, val.y, val.z, val.w or 0.0))
end, 'admin')

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    for cid in pairs(PressCars) do removePressCar(cid) end
end)

--------------------------------------------------------------------------------
-- 방송국 월급 (출근 상태로 GTA 하루 = 현실 48분을 채울 때마다)
--------------------------------------------------------------------------------
local SAL = Config.Salary or {}
local function salaryTick()
    if SAL.Enabled == false then return end
    local need = tonumber(SAL.Minutes) or 48
    for _, P in pairs(QBCore.Functions.GetQBPlayers()) do
        local j = P.PlayerData.job
        if j and j.name == Config.Job and j.onduty == true then
            local cid = P.PlayerData.citizenid
            local key = 'bnd_press_salary:' .. cid
            local m = (GetResourceKvpInt(key) or 0) + 1
            if m >= need then
                m = 0
                local boss = j.isboss == true
                local amount = boss and (tonumber(SAL.Editor) or 0) or (tonumber(SAL.Reporter) or 0)
                if amount > 0 then
                    P.Functions.AddMoney('bank', amount, 'bnd-press-salary')
                    TriggerClientEvent('QBCore:Notify', P.PlayerData.source, ('방송국 월급 %s원이 들어왔어요. (GTA 하루 근무)'):format(tostring(amount):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')), 'success', 9000)
                end
            end
            SetResourceKvpInt(key, m)
        end
    end
end
SalaryTick = salaryTick
CreateThread(function()
    while true do
        Wait(60000)
        salaryTick()
    end
end)
