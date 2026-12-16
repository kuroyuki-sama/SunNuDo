local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local Loaded = {}   -- [src] = true : QBCore 가 캐릭터를 다 불러왔는지
local Busy = {}     -- [src] = true : 로그인 처리 중

--------------------------------------------------------------------------------
-- 도우미
--------------------------------------------------------------------------------
local function trim(s)
    if type(s) ~= 'string' then return '' end
    return (s:gsub('^%s+', ''):gsub('%s+$', ''))
end

local function decode(v)
    if type(v) == 'table' then return v end
    if type(v) ~= 'string' or v == '' then return {} end
    local ok, t = pcall(json.decode, v)
    return (ok and type(t) == 'table') and t or {}
end

local function license(src)
    return QBCore.Functions.GetIdentifier(src, 'license')
end

local function notify(src, msg, t)
    TriggerClientEvent('bnd_start:client:error', src, msg, t or 'error')
end

local function hasAdmin(src)
    if IsPlayerAceAllowed(src, 'command') then return true end
    for _, perm in ipairs({ 'god', 'admin' }) do
        local ok, allowed = pcall(QBCore.Functions.HasPermission, src, perm)
        if ok and allowed then return true end
    end
    return false
end

-- 관리자가 바꾼 장면 (서버에 저장)
local function sceneData()
    local s = Config.Scene
    local raw = GetResourceKvpString('bnd_start_scene')
    local ok, t = pcall(json.decode, raw or '')
    if ok and type(t) == 'table' and t.x then s = { x = t.x, y = t.y, z = t.z, w = t.w } else s = { x = s.x, y = s.y, z = s.z, w = s.w } end
    local c = Config.SpawnCam
    local cam = { pos = { x = c.pos.x, y = c.pos.y, z = c.pos.z }, rot = { x = c.rot.x, y = c.rot.y, z = c.rot.z } }
    raw = GetResourceKvpString('bnd_start_spawncam')
    ok, t = pcall(json.decode, raw or '')
    if ok and type(t) == 'table' and t.pos then cam = t end
    return s, cam
end

local function findSpawn(id)
    for _, r in ipairs(Config.Spawns) do
        for _, p in ipairs(r.points) do
            if p.id == id then return p end
        end
    end
end

-- 고를 수 있는 스폰: 누구나 시청 · 직업 건물 · 우리 집 (관리자는 전부)
local function isAdmin(src)
    return src and (QBCore.Functions.HasPermission(src, 'admin') or QBCore.Functions.HasPermission(src, 'god'))
end
local function homeOf(citizenid)
    if not citizenid or GetResourceState('bnd_property') ~= 'started' then return nil end
    local ok, h = pcall(function() return exports['bnd_property']:HomeSpawn(citizenid) end)
    return ok and type(h) == 'table' and h or nil
end
local function allowedSpawns(src, jobName, citizenid)
    if isAdmin(src) then return nil end   -- nil = 전부
    local set = {}
    for _, id in ipairs(Config.BaseSpawns or { 'cityhall' }) do set[id] = true end
    for _, id in ipairs((Config.JobSpawns or {})[jobName or ''] or {}) do set[id] = true end
    return set
end

local function spawnList(src, jobName, citizenid)
    local set = allowedSpawns(src, jobName, citizenid)
    local out = {}
    local home = homeOf(citizenid)
    if home then out[#out + 1] = { region = '내 집', points = { { id = 'home', label = home.label } } } end
    for _, r in ipairs(Config.Spawns) do
        local pts = {}
        for _, p in ipairs(r.points) do if not set or set[p.id] then pts[#pts + 1] = { id = p.id, label = p.label } end end
        if #pts > 0 then out[#out + 1] = { region = r.region, points = pts } end
    end
    return out
end

local function canSpawn(src, spawnId, jobName, citizenid)
    if spawnId == 'home' then return homeOf(citizenid) ~= nil end
    if not findSpawn(spawnId) then return false end
    local set = allowedSpawns(src, jobName, citizenid)
    return not set or set[spawnId] == true
end

-- 신분제 등급 (1등급이 가장 높음): bnd_underground 설정을 따르고, 꺼져 있으면 기본 규칙
local PUBLIC = { police = true, ambulance = true, reporter = true, cityhall = true }
local function classOf(rep, jobName)
    if GetResourceState('bnd_underground') == 'started' then
        local ok, c = pcall(function() return exports['bnd_underground']:ClassOf(rep, jobName) end)
        if ok and tonumber(c) then return tonumber(c) end
    end
    if jobName and PUBLIC[jobName] then return 1 end
    rep = tonumber(rep) or 0
    if rep >= 200 then return 1 elseif rep <= -200 then return 3 end
    return 2
end

-- 캐릭터 한 명 → 신분증에 보여 줄 정보
local function card(row, src)
    local ci, job, gang, meta = decode(row.charinfo), decode(row.job), decode(row.gang), decode(row.metadata)
    local pos = decode(row.position)
    local belong = '무소속'
    if gang.name and gang.name ~= 'none' and gang.label then belong = gang.label
    elseif job.name and job.name ~= 'unemployed' and job.label and job.onduty ~= false then belong = job.label   -- 퇴근 중이면 '무소속'
    end
    local lic = meta.licences or {}
    local updated = row.last_updated
    if type(updated) == 'string' then updated = 0 end
    return {
        citizenid = row.citizenid, slot = tonumber(row.cid) or 0,
        firstname = ci.firstname or '', lastname = ci.lastname or '',
        birthdate = ci.birthdate or '', gender = tonumber(ci.gender) or 0, phone = tostring(ci.phone or ''),
        belong = belong, driver = lic.driver == true,
        cls = classOf(meta.bnd_rep, job.name),
        rank = classOf(meta.bnd_rep, job.name) .. '등급',
        lastSeen = tonumber(updated) or 0,
        pos = (Config.AllowLastSpawn ~= false and pos.x and { x = pos.x, y = pos.y, z = pos.z }) or false,
        spawns = spawnList(src, job.name, row.citizenid),
    }
end

local function myRows(src)
    return MySQL.query.await('SELECT citizenid, cid, charinfo, job, gang, metadata, position, last_updated FROM players WHERE license = ? ORDER BY cid ASC',
        { license(src) }) or {}
end

--------------------------------------------------------------------------------
-- 시작 화면 정보
--------------------------------------------------------------------------------
QBCore.Functions.CreateCallback('bnd_start:server:chars', function(src, cb)
    local chars = {}
    for _, row in ipairs(myRows(src)) do chars[#chars + 1] = card(row, src) end
    local scene, cam = sceneData()
    cb({ chars = chars, max = Config.MaxCharacters, scene = scene, spawnCam = cam, spawns = spawnList(src, 'unemployed', nil) })   -- 새 캐릭터용
end)

QBCore.Functions.CreateCallback('bnd_start:server:skin', function(src, cb, citizenid)
    local own = MySQL.scalar.await('SELECT COUNT(*) FROM players WHERE citizenid = ? AND license = ?', { tostring(citizenid), license(src) }) or 0
    if own == 0 then return cb(false) end
    local row = MySQL.single.await('SELECT model, skin FROM playerskins WHERE citizenid = ? AND active = 1 LIMIT 1', { tostring(citizenid) })
    if not row then return cb(false) end
    cb({ model = row.model, skin = row.skin })
end)

--------------------------------------------------------------------------------
-- 로그인 (기존 캐릭터 / 새 캐릭터)
--------------------------------------------------------------------------------
AddEventHandler('QBCore:Server:PlayerLoaded', function(Player)
    Loaded[Player.PlayerData.source] = true
end)

local function waitLoaded(src)
    local t = GetGameTimer() + 10000
    while not Loaded[src] and GetGameTimer() < t do Wait(10) end
end

local function giveStarterItems(src, P)
    local ci = P.PlayerData.charinfo
    for _, v in pairs(QBCore.Shared.StarterItems or {}) do
        if not Config.SkipStarterItems[v.item] then
            local info = {}
            if v.item == 'id_card' then
                info = { citizenid = P.PlayerData.citizenid, firstname = ci.firstname, lastname = ci.lastname,
                    birthdate = ci.birthdate, gender = ci.gender, nationality = ci.nationality }
            end
            local ok = pcall(function() exports['qb-inventory']:AddItem(src, v.item, v.amount, false, info, 'bnd_start') end)
            if not ok then pcall(P.Functions.AddItem, v.item, v.amount, false, info) end
        end
    end
end

local function spawnPayload(spawnId, lastPos, citizenid)
    if spawnId == 'last' and lastPos then
        return { x = lastPos.x, y = lastPos.y, z = lastPos.z, w = 0.0, last = true }
    end
    local home = spawnId == 'home' and homeOf(citizenid)
    if home then return { x = home.x, y = home.y, z = home.z, w = home.w } end
    local p = findSpawn(spawnId) or findSpawn(Config.NewDefaultSpawn)
    -- 다른 모드가 진짜 위치를 알고 있으면 그걸 따라요 (관리자가 옮긴 시청 정문 등)
    if p.from and GetResourceState(p.from.res) == 'started' then
        local ok, pts = pcall(function() return exports[p.from.res]:Points() end)
        local q = ok and type(pts) == 'table' and pts[p.from.key]
        if q then
            local h = math.rad(q.w or 0.0)
            local back = p.from.out or 0.0   -- 문에서 이만큼 바깥쪽으로 (바라보는 방향의 반대)
            return { x = q.x + math.sin(h) * back, y = q.y - math.cos(h) * back, z = q.z, w = (q.w or 0.0) + 180.0 }
        end
    end
    return { x = p.coords.x, y = p.coords.y, z = p.coords.z, w = p.coords.w }
end

RegisterNetEvent('bnd_start:server:play', function(citizenid, spawnId)
    local src = source
    if Busy[src] or QBCore.Functions.GetPlayer(src) then return end
    citizenid = tostring(citizenid or '')
    spawnId = tostring(spawnId or '')
    local row = MySQL.single.await('SELECT position, job FROM players WHERE citizenid = ? AND license = ?', { citizenid, license(src) })
    if not row then return notify(src, '내 캐릭터가 아니에요.') end
    if spawnId == 'last' then
        if Config.AllowLastSpawn == false then return notify(src, '스폰 위치를 골라 주세요.') end
    elseif not canSpawn(src, spawnId, decode(row.job).name, citizenid) then
        return notify(src, '그곳에서는 시작할 수 없어요. 다른 곳을 골라 주세요.')
    end
    Busy[src] = true
    Loaded[src] = nil
    local ok = QBCore.Player.Login(src, citizenid)
    if not ok then Busy[src] = nil return notify(src, '캐릭터를 불러오지 못했어요.') end
    waitLoaded(src)
    pcall(QBCore.Commands.Refresh, src)
    local pos = decode(row.position)
    TriggerClientEvent('bnd_start:client:spawn', src, spawnPayload(spawnId, pos.x and pos or nil, citizenid), false)
    Busy[src] = nil
end)

local HANGUL_OR_LATIN = '^[%w\128-\255]+$'

RegisterNetEvent('bnd_start:server:create', function(data, spawnId)
    local src = source
    if Busy[src] or QBCore.Functions.GetPlayer(src) then return end
    if type(data) ~= 'table' then return end
    local last, first = trim(data.lastname), trim(data.firstname)
    local ll, fl = utf8.len(last) or -1, utf8.len(first) or -1
    if ll < 1 or ll > Config.LastNameMax or not last:match(HANGUL_OR_LATIN) then return notify(src, ('성은 1~%d글자로 적어 주세요. (띄어쓰기 · 기호 없이)'):format(Config.LastNameMax)) end
    if fl < 1 or fl > Config.FirstNameMax or not first:match(HANGUL_OR_LATIN) then return notify(src, ('이름은 1~%d글자로 적어 주세요. (띄어쓰기 · 기호 없이)'):format(Config.FirstNameMax)) end
    local birth = trim(data.birthdate)
    local y, m, d = birth:match('^(%d%d%d%d)%-(%d%d)%-(%d%d)$')
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if not y or y < 1930 or y > 2010 or m < 1 or m > 12 or d < 1 or d > 31 then return notify(src, '생년월일을 확인해 주세요. (1930~2010년)') end
    local gender = tonumber(data.gender) == 1 and 1 or 0
    spawnId = tostring(spawnId or '')
    if spawnId == 'home' or not canSpawn(src, spawnId, 'unemployed', nil) then return notify(src, '스폰 위치를 골라 주세요.') end

    local rows = myRows(src)
    if #rows >= Config.MaxCharacters then return notify(src, ('캐릭터는 %d명까지 만들 수 있어요.'):format(Config.MaxCharacters)) end
    local used = {}
    for _, r in ipairs(rows) do used[tonumber(r.cid) or 0] = true end
    local slot = 1
    while used[slot] do slot = slot + 1 end

    Busy[src] = true
    Loaded[src] = nil
    local newData = { cid = slot, charinfo = { firstname = first, lastname = last, birthdate = birth, gender = gender, nationality = '대한민국', cid = slot } }
    local ok = QBCore.Player.Login(src, false, newData)
    if not ok then Busy[src] = nil return notify(src, '캐릭터를 만들지 못했어요.') end
    waitLoaded(src)
    pcall(QBCore.Commands.Refresh, src)
    local P = QBCore.Functions.GetPlayer(src)
    if P then giveStarterItems(src, P) end
    print(('^2[bnd_start] 새 캐릭터: %s%s (%s)^7'):format(last, first, GetPlayerName(src) or src))
    TriggerClientEvent('bnd_start:client:spawn', src, spawnPayload(spawnId), true)
    Busy[src] = nil
end)

RegisterNetEvent('bnd_start:server:delete', function(citizenid)
    local src = source
    if QBCore.Functions.GetPlayer(src) then return end
    citizenid = tostring(citizenid or '')
    local own = MySQL.scalar.await('SELECT COUNT(*) FROM players WHERE citizenid = ? AND license = ?', { citizenid, license(src) }) or 0
    if own == 0 then return notify(src, '내 캐릭터가 아니에요.') end
    QBCore.Player.DeleteCharacter(src, citizenid)
    Wait(500)
    TriggerClientEvent('bnd_start:client:refresh', src)
end)

-- ESC 메뉴: 지금 내 캐릭터 신분증
QBCore.Functions.CreateCallback('bnd_start:server:me', function(src, cb)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return cb(false) end
    local d = P.PlayerData
    cb(card({ citizenid = d.citizenid, cid = d.cid, charinfo = d.charinfo, job = d.job, gang = d.gang, metadata = d.metadata, position = {}, last_updated = 0 }))
end)

-- ESC 메뉴: 캐릭터 선택 화면으로
RegisterNetEvent('bnd_start:server:logout', function()
    local src = source
    if not QBCore.Functions.GetPlayer(src) then return end
    QBCore.Player.Logout(src)
    Loaded[src] = nil
    TriggerClientEvent('qb-multicharacter:client:chooseChar', src)
end)

RegisterNetEvent('bnd_start:server:quit', function()
    DropPlayer(source, '선누도를 종료했어요. 다음에 또 만나요!')
end)

AddEventHandler('playerDropped', function()
    Loaded[source] = nil
    Busy[source] = nil
end)

--------------------------------------------------------------------------------
-- 관리자: 장면 바꾸기
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_start:server:setScene', function(kind, data)
    local src = source
    if not hasAdmin(src) or type(data) ~= 'table' then return end
    if kind == 'scene' and tonumber(data.x) then
        SetResourceKvp('bnd_start_scene', json.encode({ x = data.x + 0.0, y = data.y + 0.0, z = data.z + 0.0, w = (data.w or 0.0) + 0.0 }))
        notify(src, '시작 화면 장소를 지금 자리로 바꿨어요.', 'success')
    elseif kind == 'spawncam' and type(data.pos) == 'table' and type(data.rot) == 'table' then
        SetResourceKvp('bnd_start_spawncam', json.encode({ pos = data.pos, rot = data.rot }))
        notify(src, '스폰 선택 화면 시점을 지금 시점으로 바꿨어요.', 'success')
    end
end)

QBCore.Commands.Add('startscene', '시작 화면 장소를 지금 자리로 (관리자)', {}, false, function(src)
    TriggerClientEvent('bnd_start:client:grab', src, 'scene')
end, 'admin')

QBCore.Commands.Add('spawnscene', '스폰 선택 화면 시점을 지금 시점으로 (관리자)', {}, false, function(src)
    TriggerClientEvent('bnd_start:client:grab', src, 'spawncam')
end, 'admin')

QBCore.Commands.Add('spawnhere', '지금 위치를 스폰 좌표로 보여 주기 (관리자)', {}, false, function(src)
    TriggerClientEvent('bnd_start:client:grab', src, 'print')
end, 'admin')
