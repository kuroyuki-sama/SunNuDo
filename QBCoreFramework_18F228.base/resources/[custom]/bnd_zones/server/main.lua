-- 다른 모드에서 쓰기: exports['bnd_zones']:GetZoneName(x, y) → '데이비스'
exports('GetZone', function(x, y)
    local z = Config.ZoneAt(tonumber(x) or 0, tonumber(y) or 0)
    return { id = z.id, name = z.name, en = z.en }
end)
exports('GetZoneName', function(x, y)
    return Config.ZoneAt(tonumber(x) or 0, tonumber(y) or 0).name
end)
