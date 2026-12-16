-- 직업 대표 → 직원 보너스 (MDT '보너스' 탭)
local QBCore = exports['qb-core']:GetCoreObject()
RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local B = Config.Bonus or {}

local function isBoss(job)
    if not job or not job.name then return false end
    if job.isboss then return true end
    local def = QBCore.Shared.Jobs[job.name]
    local g = def and def.grades and def.grades[tostring(job.grade and job.grade.level or 0)]
    return g and g.isboss == true or false
end

local function bossJob(src)
    if B.Enabled == false then return nil, '보너스 기능이 꺼져 있어요.' end
    local P = QBCore.Functions.GetPlayer(src)
    local job = P and P.PlayerData.job
    if not job or not (B.Jobs or {})[job.name] then return nil, '보너스를 줄 수 있는 직업이 아니에요.' end
    if not isBoss(job) then return nil, '직업 대표만 보너스를 줄 수 있어요.' end
    return P, job
end

local function nameOf(ci) ci = ci or {} return (ci.lastname or '') .. (ci.firstname or '') end
local function kvJson(k, def) local s = GetResourceKvpString(k) local ok, v = pcall(json.decode, s or '') return (ok and type(v) == 'table') and v or def end

local function lastKey(cid) return 'bnd_bonus_last:' .. cid end
local function pendKey(cid) return 'bnd_bonus_pend:' .. cid end
local function histKey(job) return 'bnd_bonus_hist:' .. job end

local function leftSec(cid)
    local h = tonumber(B.CooldownHours) or 0
    if h <= 0 then return 0 end
    local last = GetResourceKvpInt(lastKey(cid)) or 0
    return math.max(0, last + math.floor(h * 3600) - os.time())
end

-- 직원 목록 (접속 중 + 접속 안 한 사람)
local function staff(jobName)
    local list, seen = {}, {}
    for _, Pl in pairs(QBCore.Functions.GetQBPlayers()) do
        local j = Pl.PlayerData.job
        if j and j.name == jobName then
            local cid = Pl.PlayerData.citizenid
            seen[cid] = true
            list[#list + 1] = { cid = cid, name = nameOf(Pl.PlayerData.charinfo), grade = j.grade and j.grade.name or '', online = true, wait = leftSec(cid) }
        end
    end
    if MySQL then
        local ok, rows = pcall(MySQL.query.await, "SELECT citizenid, charinfo, job FROM players WHERE JSON_VALID(job) AND JSON_UNQUOTE(JSON_EXTRACT(job, '$.name')) = ? LIMIT 120", { jobName })
        for _, row in ipairs(ok and rows or {}) do
            if not seen[row.citizenid] then
                local ci = json.decode(row.charinfo or '{}') or {}
                local jb = json.decode(row.job or '{}') or {}
                list[#list + 1] = { cid = row.citizenid, name = nameOf(ci), grade = jb.grade and jb.grade.name or '', online = false, wait = leftSec(row.citizenid) }
            end
        end
    end
    table.sort(list, function(a, b) if a.online ~= b.online then return a.online end return a.name < b.name end)
    return list
end

local function payOnline(Pl, amount, label, from)
    Pl.Functions.AddMoney('bank', amount, 'job-bonus')
    TriggerClientEvent('QBCore:Notify', Pl.PlayerData.source, ('%s %s님이 보너스 %s원을 보냈어요! (은행)'):format(label, from, tostring(amount):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')), 'success', 9000)
end

-- 접속 안 했을 때 받은 보너스는 접속하면 들어가요
AddEventHandler('QBCore:Server:PlayerLoaded', function(Pl)
    local cid = Pl and Pl.PlayerData and Pl.PlayerData.citizenid
    if not cid then return end
    local pend = kvJson(pendKey(cid), nil)
    if not pend or #pend == 0 then return end
    DeleteResourceKvp(pendKey(cid))
    SetTimeout(4000, function()
        for _, p in ipairs(pend) do payOnline(Pl, tonumber(p.amount) or 0, p.label or '', p.from or '대표') end
    end)
end)

local function give(src, data)
    local P, job = bossJob(src)
    if not P then return { ok = false, error = job } end
    local cid = tostring(data.cid or '')
    local amount = math.floor(tonumber(data.amount) or 0)
    local max = tonumber(B.Max) or 4000000
    if amount < 1 then return { ok = false, error = '금액을 입력해 주세요.' } end
    if amount > max then return { ok = false, error = ('보너스는 한 번에 최대 %d원까지 줄 수 있어요.'):format(max) } end
    if cid == P.PlayerData.citizenid and not B.AllowSelf then return { ok = false, error = '자기 자신에게는 보너스를 줄 수 없어요.' } end
    local target
    for _, s in ipairs(staff(job.name)) do if s.cid == cid then target = s break end end
    if not target then return { ok = false, error = '우리 직원이 아니에요.' } end
    local wait = leftSec(cid)
    if wait > 0 then return { ok = false, error = ('이 직원은 %d시간 %d분 뒤에 다시 보너스를 받을 수 있어요.'):format(wait // 3600, (wait % 3600) // 60) } end

    local from = nameOf(P.PlayerData.charinfo)
    local label = job.label or ''
    local Tgt = QBCore.Functions.GetPlayerByCitizenId(cid)
    if Tgt then payOnline(Tgt, amount, label, from)
    else
        local pend = kvJson(pendKey(cid), {})
        pend[#pend + 1] = { amount = amount, label = label, from = from }
        SetResourceKvp(pendKey(cid), json.encode(pend))
    end
    SetResourceKvpInt(lastKey(cid), os.time())
    local hist = kvJson(histKey(job.name), {})
    table.insert(hist, 1, { to = target.name, amount = amount, by = from, at = os.time(), reason = tostring(data.reason or ''):sub(1, 60) })
    while #hist > 30 do table.remove(hist) end
    SetResourceKvp(histKey(job.name), json.encode(hist))
    print(('[bnd_mdt] 보너스: %s(%s) → %s(%s) %d원'):format(from, P.PlayerData.citizenid, target.name, cid, amount))
    return { ok = true, online = Tgt ~= nil }
end

QBCore.Functions.CreateCallback('bnd_mdt:server:bonus', function(src, cb, data)
    data = type(data) == 'table' and data or {}
    if data.action == 'give' then return cb(give(src, data)) end
    local P, job = bossJob(src)
    if not P then return cb({ ok = false, error = job }) end
    cb({ ok = true, me = P.PlayerData.citizenid, max = tonumber(B.Max) or 4000000, cooldown = tonumber(B.CooldownHours) or 0,
        staff = staff(job.name), history = kvJson(histKey(job.name), {}) })
end)

exports('IsJobBoss', function(src) return bossJob(tonumber(src)) ~= nil end)
