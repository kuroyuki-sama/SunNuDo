local QBCore = exports['qb-core']:GetCoreObject()

local function isAdmin(src)
    return src and (QBCore.Functions.HasPermission(src, 'admin') or QBCore.Functions.HasPermission(src, 'god') or IsPlayerAceAllowed(src, 'command'))
end

QBCore.Functions.CreateCallback('bnd_dev:server:allowed', function(src, cb) cb(isAdmin(src) == true) end)

-- 다른 사람이 가진 물체도 지울 수 있게 서버에서 지워요
RegisterNetEvent('bnd_dev:server:delete', function(netId)
    local src = source
    if not isAdmin(src) then return end
    local ent = NetworkGetEntityFromNetworkId(tonumber(netId) or 0)
    if ent and ent ~= 0 and DoesEntityExist(ent) then DeleteEntity(ent) end
end)

-- 내 캐릭터 살리기 · 배고픔 채우기 (서버에서 저장되는 값)
RegisterNetEvent('bnd_dev:server:self', function(what)
    local src = source
    if not isAdmin(src) then return end
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return end
    if what == 'feed' then
        P.Functions.SetMetaData('hunger', 100)
        P.Functions.SetMetaData('thirst', 100)
        P.Functions.SetMetaData('stress', 0)
        TriggerClientEvent('hud:client:UpdateNeeds', src, 100, 100)
    elseif what == 'revive' then
        if GetResourceState('bnd_death') == 'started' then ExecuteCommand('revive ' .. src) end
        TriggerClientEvent('hospital:client:Revive', src)
    end
end)

-- 시간 · 날씨 (qb-weathersync 가 있으면 모두에게)
RegisterNetEvent('bnd_dev:server:world', function(kind, a, b)
    local src = source
    if not isAdmin(src) then return end
    if GetResourceState('qb-weathersync') ~= 'started' then return TriggerClientEvent('bnd_dev:client:worldLocal', src, kind, a, b) end
    -- 서버 콘솔 이름으로 qb-weathersync 명령어를 실행해요 (권한 걱정 없음)
    if kind == 'time' then
        ExecuteCommand(('time %d %d'):format(math.floor(tonumber(a) or 12) % 24, math.floor(tonumber(b) or 0) % 60))
    elseif kind == 'weather' then
        local w = tostring(a or 'CLEAR'):upper():gsub('[^A-Z]', '')
        ExecuteCommand('weather ' .. w)
    elseif kind == 'freeze' then
        ExecuteCommand('freezetime')
    end
end)

--------------------------------------------------------------------------------
-- 게임 안 설정 (모든 선누도 모드의 config.lua 값 고치기)
--   각 모드가 cfgsync.lua 로 "고칠 수 있는 값 목록" 을 알려 주고,
--   여기서 바뀐 값을 저장(KVP) 해서 서버 · 모든 게임에 바로 보내요.
--------------------------------------------------------------------------------
local Reg = {}          -- [모드] = { list = {...}, byPath = {}, comments = {}, desc = '' }

local function loadOv(res)
    local raw = GetResourceKvpString('cfg:' .. res)
    local ok, t = pcall(json.decode, raw or '{}')
    return (ok and type(t) == 'table') and t or {}
end
local function saveOv(res, t) SetResourceKvp('cfg:' .. res, json.encode(t)) end

exports('CfgRegister', function(res, list, comments, desc)
    local byPath = {}
    for _, f in ipairs(list or {}) do byPath[f.path] = f end
    Reg[res] = { list = list or {}, byPath = byPath, comments = comments or {}, desc = desc or '' }
    -- 저장된 값 중 이제 없는 항목은 버려요
    local ov = loadOv(res)
    for path in pairs(ov) do if not byPath[path] then ov[path] = nil end end
    return ov
end)

-- 게임에 보낼 값 (비밀값은 빼고)
local function publicOv(res)
    local ov, r = loadOv(res), Reg[res]
    local out = {}
    for path, v in pairs(ov) do
        local f = r and r.byPath[path]
        if not (f and f.secret) then out[path] = v end
    end
    return out
end

RegisterNetEvent('bnd_cfg:pull', function(res)
    local src = source
    if type(res) ~= 'string' then return end
    TriggerClientEvent('bnd_cfg:all', src, res, publicOv(res))
end)

-- bnd_dev 를 나중에 켜거나 다시 켰을 때 모드들이 다시 알려 주게
CreateThread(function()
    Wait(1000)
    TriggerEvent('bnd_cfg:hello')
    TriggerClientEvent('bnd_cfg:helloC', -1)
end)

-- 값 모양 맞추기 (원래 값의 종류대로)
local function coerce(f, v)
    if f.kind == 'number' then return tonumber(v) end
    if f.kind == 'boolean' then return v == true or v == 'true' end
    if f.kind == 'string' then if type(v) ~= 'string' then return nil end return v:sub(1, 300) end
    if f.kind:sub(1, 3) == 'vec' then
        if type(v) ~= 'table' then return nil end
        local out = { x = tonumber(v.x), y = tonumber(v.y) }
        if f.kind ~= 'vec2' then out.z = tonumber(v.z) end
        if f.kind == 'vec4' then out.w = tonumber(v.w) end
        for _, n in pairs(out) do if not n then return nil end end
        return out
    end
end

local function applyAll(res, path, v, secret)
    TriggerEvent('bnd_cfg:set', res, path, v)
    if not secret then TriggerClientEvent('bnd_cfg:set', -1, res, path, v) end
end

-- 다른 모드가 값을 바꾸고 저장할 때 (예: bnd_ems 의 /emspoint)
exports('CfgSetValue', function(res, path, v)
    local r = Reg[res]
    local f = r and r.byPath[path]
    if not f then error('없는 설정: ' .. tostring(res) .. ' ' .. tostring(path)) end
    local val = coerce(f, v)
    if val == nil then error('값이 올바르지 않아요') end
    local ov = loadOv(res)
    ov[path] = val
    saveOv(res, ov)
    applyAll(res, path, val, f.secret)
    return true
end)

-- 설정 창: 모드 목록
QBCore.Functions.CreateCallback('bnd_dev:server:cfgMods', function(src, cb)
    if not isAdmin(src) then return cb({}) end
    local mods = {}
    for res, r in pairs(Reg) do
        if GetResourceState(res) == 'started' then
            local n = 0
            for _ in pairs(loadOv(res)) do n = n + 1 end
            mods[#mods + 1] = { res = res, desc = r.desc, count = #r.list, changed = n }
        end
    end
    table.sort(mods, function(a, b) return a.res < b.res end)
    cb(mods)
end)

-- 설정 창: 한 모드의 값들
QBCore.Functions.CreateCallback('bnd_dev:server:cfgFields', function(src, cb, res)
    if not isAdmin(src) or not Reg[res] then return cb(nil) end
    local r, ov = Reg[res], loadOv(res)
    local out = {}
    for _, f in ipairs(r.list) do
        local cur = ov[f.path]
        local item = { path = f.path, nice = f.nice, kind = f.kind, def = f.value, cur = cur, hint = r.comments[f.key], secret = f.secret }
        if f.secret then item.def = (f.value ~= '' and '••••••' or '') item.cur = cur ~= nil and '••••••' or nil end
        out[#out + 1] = item
    end
    cb({ res = res, desc = r.desc, fields = out })
end)

RegisterNetEvent('bnd_dev:server:cfgSet', function(res, path, v)
    local src = source
    if not isAdmin(src) or not Reg[res] then return end
    local f = Reg[res].byPath[path]
    if not f then return end
    local val = coerce(f, v)
    if val == nil then return TriggerClientEvent('QBCore:Notify', src, '값이 올바르지 않아요.', 'error') end
    local ov = loadOv(res)
    ov[path] = val
    saveOv(res, ov)
    applyAll(res, path, val, f.secret)
    TriggerClientEvent('QBCore:Notify', src, ('%s · %s 바꿨어요.'):format(res, f.nice), 'success')
    print(('[bnd_dev] %s 님이 %s %s 를 바꿨어요'):format(GetPlayerName(src), res, path))
end)

RegisterNetEvent('bnd_dev:server:cfgReset', function(res, path)
    local src = source
    if not isAdmin(src) or not Reg[res] then return end
    local ov = loadOv(res)
    local list = path and { path } or {}
    if not path then for p in pairs(ov) do list[#list + 1] = p end end
    for _, p in ipairs(list) do
        local f = Reg[res].byPath[p]
        if f and ov[p] ~= nil then
            ov[p] = nil
            applyAll(res, p, f.value, f.secret)
        end
    end
    saveOv(res, ov)
    TriggerClientEvent('QBCore:Notify', src, path and '원래 값으로 되돌렸어요.' or (res .. ' 설정을 모두 원래대로 되돌렸어요.'), 'success')
end)

-- 지도 표시 · NPC 처럼 켤 때 한 번 만드는 것은 모드를 다시 켜야 바뀌어요
RegisterNetEvent('bnd_dev:server:cfgRestart', function(res)
    local src = source
    if not isAdmin(src) or not Reg[res] or res == GetCurrentResourceName() then return end
    ExecuteCommand('ensure ' .. res)   -- 켜져 있으면 다시 켜요
    TriggerClientEvent('QBCore:Notify', src, res .. ' 를 다시 켰어요.', 'success')
end)

--------------------------------------------------------------------------------
-- 플레이어 직업 · 갱 관리 (F9 › 플레이어 탭)
--------------------------------------------------------------------------------
local function gradesOf(def)
    local list = {}
    for lvl, g in pairs(def.grades or {}) do
        list[#list + 1] = { level = tonumber(lvl) or 0, name = g.name or tostring(lvl), boss = g.isboss == true }
    end
    table.sort(list, function(a, b) return a.level < b.level end)
    return list
end

-- 직업 · 갱 목록은 그때그때 qb-core 에서 새로 받아요 (처음 받은 QBCore 는 복사본이라 게임 중에 만든 갱단이 안 보여요)
local function sharedNow()
    local ok, core = pcall(function() return exports['qb-core']:GetCoreObject() end)
    return (ok and core and core.Shared) or QBCore.Shared
end

QBCore.Functions.CreateCallback('bnd_dev:server:players', function(src, cb)
    if not isAdmin(src) then return cb(nil) end
    local players = {}
    for _, P in pairs(QBCore.Functions.GetQBPlayers()) do
        local pd = P.PlayerData
        local ci, job, gang = pd.charinfo or {}, pd.job or {}, pd.gang or {}
        players[#players + 1] = {
            id = pd.source, name = (ci.lastname or '') .. (ci.firstname or ''), steam = GetPlayerName(pd.source) or '',
            job = job.name, jobLabel = job.label, grade = job.grade and job.grade.level or 0, gradeName = job.grade and job.grade.name or '', duty = job.onduty == true,
            gang = gang.name, gangLabel = gang.label, ggrade = gang.grade and gang.grade.level or 0,
        }
    end
    table.sort(players, function(a, b) return a.id < b.id end)
    local jobs, gangs, S = {}, {}, sharedNow()
    for name, def in pairs(S.Jobs or {}) do jobs[#jobs + 1] = { name = name, label = def.label or name, grades = gradesOf(def) } end
    for name, def in pairs(S.Gangs or {}) do gangs[#gangs + 1] = { name = name, label = def.label or name, grades = gradesOf(def) } end
    table.sort(jobs, function(a, b) return tostring(a.label) < tostring(b.label) end)
    table.sort(gangs, function(a, b) return tostring(a.label) < tostring(b.label) end)
    cb({ players = players, jobs = jobs, gangs = gangs })
end)

RegisterNetEvent('bnd_dev:server:setJob', function(target, kind, name, grade)
    local src = source
    if not isAdmin(src) then return end
    local P = QBCore.Functions.GetPlayer(tonumber(target) or -1)
    if not P then return TriggerClientEvent('QBCore:Notify', src, '그 플레이어가 없어요.', 'error') end
    grade = math.floor(tonumber(grade) or 0)
    local who = (P.PlayerData.charinfo.lastname or '') .. (P.PlayerData.charinfo.firstname or '')
    local S = sharedNow()
    if kind == 'job' then
        name = tostring(name or 'unemployed')
        if not S.Jobs[name] then return TriggerClientEvent('QBCore:Notify', src, '그런 직업이 없어요.', 'error') end
        P.Functions.SetJob(name, grade)
        local def = S.Jobs[name]
        local gname = def.grades and (def.grades[tostring(grade)] or def.grades[grade]) and (def.grades[tostring(grade)] or def.grades[grade]).name or grade
        TriggerClientEvent('QBCore:Notify', src, ('%s 님 → %s · %s'):format(who, def.label or name, gname), 'success')
        TriggerClientEvent('QBCore:Notify', P.PlayerData.source, ('직업이 %s · %s 로 바뀌었어요.'):format(def.label or name, gname), 'primary')
    elseif kind == 'gang' then
        name = tostring(name or 'none')
        if not S.Gangs[name] then return TriggerClientEvent('QBCore:Notify', src, '그런 갱이 없어요.', 'error') end
        P.Functions.SetGang(name, grade)
        local def = S.Gangs[name]
        TriggerClientEvent('QBCore:Notify', src, ('%s 님 갱 → %s'):format(who, def.label or name), 'success')
        TriggerClientEvent('QBCore:Notify', P.PlayerData.source, name == 'none' and '갱에서 빠졌어요.' or ('%s 갱에 들어갔어요.'):format(def.label or name), 'primary')
    elseif kind == 'duty' then
        local on = not (P.PlayerData.job and P.PlayerData.job.onduty)
        P.Functions.SetJobDuty(on)
        TriggerClientEvent('QBCore:Client:SetDuty', P.PlayerData.source, on)
        TriggerClientEvent('QBCore:Notify', src, ('%s 님 %s'):format(who, on and '출근' or '퇴근'), 'success')
    end
    print(('[bnd_dev] %s 님이 %s 의 %s 를 %s %s 로 바꿨어요'):format(GetPlayerName(src), who, kind, tostring(name), tostring(grade)))
end)

--------------------------------------------------------------------------------
-- 관리자 돈 지급
-- 사용법: /givemoney [플레이어ID] [금액] [cash|bank]
-- 한글 별칭: /돈지급 [플레이어ID] [금액] [cash|bank]
--------------------------------------------------------------------------------
local function giveAdminMoney(src, args)
    if src ~= 0 and not isAdmin(src) then return end

    -- 두 순서 다 받아요: /givemoney ID 금액 cash|bank  (선누도)  ·  /givemoney ID cash|bank 금액  (QBCore 원래 순서)
    local target = math.floor(tonumber(args[1]) or -1)
    local a2, a3 = args[2], args[3]
    local amount, moneyType
    if tonumber(a2) then
        amount, moneyType = math.floor(tonumber(a2)), tostring(a3 or 'cash'):lower()
    else
        amount, moneyType = math.floor(tonumber(a3) or 0), tostring(a2 or 'cash'):lower()
    end

    if target < 1 or amount <= 0 then
        if src ~= 0 then
            TriggerClientEvent('QBCore:Notify', src, '사용법: /givemoney [플레이어ID] [금액] [cash|bank]', 'error')
        else
            print('사용법: /givemoney [플레이어ID] [금액] [cash|bank]')
        end
        return
    end

    if moneyType == '현금' then moneyType = 'cash' end
    if moneyType == '은행' then moneyType = 'bank' end
    if moneyType ~= 'cash' and moneyType ~= 'bank' then
        if src ~= 0 then
            TriggerClientEvent('QBCore:Notify', src, '지갑 종류는 cash 또는 bank만 사용할 수 있어요.', 'error')
        else
            print('지갑 종류는 cash 또는 bank만 사용할 수 있어요.')
        end
        return
    end

    local P = QBCore.Functions.GetPlayer(target)
    if not P then
        if src ~= 0 then
            TriggerClientEvent('QBCore:Notify', src, ('플레이어 %d 번을 찾을 수 없어요.'):format(target), 'error')
        else
            print(('플레이어 %d 번을 찾을 수 없어요.'):format(target))
        end
        return
    end

    local reason = ('admin-givemoney:%s'):format(src == 0 and 'console' or tostring(src))
    P.Functions.AddMoney(moneyType, amount, reason)

    local ci = P.PlayerData.charinfo or {}
    local who = ((ci.lastname or '') .. (ci.firstname or ''))
    local typeLabel = moneyType == 'bank' and '은행' or '현금'
    local message = ('%s 님에게 %s원 지급했어요. (%s)'):format(who ~= '' and who or GetPlayerName(target) or ('ID ' .. target), amount, typeLabel)

    if src ~= 0 then
        TriggerClientEvent('QBCore:Notify', src, message, 'success')
    else
        print(message)
    end
    TriggerClientEvent('QBCore:Notify', target, ('관리자가 %s원을 지급했어요. (%s)'):format(amount, typeLabel), 'success')

    print(('[bnd_dev] %s -> ID %d / %s %d원'):format(src == 0 and 'console' or (GetPlayerName(src) or ('ID ' .. src)), target, moneyType, amount))
end

RegisterCommand('givemoney', giveAdminMoney, false)
RegisterCommand('돈지급', giveAdminMoney, false)
