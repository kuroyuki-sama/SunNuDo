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
-- 주인이 생긴 사업장은 관리인 NPC 를 치우고, 폐업하면 다시 세워요
local function dropOwnedPeds()
    for _, s in ipairs(Config.Businesses) do
        if (States[s.id] or {}).owned and Peds[s.id] then
            if DoesEntityExist(Peds[s.id]) then DeleteEntity(Peds[s.id]) end
            Peds[s.id] = nil
        end
    end
end
RegisterNetEvent('bnd_business:client:states', function(s) States = s or {} refreshBlips() dropOwnedPeds() end)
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
        local who = #d.founders > 0 and ('창업 멤버: 나 · ' .. table.concat(d.founders, ' · ')) or '창업 멤버: 나 혼자'
        exports.bnd_npc:Panel({
            title = '사업체 설립', icon = 'store',
            desc = ('%s 사업장을 인수해서 합법 사업체를 세워요. (최대 8명)\n세운 뒤 직원 고용 · 직급 · 공지 · 공용 계좌는 휴대폰 [사업체] 앱(MDT)에서 관리해요.'):format(s.label),
            section = '사업체 설립 조건', rows = d.rows,
            info = who .. '\n' .. (d.party and ('함께할 사람은 파티에 넣고 관리인 근처로 데려오세요. 인수하면 파티원이 바로 직원이 돼요.') or ('함께할 사람을 관리인 근처로 데려오세요. 인수하면 바로 직원이 돼요.')) .. ('\n인수 비용 %s 은 현금 → 계좌 순서로 빠져요.'):format(won(d.cost)),
            input = { label = ('사업체 이름 (%d~%d글자)'):format(d.nameMin, d.nameMax), placeholder = '사업체 이름을 적어 주세요', max = d.nameMax },
            buttons = { { id = 'buy', label = '사업체 설립', primary = true }, { id = 'cancel', label = '취소' } },
        }, function(b, r)
            if b == 'buy' and r and r.input and r.input ~= '' then TriggerServerEvent('bnd_business:server:buy', s.id, r.input) end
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
            local owned = (States[s.id] or {}).owned
            if owned then
                d = 9999.0   -- 주인 있는 사업장: 관리인 없음 · 대화 안내도 없음
                if Peds[s.id] then if DoesEntityExist(Peds[s.id]) then DeleteEntity(Peds[s.id]) end Peds[s.id] = nil end
            end
            if d < 50.0 and not Peds[s.id] then
                -- 모델이 게임에 없으면 다음 후보로 (예전 's_m_m_chef_01' 은 없는 모델이라 관리인이 안 보였어요)
                local h
                for _, m in ipairs({ s.ped, 'a_m_y_business_02', 's_m_y_chef_01', 'a_m_m_business_01' }) do
                    if m and IsModelInCdimage(GetHashKey(m)) and IsModelAPed(GetHashKey(m)) then h = GetHashKey(m) break end
                end
                if h then RequestModel(h) end
                local t = GetGameTimer() + 5000
                while h and not HasModelLoaded(h) and GetGameTimer() < t do RequestModel(h) Wait(50) end
                if h and HasModelLoaded(h) then
                    -- 바닥 높이를 찾아서 세워요 (자리 z 가 바닥이든 서 있는 사람 높이든 땅에 묻히지 않게)
                    RequestCollisionAtCoord(s.hub.x, s.hub.y, s.hub.z)
                    local found, gz = false, 0.0
                    for _ = 1, 20 do
                        found, gz = GetGroundZFor_3dCoord(s.hub.x, s.hub.y, s.hub.z + 1.5, false)
                        if found then break end
                        Wait(50)
                    end
                    local z = (found and math.abs(gz - s.hub.z) < 3.0) and gz or (s.hub.z - 1.0)
                    local p = CreatePed(4, h, s.hub.x, s.hub.y, z, s.hub.w or 0.0, false, true)
                    SetEntityHeading(p, s.hub.w or 0.0)
                    FreezeEntityPosition(p, true) SetEntityInvincible(p, true) SetBlockingOfNonTemporaryEvents(p, true)
                    TaskStartScenarioInPlace(p, 'WORLD_HUMAN_CLIPBOARD', 0, true)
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
