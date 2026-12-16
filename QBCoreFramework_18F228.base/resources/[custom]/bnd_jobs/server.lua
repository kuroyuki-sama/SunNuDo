local QBCore = exports['qb-core']:GetCoreObject()

-- qb-core 문서 권장: 코어 객체가 갱신되면 다시 받아 오기
RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local function isAlreadyThere(reason)
    return type(reason) == 'string' and reason:find('exist') ~= nil
end

-- 직업과 조직을 qb-core에 등록 (이미 있으면 선누도 설정으로 덮어써요)
local function put(kind, name, def)
    local addFn, updFn = kind == 'job' and 'AddJob' or 'AddGang', kind == 'job' and 'UpdateJob' or 'UpdateGang'
    local ok, reason = exports['qb-core'][addFn](exports['qb-core'], name, def)
    if not ok and isAlreadyThere(reason) then ok, reason = exports['qb-core'][updFn](exports['qb-core'], name, def) end
    if ok then print(('^2[bnd_jobs] %s 등록: %s (%s)^7'):format(kind == 'job' and '직업' or '조직', def.label, name))
    else print(('^1[bnd_jobs] %s 등록 실패: %s (%s) 이유: %s^7'):format(kind == 'job' and '직업' or '조직', def.label, name, tostring(reason))) end
end

-- 없어진 직업 · 갱이었던 사람은 무직 · 갱 없음으로
local function fixPlayer(P)
    if not P then return end
    local job, gang = P.PlayerData.job or {}, P.PlayerData.gang or {}
    local def = job.name and QBCore.Shared.Jobs[job.name]
    if job.name and not def then P.Functions.SetJob('unemployed', 0)
    elseif def and def.grades then
        -- 등급을 줄였으면 (예: 경찰 4등급 → 지금은 0 · 1 만) 맞는 등급으로
        local lvl = tostring(job.grade and job.grade.level or 0)
        if not def.grades[lvl] and not def.grades[tonumber(lvl)] then
            local top = 0
            for k, g in pairs(def.grades) do if g.isboss then top = tonumber(k) or top end end
            P.Functions.SetJob(job.name, (tonumber(lvl) or 0) > top and top or 0)
        end
    end
    if gang.name and gang.name ~= 'none' and not QBCore.Shared.Gangs[gang.name] then P.Functions.SetGang('none', 0) end
end

local function registerAll()
    for name, job in pairs(Config.Jobs) do put('job', name, job) end
    for name, gang in pairs(Config.Gangs) do put('gang', name, gang) end
    Wait(500)
    QBCore = exports['qb-core']:GetCoreObject()
    if Config.RemoveOtherJobs then
        local removed = {}
        for name in pairs(QBCore.Shared.Jobs) do
            if not Config.Jobs[name] and not Config.KeepJobs[name] then
                if pcall(function() exports['qb-core']:RemoveJob(name) end) then removed[#removed + 1] = name end
            end
        end
        if #removed > 0 then print(('^3[bnd_jobs] 선누도에 없는 직업 지움: %s^7'):format(table.concat(removed, ', '))) end
    end
    if Config.RemoveOtherGangs then
        local removed = {}
        for name in pairs(QBCore.Shared.Gangs) do
            -- 플레이어가 만든 갱단(bnd_underground, 키 ug숫자)은 지우지 않아요 (지우면 재시작할 때마다 갱단이 사라져요)
            if not Config.Gangs[name] and name ~= 'none' and not tostring(name):match('^ug%d+$') then
                if pcall(function() exports['qb-core']:RemoveGang(name) end) then removed[#removed + 1] = name end
            end
        end
        if #removed > 0 then print(('^3[bnd_jobs] 선누도에 없는 조직 지움: %s^7'):format(table.concat(removed, ', '))) end
    end
    QBCore = exports['qb-core']:GetCoreObject()
    for _, P in pairs(QBCore.Functions.GetQBPlayers()) do fixPlayer(P) end
end

AddEventHandler('QBCore:Server:PlayerLoaded', function(P) SetTimeout(1000, function() fixPlayer(P) end) end)

CreateThread(function()
    registerAll()
end)

-- qb-core만 따로 재시작돼도 다시 등록
AddEventHandler('onResourceStart', function(resourceName)
    if resourceName ~= 'qb-core' then return end
    SetTimeout(2000, function()
        QBCore = exports['qb-core']:GetCoreObject()
        registerAll()
    end)
end)

--------------------------------------------------------------------------------
-- 시청 공지: /notice 공지내용
--------------------------------------------------------------------------------
QBCore.Commands.Add(Config.NoticeCommand, '선누도 시청 공지 보내기 (시장)', {
    { name = '내용', help = '모두에게 보낼 공지 내용' },
}, true, function(source, args)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local job = Player.PlayerData.job
    local level = (job.grade and job.grade.level) or 0

    if job.name ~= 'cityhall' or level < Config.NoticeMinGrade then
        TriggerClientEvent('QBCore:Notify', src, '시장만 공지를 보낼 수 있어요.', 'error')
        return
    end

    local message = table.concat(args, ' ')
    if message == '' then return end

    local charinfo = Player.PlayerData.charinfo or {}
    local sender = ('[선누도 시청] %s %s'):format(
        (job.grade and job.grade.name) or '',
        (charinfo.lastname or '') .. (charinfo.firstname or '')
    )

    TriggerClientEvent('chat:addMessage', -1, {
        color = { 255, 196, 0 },
        multiline = true,
        args = { sender, message },
    })
    TriggerClientEvent('QBCore:Notify', -1, '[선누도 시청] ' .. message, 'primary', 10000)
end, 'user')

--------------------------------------------------------------------------------
-- GTA 하루 월급 (Config.DaySalary)
--------------------------------------------------------------------------------
local function wonStr(n) return (tostring(math.floor(n)):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')) end
function DaySalaryTick()
    local need = tonumber(Config.DaySalaryMinutes) or 48
    for _, P in pairs(QBCore.Functions.GetQBPlayers()) do
        local j = P.PlayerData.job
        local table_ = j and (Config.DaySalary or {})[j.name or '']
        if table_ and j.onduty == true then
            local cid = P.PlayerData.citizenid
            local key = 'bnd_daysalary:' .. cid
            local m = (GetResourceKvpInt(key) or 0) + 1
            if m >= need then
                m = 0
                local lvl = tostring(j.grade and j.grade.level or 0)
                local amount = tonumber(table_[lvl] or table_[tonumber(lvl)]) or 0
                if amount > 0 then
                    P.Functions.AddMoney('bank', amount, 'day-salary')
                    TriggerClientEvent('QBCore:Notify', P.PlayerData.source, ('%s 월급 %s원이 들어왔어요. (GTA 하루 근무)'):format(j.label or '', wonStr(amount)), 'success', 9000)
                end
            end
            SetResourceKvpInt(key, m)
        end
    end
end
CreateThread(function()
    while true do
        Wait(60000)
        DaySalaryTick()
    end
end)
