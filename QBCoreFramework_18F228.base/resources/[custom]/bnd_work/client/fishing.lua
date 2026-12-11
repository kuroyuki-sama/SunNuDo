-- client/fishing.lua
-- 낚시 미니게임 (스페이스바 연타). client/main.lua 의 BW.JobHooks 로 [E] 낚시하기를 대신해요.
--   1. 서버에 "낚시 시작" 을 물어봐요 (낚시터 · 낚싯대 · 가방 · 간격 확인, 시작 시각 기록)
--   2. 찌를 던지고 입질을 기다려요 (몇 초, 무작위)
--   3. 입질이 오면 제한 시간 안에 스페이스바를 연타해서 게이지를 채워요
--   4. 성공하면 서버에 알려요 (서버가 시작 기록 · 최소 시간 · 낚싯대를 다시 확인해요)

BW = BW or {}
BW.JobHooks = BW.JobHooks or {}

local QBCore = exports['qb-core']:GetCoreObject()
local Fish = nil   -- 지금 하는 낚시 { id, coords }

local function stopFish()
    SetNuiFocus(false, false)
    ClearPedTasks(PlayerPedId())
    BW.Busy = false
    Fish = nil
end

RegisterNUICallback('fishingResult', function(data, cb)
    cb('ok')
    local f = Fish
    if not f then return end
    stopFish()
    if data and data.success then
        TriggerServerEvent('bnd_work:server:done', f.id, f.coords)
    elseif data and data.cancel then
        BW.Notify('낚시를 그만뒀어요.', 'primary', 2500)
    else
        BW.Notify('물고기가 도망갔어요. 다시 던져 보세요.', 'error', 3000)
    end
end)

BW.JobHooks['fishing'] = function(id, job)
    if Fish or BW.Busy then return end
    BW.Busy = true
    QBCore.Functions.TriggerCallback('bnd_work:server:fishStart', function(ok, msg)
        if not ok then
            BW.Busy = false
            if msg then BW.Notify(msg, 'error', 5000) end
            return
        end
        local ped = PlayerPedId()
        local c = GetEntityCoords(ped)
        Fish = { id = id, coords = { x = c.x, y = c.y, z = c.z } }
        if job.action.scenario then TaskStartScenarioInPlace(ped, job.action.scenario, 0, true) end
        local mg = job.action.minigame or {}
        local w = mg.wait or { 3, 8 }
        SetNuiFocus(true, false)   -- 키보드만 (마우스 커서는 안 띄워요)
        SendNUIMessage({
            action = 'openMinigame', game = 'fishing',
            wait = math.random(w[1] * 10, w[2] * 10) / 10,   -- 서버 최소 시간보다 짧아지지 않게 w[1] 이상
            time = mg.time or 6, perPress = mg.perPress or 9, decay = mg.decay or 22,
        })
        -- 혹시 화면이 멈추면 40초 뒤 자동으로 풀어요
        local mine = Fish
        SetTimeout(40000, function()
            if Fish == mine then SendNUIMessage({ action = 'closeMinigame' }) stopFish() end
        end)
    end, id)
end

AddEventHandler('onResourceStop', function(r)
    if r == GetCurrentResourceName() and Fish then SetNuiFocus(false, false) end
end)
