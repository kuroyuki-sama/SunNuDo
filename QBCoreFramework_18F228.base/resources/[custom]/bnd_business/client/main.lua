-- 선누도 사업체: 사업장 직원 NPC 에게 말 걸기 → 인수 창 (bnd_npc 설명 창)
local QBCore = exports['qb-core']:GetCoreObject()
local States = {}
local Peds, Blips = {}, {}
local prompt = false

local function refreshBlips()
    for id, b in pairs(Blips) do if DoesBlipExist(b) then RemoveBlip(b) end Blips[id] = nil end
    for _, s in ipairs(Config.Businesses) do
        local st = States[s.id] or {}
        local b = AddBlipForCoord(s.hub.x, s.hub.y, s.hub.z)
        SetBlipSprite(b, s.blip and s.blip.sprite or 93)
        SetBlipColour(b, st.owned and 2 or (s.blip and s.blip.colour or 47))
        SetBlipScale(b, 0.75)
        SetBlipAsShortRange(b, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(st.owned and (st.label or s.label) or ('[매물] ' .. (s.hubLabel or s.label)))
        EndTextCommandSetBlipName(b)
        Blips[s.id] = b
    end
end
RegisterNetEvent('bnd_business:client:states', function(s) States = s or {} refreshBlips() end)
local function applyHubs(h)
    for _, s in ipairs(Config.Businesses) do
        local v = h and h[s.id]
        if v and v.x then
            s.hub = vector4(v.x, v.y, v.z, v.w or 0.0)
            if Peds[s.id] then DeleteEntity(Peds[s.id]) Peds[s.id] = nil end   -- 다음 바퀴에 새 자리에 다시 세워요
        end
    end
    refreshBlips()
end
RegisterNetEvent('bnd_business:client:hubs', applyHubs)
CreateThread(function()
    Wait(2500)
    QBCore.Functions.TriggerCallback('bnd_business:server:states', function(s, h) States = s or {} applyHubs(h) end)
end)

local function won(n) return (tostring(math.floor(n or 0)):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')) .. '원' end

local function openBuy(s)
    QBCore.Functions.TriggerCallback('bnd_business:server:check', function(d)
        if not d then return end
        exports.bnd_npc:Panel({
            title = ('사업장 인수 · %s'):format(s.label), icon = 'store',
            desc = ('이 사업장을 인수하면 사장이 돼요. (최대 8명)\n직원 고용 · 계급 · 공지 · 채팅 · 공용 계좌는 휴대폰 [사업체] 앱에서 관리해요.'),
            section = '인수 조건', rows = d.rows,
            info = ('인수 비용 %s 은 현금 → 계좌 순서로 빠져요. 폐업하면 사업장은 다시 매물로 나와요.'):format(won(d.cost)),
            input = { label = ('사업체 이름 (%d~%d글자 · 비우면 "%s")'):format(d.nameMin, d.nameMax, s.label), placeholder = s.label, max = d.nameMax, required = false },
            buttons = { { id = 'buy', label = ('%s 에 인수'):format(won(d.cost)), primary = true }, { id = 'cancel', label = '취소' } },
        }, function(b, r)
            if b == 'buy' then TriggerServerEvent('bnd_business:server:buy', s.id, r and r.input or '') end
        end)
    end, s.id)
end

local function talk(s, ped)
    local st = States[s.id] or {}
    if st.owned then
        exports.bnd_npc:Talk({ ped = ped, name = s.label .. ' 직원', speech = false,
            text = ('여기는 %s 이에요. 사장님은 따로 계세요. (직원 %d명)'):format(st.label or s.label, st.count or 1),
            options = { { id = 'exit', label = '나가기', icon = 'exit' } } }, function() end)
        return
    end
    exports.bnd_npc:Talk({ ped = ped, name = s.label .. ' 관리인', speech = false,
        text = ('이 가게 지금 주인이 없어요. %s 이면 넘겨 드릴게요.'):format(won(Config.BusinessCost)),
        options = { { id = 'buy', label = '사업장 인수하기', icon = 'store' }, { id = 'exit', label = '나가기', icon = 'exit' } } }, function(id)
        if id == 'buy' then SetTimeout(250, function() openBuy(s) end) end
    end)
end

CreateThread(function()
    while true do
        local sleep = 1000
        local pos = GetEntityCoords(PlayerPedId())
        local near = nil
        for _, s in ipairs(Config.Businesses) do
            local hub = vector3(s.hub.x, s.hub.y, s.hub.z)
            local d = #(pos - hub)
            if d < 50.0 and not Peds[s.id] then
                local h = joaat(s.ped or 's_m_m_chef_01')
                RequestModel(h)
                local t = GetGameTimer() + 4000
                while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
                if HasModelLoaded(h) then
                    local p = CreatePed(4, h, s.hub.x, s.hub.y, s.hub.z - 1.0, s.hub.w or 0.0, false, true)
                    FreezeEntityPosition(p, true) SetEntityInvincible(p, true) SetBlockingOfNonTemporaryEvents(p, true)
                    SetModelAsNoLongerNeeded(h)
                    Peds[s.id] = p
                end
            elseif d > 70.0 and Peds[s.id] then
                DeleteEntity(Peds[s.id]) Peds[s.id] = nil
            end
            if d < 2.0 then near = s end
            if d < 15.0 then sleep = 0 end
        end
        local talking = GetResourceState('bnd_npc') == 'started' and (exports.bnd_npc:IsTalking() or exports.bnd_npc:IsPanelOpen())
        if near and not talking then
            if not prompt then exports['qb-core']:DrawText(((States[near.id] or {}).owned and '[E] 직원과 대화' or '[E] 사업장 관리인과 대화'), 'left') prompt = true end
            if IsControlJustReleased(0, 38) then exports['qb-core']:HideText() prompt = false talk(near, Peds[near.id]) end
        elseif prompt then
            exports['qb-core']:HideText() prompt = false
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    for _, p in pairs(Peds) do if DoesEntityExist(p) then DeleteEntity(p) end end
    for _, b in pairs(Blips) do if DoesBlipExist(b) then RemoveBlip(b) end end
    if prompt then exports['qb-core']:HideText() end
end)
