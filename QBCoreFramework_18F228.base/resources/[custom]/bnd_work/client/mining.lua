-- client/mining.lua
-- 채광 미니게임 (스페이스바 타이밍). client/main.lua 의 BW.JobHooks 로 [E] 광석 캐기를 대신해요.

BW = BW or {}
BW.JobHooks = BW.JobHooks or {}

local Game = nil   -- 지금 하는 미니게임 { id, job, node, coords }

local function stopGame()
    SetNuiFocus(false, false)
    ClearPedTasks(PlayerPedId())
    BW.Busy = false
    Game = nil
end

-- 결과 (NUI 콜백은 한 번만 등록해요)
RegisterNUICallback('miningResult', function(data, cb)
    cb('ok')
    local g = Game
    if not g then return end
    stopGame()
    if data and data.success then
        TriggerServerEvent('bnd_work:server:done', g.id, g.coords)
        if g.node and BW.FinishNode then BW.FinishNode(g.id, g.node) end
    elseif data and data.cancel then
        BW.Notify('채광을 그만뒀어요.', 'primary', 2500)
    else
        BW.Notify('타이밍을 놓쳤어요. 다시 해 보세요.', 'error', 3000)
    end
end)

BW.JobHooks['mining'] = function(id, job, where, node)
    if Game or BW.Busy then return end
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    Game = { id = id, job = job, node = node, coords = { x = c.x, y = c.y, z = c.z } }
    BW.Busy = true
    if job.action.scenario then TaskStartScenarioInPlace(ped, job.action.scenario, 0, true) end
    local mg = job.action.minigame or {}
    SetNuiFocus(true, false)   -- 키보드만 (마우스 커서는 안 띄워요)
    SendNUIMessage({ action = 'openMinigame', game = 'mining', target = mg.target or 3, speed = mg.speed or 3 })
    -- 혹시 화면이 멈추면 30초 뒤 자동으로 풀어요
    local mine = Game
    SetTimeout(30000, function()
        if Game == mine then SendNUIMessage({ action = 'closeMinigame' }) stopGame() end
    end)
end

AddEventHandler('onResourceStop', function(r)
    if r == GetCurrentResourceName() and Game then SetNuiFocus(false, false) end
end)
