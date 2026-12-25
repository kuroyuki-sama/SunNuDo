-- 차량 부품 상점에서 파는 물건 목록 (값은 config.lua 에서 바꿔요 · 서버와 화면이 같이 써요)
function BndCatalog()
    local T, D, out = Config.Tire, Config.Door, {}
    out[#out + 1] = { item = T.NewItem, price = T.BuyPrice, max = T.MaxTires, cat = '타이어 · 차체', desc = '타이어 교체에 1개', tire = true }
    if D.Item then out[#out + 1] = { item = D.Item, price = D.Price, max = D.Max, cat = '타이어 · 차체', desc = '문 달기 · 교체에 1개' } end
    if Config.StandItem then out[#out + 1] = { item = Config.StandItem, price = Config.StandPrice, max = 1, cat = '타이어 · 차체', desc = '차를 띄우는 공구 · 계속 써요' } end
    for _, p in ipairs(Config.Engine.Parts) do out[#out + 1] = { item = p.item, price = p.price, max = p.max, cat = '엔진', desc = p.desc } end
    return out
end
