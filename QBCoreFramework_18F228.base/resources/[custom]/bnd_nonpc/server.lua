-- 서버에서 게임이 저절로 만드는 사람 · 차를 아예 못 생기게 막아요 (OneSync)
-- 스크립트가 만든 것(업무 차량 · 지하철 · 일 NPC 등)은 그대로 둬요.
-- 1 랜덤 고정, 2 주차된 차, 3 순찰, 4 시나리오(벤치에 앉은 사람 · 헬기 등), 5 돌아다니는 사람/차
local BLOCK = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true }

AddEventHandler('entityCreating', function(entity)
    local pop = GetEntityPopulationType(entity)
    if BLOCK[pop] then CancelEvent() end
end)
