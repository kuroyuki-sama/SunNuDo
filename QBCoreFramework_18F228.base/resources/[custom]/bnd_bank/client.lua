local QBCore = exports['qb-core']:GetCoreObject()

local point = nil
local ped = nil
local prompt = nil
local menuBusy = false
local creating = false

local function v3(p) return vector3(p.x, p.y, p.z) end

-- 1234567 → "1,234,567" (Lua string.format 은 '%,d' 를 못 써요. 쓰면 오류로 메뉴가 멈춰요)
local function comma(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    local sign, digits = s:match('^(-?)(%d+)$')
    if not digits then return s end
    return sign .. digits:reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')
end

local function notify(text, typ)
    QBCore.Functions.Notify(text, typ or 'primary')
end

local function hidePrompt()
    if prompt then
        prompt = nil
        exports['qb-core']:HideText()
    end
end

local function showPrompt(text)
    if prompt ~= text then
        prompt = text
        exports['qb-core']:DrawText(text, 'left')
    end
end

local function loadModel(model)
    local h = GetHashKey(model)
    if not IsModelValid(h) then return nil end
    RequestModel(h)
    local limit = GetGameTimer() + 5000
    while not HasModelLoaded(h) and GetGameTimer() < limit do Wait(10) end
    if not HasModelLoaded(h) then return nil end
    return h
end

local function deletePed()
    if ped and DoesEntityExist(ped) then
        DeleteEntity(ped)
    end
    ped = nil
end

local function spawnPed()
    if creating or ped or not point then return end
    creating = true
    local h = loadModel(Config.NpcModel)
    if not h then
        creating = false
        return
    end

    local p = point
    ped = CreatePed(4, h, p.x, p.y, p.z - 1.0, p.w or 0.0, false, false)
    SetEntityAsMissionEntity(ped, true, true)
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedFleeAttributes(ped, 0, false)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_IMPATIENT', 0, true)
    SetModelAsNoLongerNeeded(h)
    creating = false
end

local function captureText(title, defaultText)
    AddTextEntry('BND_BANK_AMOUNT', title or '금액을 입력해 주세요.')
    DisplayOnscreenKeyboard(1, 'BND_BANK_AMOUNT', '', tostring(defaultText or ''), '', '', '', Config.AmountDigits)
    local state = UpdateOnscreenKeyboard()
    while state == 0 do
        Wait(0)
        state = UpdateOnscreenKeyboard()
    end
    if state ~= 1 then return nil end
    local text = GetOnscreenKeyboardResult()
    if not text then return nil end
    text = tostring(text):gsub('[,%s]', '')
    local n = tonumber(text)
    if not n then return nil end
    return math.floor(n)
end

local function bankMenu()
    if menuBusy or not point or not ped or not DoesEntityExist(ped) then return end
    menuBusy = true
    QBCore.Functions.TriggerCallback('bnd_bank:server:balance', function(ok, cash, bank)
        if not ok then
            menuBusy = false
            return notify('은행 창구 근처에서만 이용할 수 있어요.', 'error')
        end

        local text = ('현금 %s원 · 계좌 %s원이에요. 어떤 은행 업무를 도와드릴까요?'):format(
            comma(cash),
            comma(bank)
        )

        exports.bnd_npc:Talk({
            ped = ped,
            name = '선누도 은행 직원',
            text = text,
            options = {
                { id = 'deposit', label = '현금 입금', icon = 'money' },
                { id = 'withdraw', label = '현금 출금', icon = 'money' },
                { id = 'balance', label = '잔액 확인', icon = 'info' },
                { id = 'back', label = '시청 업무로 돌아가기', icon = 'back' },
                { id = 'exit', label = '닫기', icon = 'exit' },
            },
        }, function(id)
            menuBusy = false
            if id == 'back' then
                SetTimeout(150, function()
                    if point and ped and DoesEntityExist(ped) then openCityHallMenu() end
                end)
                return
            end
            if id == 'exit' then return end
            if id == 'balance' then
                return notify(('현금 %s원 / 계좌 %s원'):format(
                    comma(cash),
                    comma(bank)
                ), 'primary')
            end

            local title = id == 'deposit' and '입금할 금액을 입력하세요.' or '출금할 금액을 입력하세요.'
            -- bnd_npc가 먼저 포커스를 내려놓고 닫힌 뒤 키보드를 열어야 입력이 먹혀요.
            SetTimeout(220, function()
                local amount = captureText(title)
                if not amount or amount <= 0 then
                    return notify('금액을 올바르게 입력해 주세요.', 'error')
                end
                TriggerServerEvent('bnd_bank:server:money', id, amount)
            end)
        end)
    end)
end

function openCityHallMenu()
    if menuBusy or not point or not ped or not DoesEntityExist(ped) then return end
    menuBusy = true
    exports.bnd_npc:Talk({
        ped = ped,
        name = Config.NpcName,
        text = '어서 오세요. 어떤 시청 업무를 도와드릴까요?',
        options = {
            { id = 'bank', label = '은행 업무 보기', icon = 'money' },
            { id = 'rep', label = '평판 확인하기', icon = 'id' },
            { id = 'license', label = '면허 업무', icon = 'car' },
            { id = 'business', label = '사업·영업 업무', icon = 'job' },
            { id = 'notice', label = '시청 공지 보기', icon = 'info' },
            { id = 'exit', label = '나가기', icon = 'exit' },
        },
    }, function(id)
        menuBusy = false
        if id == 'exit' then return end
        if id == 'rep' then
            return SetTimeout(180, function()
                if GetResourceState('bnd_underground') ~= 'started' then return notify('지금은 평판을 확인할 수 없어요.', 'error') end
                QBCore.Functions.TriggerCallback('bnd_ug:server:myRep', function(r)
                    if not r then return notify('평판을 불러오지 못했어요.', 'error') end
                    local bar = {}
                    for i = 1, r.count do bar[#bar + 1] = (i == r.idx) and '●' or '○' end
                    exports.bnd_npc:Talk({
                        ped = ped, name = Config.NpcName,
                        text = ('확인해 드릴게요.\n\n지금 평판은 [%s] · %s 예요.\n극악 %s 존경\n신분 등급: %d등급 시민'):format(r.name, r.title, table.concat(bar, ' '), r.class),
                        options = { { id = 'back', label = '다른 업무 보기', icon = 'info' }, { id = 'exit', label = '나가기', icon = 'exit' } },
                    }, function(o)
                        if o == 'back' then SetTimeout(180, openCityHallMenu) end
                    end)
                end)
            end)
        end
        if id == 'bank' then
            SetTimeout(180, function()
                if point and ped and DoesEntityExist(ped) then bankMenu() end
            end)
            return
        end
        SetTimeout(180, function()
            local labels = {
                license = '면허 업무는 준비 중이에요.',
                business = '사업·영업 업무는 준비 중이에요.',
                notice = '시청 공지 기능은 준비 중이에요.',
            }
            if labels[id] then notify(labels[id], 'primary') end
        end)
    end)
end

RegisterNetEvent('bnd_bank:client:open', function()
    openCityHallMenu()
end)

RegisterNetEvent('bnd_bank:client:point', function(p)
    point = p
    deletePed()
end)

RegisterNetEvent('bnd_bank:client:capturePoint', function()
    TriggerServerEvent('bnd_bank:server:capturePoint')
end)

RegisterNetEvent('bnd_bank:client:result', function(message)
    notify(message, 'success')
end)

CreateThread(function()
    Wait(1200)
    if Config.Ipl then RequestIpl(Config.Ipl) end
    TriggerServerEvent('bnd_bank:server:pointRequest')
end)

CreateThread(function()
    while true do
        local sleep = 700
        if point and LocalPlayer.state.isLoggedIn then
            local player = PlayerPedId()
            local pos = GetEntityCoords(player)
            local dist = #(pos - v3(point))

            if dist < Config.DrawDistance then
                sleep = 0
                if not ped then spawnPed() end
                if dist < Config.InteractDistance and not IsPedInAnyVehicle(player, false) then
                    showPrompt('[E] 시청 업무 보기')
                    if IsControlJustReleased(0, 38) and not exports.bnd_npc:IsTalking() then
                        hidePrompt()
                        openCityHallMenu()
                    end
                else
                    hidePrompt()
                end
            else
                hidePrompt()
                if ped then deletePed() end
            end
        else
            hidePrompt()
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    hidePrompt()
    if exports.bnd_npc:IsTalking() then exports.bnd_npc:Close() end
    deletePed()
end)
