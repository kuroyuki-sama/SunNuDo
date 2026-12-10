local QBCore = exports['qb-core']:GetCoreObject()

-- 옷가게 · 미용실: 저장된 모습과 비교해서 바뀐 칸만큼 돈을 받고 저장해요 (서버가 직접 비교 · 계산)
local function changedKeys(old, new)
    local list = {}
    for key in pairs(Config.Prices) do
        local a, b = old[key], new[key]
        if type(b) == 'table' then
            local ai, at = a and a.item, a and a.texture
            if not a or ai ~= b.item or (at or 0) ~= (b.texture or 0) then list[#list + 1] = key end
        end
    end
    return list
end

QBCore.Functions.CreateCallback('bnd_creator:server:buy', function(src, cb, model, skinJson, allowed)
    local P = QBCore.Functions.GetPlayer(src)
    if not P then return cb(false, '다시 시도해 주세요.') end
    local ok, new = pcall(json.decode, skinJson or '')
    if not ok or type(new) ~= 'table' then return cb(false, '옷 정보가 올바르지 않아요.') end
    local cid = P.PlayerData.citizenid
    local row = MySQL.single.await('SELECT model, skin FROM playerskins WHERE citizenid = ? AND active = 1 LIMIT 1', { cid })
    local old = {}
    if row and row.skin then
        local ok2, t = pcall(json.decode, row.skin)
        if ok2 and type(t) == 'table' then old = t end
    end
    -- 가게에서 고칠 수 있는 칸만 바뀌었는지 (옷가게에서 얼굴을 바꾸지 못하게): 다른 칸은 원래 값으로 되돌려요
    local allow = {}
    for _, k in ipairs(type(allowed) == 'table' and allowed or {}) do allow[k] = true end
    for k, v in pairs(old) do
        if not allow[k] then new[k] = v end
    end
    local keys = changedKeys(old, new)
    local total = 0
    for _, k in ipairs(keys) do
        if allow[k] then total = total + (tonumber(Config.Prices[k]) or 0) end
    end
    if total > 0 then
        local paid = false
        if (P.PlayerData.money.cash or 0) >= total then paid = P.Functions.RemoveMoney('cash', total, 'bnd-clothes')
        elseif (P.PlayerData.money.bank or 0) >= total then paid = P.Functions.RemoveMoney('bank', total, 'bnd-clothes') end
        if not paid then return cb(false, ('돈이 모자라요. (%s원)'):format(tostring(total))) end
    end
    MySQL.query.await('DELETE FROM playerskins WHERE citizenid = ?', { cid })
    MySQL.insert.await('INSERT INTO playerskins (citizenid, model, skin, active) VALUES (?, ?, ?, 1)', { cid, tostring(model or (row and row.model) or ''), json.encode(new) })
    cb(true, total, #keys)
end)
