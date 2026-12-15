-- 선누도 식당 사기 (게임 쪽): 카운터 [E] → 사기 · 주인 메뉴 · 손님 메뉴 (bnd_npc 대화창)
local QBCore = exports['qb-core']:GetCoreObject()
local shown, open = false, false

local function won(n) local s = tostring(math.floor(n or 0)) local r repeat s, r = s:gsub('^(%d+)(%d%d%d)', '%1,%2') until r == 0 return s .. '원' end
local function prompt(on) if on and not shown then exports['qb-core']:DrawText('[E] 카운터', 'left') shown = true elseif not on and shown then exports['qb-core']:HideText() shown = false end end

RegisterNetEvent('bnd_cook:client:counter', function(ri, c) if Config.Restaurants[ri] then Config.Restaurants[ri].counter = c end end)

local counter
local function talk(name, text, options, cb)
    open = true
    exports.bnd_npc:Talk({ name = name, text = text, options = options }, function(p) open = false cb(p) end)
end

-- 주인: 진열하기 (가방에 있는 식당 음식 → 개수 · 값)
local function stockMenu(ri, d)
    if #d.have == 0 then return QBCore.Functions.Notify('가방에 진열할 식당 음식이 없어요. 주방에서 먼저 요리해 주세요.', 'error') end
    local opts = {}
    for i, h in ipairs(d.have) do opts[#opts + 1] = { id = 'h' .. i, label = ('%s (가방 %d개)'):format(h.label, h.count), icon = 'store' } end
    opts[#opts + 1] = { id = 'back', label = '돌아가기', icon = 'back' }
    talk(d.label, '어떤 음식을 진열할까요?', opts, function(p)
        if p == 'back' then return counter(ri) end
        local h = p and d.have[tonumber(p:sub(2))]
        if not h then return end
        local r = exports['qb-input']:ShowInput({
            header = h.label .. ' 진열하기', submitText = '진열하기',
            inputs = {
                { text = ('개수 (가방 %d개)'):format(h.count), name = 'n', type = 'number', isRequired = true, default = h.count },
                { text = '1개 값 (원)', name = 'price', type = 'number', isRequired = true },
            },
        })
        if r and tonumber(r.n) and tonumber(r.price) then TriggerServerEvent('bnd_cook:server:stock', ri, h.item, tonumber(r.n), tonumber(r.price)) end
    end)
end

local function unstockMenu(ri, d)
    if #d.stock == 0 then return QBCore.Functions.Notify('진열한 음식이 없어요.', 'error') end
    local opts = {}
    for i, s in ipairs(d.stock) do opts[#opts + 1] = { id = 's' .. i, label = ('%s %d개 빼기'):format(s.label, s.count), icon = 'back' } end
    opts[#opts + 1] = { id = 'back', label = '돌아가기', icon = 'back' }
    talk(d.label, '어떤 음식을 뺄까요? 전부 가방으로 돌아와요.', opts, function(p)
        if p == 'back' then return counter(ri) end
        local s = p and d.stock[tonumber(p:sub(2))]
        if s then TriggerServerEvent('bnd_cook:server:unstock', ri, s.item) end
    end)
end

local function menuText(d)
    if #d.stock == 0 then return '지금 파는 음식이 없어요.' end
    local t = {}
    for _, s in ipairs(d.stock) do t[#t + 1] = ('%s %s (%d개)'):format(s.label, won(s.price), s.count) end
    return '오늘의 메뉴: ' .. table.concat(t, ' · ')
end

counter = function(ri)
    QBCore.Functions.TriggerCallback('bnd_cook:server:counter', function(d)
        if not d then return end
        if not d.owned then
            return talk(d.label, ('주인이 없는 식당이에요. %s에 살 수 있어요. 사면 주방에서 요리하고, 카운터에 진열해서 팔 수 있어요.'):format(won(d.price)), {
                { id = 'buy', label = ('%s에 식당 사기'):format(won(d.price)), icon = 'money' },
                { id = 'exit', label = '나가기', icon = 'exit' },
            }, function(p) if p == 'buy' then TriggerServerEvent('bnd_cook:server:buyPlace', ri) end end)
        end
        if d.mine then
            return talk(d.label .. ' · 주인', ('금고 %s · %s'):format(won(d.safe), menuText(d)), {
                { id = 'stock', label = '음식 진열하기', icon = 'store' },
                { id = 'unstock', label = '진열 빼기', icon = 'back' },
                { id = 'collect', label = ('금고 받기 (%s)'):format(won(d.safe)), icon = 'money', disabled = d.safe <= 0 },
                { id = 'sell', label = ('식당 팔기 (%s + 금고)'):format(won(d.sellBack)), icon = 'donate' },
                { id = 'exit', label = '나가기', icon = 'exit' },
            }, function(p)
                if p == 'stock' then stockMenu(ri, d)
                elseif p == 'unstock' then unstockMenu(ri, d)
                elseif p == 'collect' then TriggerServerEvent('bnd_cook:server:collect', ri)
                elseif p == 'sell' then
                    talk(d.label, ('정말 파시겠어요? %s + 금고 돈을 받아요. 되돌릴 수 없어요.'):format(won(d.sellBack)), {
                        { id = 'yes', label = '식당 팔기', icon = 'money' }, { id = 'back', label = '안 팔래요', icon = 'back' },
                    }, function(q) if q == 'yes' then TriggerServerEvent('bnd_cook:server:sellPlace', ri) elseif q == 'back' then counter(ri) end end)
                end
            end)
        end
        -- 손님
        local opts = {}
        for i, s in ipairs(d.stock) do opts[#opts + 1] = { id = 's' .. i, label = ('%s · %s (%d개 남음)'):format(s.label, won(s.price), s.count), icon = 'cart' } end
        opts[#opts + 1] = { id = 'exit', label = '나가기', icon = 'exit' }
        talk(d.label, ('%s 님의 식당이에요. %s'):format(d.ownerName or '', menuText(d)), opts, function(p)
            local s = p and p:sub(1, 1) == 's' and d.stock[tonumber(p:sub(2))]
            if s then TriggerServerEvent('bnd_cook:server:buyFood', ri, s.item) SetTimeout(600, function() counter(ri) end) end
        end)
    end, ri)
end

CreateThread(function()
    while true do
        local sleep = 800
        local near = nil
        if LocalPlayer.state.isLoggedIn and not open and not IsPedInAnyVehicle(PlayerPedId(), false) then
            local pos = GetEntityCoords(PlayerPedId())
            for ri, r in ipairs(Config.Restaurants or {}) do
                local c = r.price and r.counter
                if c then
                    local d = #(pos - vector3(c.x, c.y, c.z))
                    if d < 15.0 then
                        sleep = 0
                        DrawMarker(20, c.x, c.y, c.z + 0.1, 0, 0, 0, 0, 180.0, 0, 0.35, 0.35, 0.3, 61, 220, 132, 190, true, true, 2, false, nil, nil, false)
                        if d < Config.CounterDistance then near = ri end
                    end
                end
            end
        end
        if open and not exports.bnd_npc:IsTalking() then open = false end
        prompt(near ~= nil)
        if near and IsControlJustReleased(0, 38) then prompt(false) counter(near) end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(res) if res == GetCurrentResourceName() then prompt(false) end end)
