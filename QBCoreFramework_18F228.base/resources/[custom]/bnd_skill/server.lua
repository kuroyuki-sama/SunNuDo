local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('QBCore:Server:UpdateObject', function()
    if source ~= '' then return false end
    QBCore = exports['qb-core']:GetCoreObject()
end)

local MAX = #Config.Levels

local function levelOf(xp)
    local lv = 1
    for i = 1, MAX do if xp >= Config.Levels[i] then lv = i end end
    return lv
end

local function data(P)
    local d = (P.PlayerData.metadata or {}).bnd_skill
    if type(d) ~= 'table' then d = {} end
    return d
end

local function info(xp)
    local lv = levelOf(xp)
    local cur, nxt = Config.Levels[lv], Config.Levels[lv + 1]
    return { xp = xp, level = lv, max = MAX, cur = cur, next = nxt, bonus = (lv - 1) * Config.PayBonusPerLevel }
end

local function get(src, key)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return info(0) end
    return info(tonumber(data(P)[key]) or 0)
end

local function add(src, key, amount)
    local P = QBCore.Functions.GetPlayer(src)
    amount = math.floor(tonumber(amount) or 0)
    if not P or amount <= 0 or not Config.Skills[key] then return get(src, key), false end
    local d = data(P)
    local before = levelOf(tonumber(d[key]) or 0)
    d[key] = (tonumber(d[key]) or 0) + amount
    P.Functions.SetMetaData('bnd_skill', d)
    local now = info(d[key])
    local up = now.level > before
    if up then
        TriggerClientEvent('QBCore:Notify', src, ('%s %s 숙련도 %d레벨이 됐어요! (돈 +%d%%)'):format(Config.Skills[key].icon, Config.Skills[key].label, now.level, math.floor(now.bonus * 100 + 0.5)), 'success', 9000)
    end
    return now, up
end

exports('Get', get)
exports('Add', add)
exports('Multiplier', function(src, key) return 1.0 + get(src, key).bonus end)
exports('All', function(src)
    local out = {}
    for key, s in pairs(Config.Skills) do
        local i = get(src, key)
        i.key, i.label, i.icon = key, s.label, s.icon
        out[#out + 1] = i
    end
    table.sort(out, function(a, b) return a.label < b.label end)
    return out
end)

QBCore.Functions.CreateCallback('bnd_skill:server:all', function(src, cb)
    cb(exports[GetCurrentResourceName()]:All(src))
end)

QBCore.Commands.Add('skill', '내 직업 숙련도 보기', {}, false, function(src)
    TriggerClientEvent('bnd_skill:client:show', src)
end)
