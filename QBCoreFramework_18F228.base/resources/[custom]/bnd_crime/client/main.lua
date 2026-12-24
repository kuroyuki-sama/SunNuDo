local QBCore = exports['qb-core']:GetCoreObject()

local Shop, ShopPed, ShopBlip = nil, nil, nil
local Busy = false        -- 진행 막대 / 미니게임 중
local Hacking = false
local Current = nil       -- 지금 할 수 있는 행동
local PromptText = nil
local BrokenLocal = {}    -- 내가 뺀 바퀴 (같은 바퀴에 또 안내가 안 뜨게)

RegisterNetEvent('QBCore:Client:UpdateObject', function()
    QBCore = exports['qb-core']:GetCoreObject()
end)

local function hashes(list)
    local out = {}
    for i, name in ipairs(list) do out[i] = joaat(name) end
    return out
end
local MAILBOXES = hashes(Config.Mailbox.Models)
local ATMS = hashes(Config.Atm.Models)
local TRASH = hashes((Config.Trash or {}).Models or {})
-- 환경미화 일 하는 중에는 쓰레기통 [E] 를 안 띄워요 (서버도 막아요)
local function onGarbageJob()
    if GetResourceState('bnd_work') ~= 'started' then return false end
    local ok, job = pcall(function() return exports['bnd_work']:RouteJobId() end)
    return ok and job == 'garbage'
end
local WHEELS = {
    { bone = 'wheel_lf', index = 0 }, { bone = 'wheel_rf', index = 1 },
    { bone = 'wheel_lr', index = 4 }, { bone = 'wheel_rr', index = 5 },
}
local MECHANIC = { animDict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@', anim = 'machinic_loop_mechandplayer', flags = 1 }

-- 가방에 도구가 있는지 (먼저 확인하고, 없으면 시작도 안 해요. 서버가 한 번 더 확인해요)
local function hasTool(tools)
    if not tools or #tools == 0 then return true end
    local pd = QBCore.Functions.GetPlayerData() or {}
    for _, it in pairs(pd.items or {}) do
        for _, name in ipairs(tools) do
            if it and it.name == name and (it.amount or 1) > 0 then return true end
        end
    end
    return false
end

local function toolLabel(tools)
    local it = QBCore.Shared.Items[tools[1]]
    return it and it.label or tools[1]
end

local PROMPTS = {
    mailbox = '[E] 우편함 털기',
    atm = '[E] ATM 털기',
    tire = '[E] 타이어 빼기',
    chop = '[E] 차 분해해서 팔기',
    sell = '[E] 장물아비 (도구 사기)',
    trash = '[E] 쓰레기통 뒤지기',
}

--------------------------------------------------------------------------------
-- 도우미
--------------------------------------------------------------------------------
local function setPrompt(text)
    if PromptText == text then return end
    PromptText = text
    if text then exports['qb-core']:DrawText(text, 'left') else exports['qb-core']:HideText() end
end

local function coordsOf(entity)
    local c = GetEntityCoords(entity)
    return { x = c.x, y = c.y, z = c.z }
end

local function closestObject(models, pos, radius)
    local best, bestDist = nil, nil
    for _, hash in ipairs(models) do
        local obj = GetClosestObjectOfType(pos.x, pos.y, pos.z, radius, hash, false, false, false)
        if obj ~= 0 then
            local d = #(GetEntityCoords(obj) - pos)
            if not bestDist or d < bestDist then best, bestDist = obj, d end
        end
    end
    return best
end

local function nearestVehicle(pos, maxDist)
    local best, bestDist = nil, nil
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        local d = #(GetEntityCoords(veh) - pos)
        if d < maxDist and (not bestDist or d < bestDist) then best, bestDist = veh, d end
    end
    return best
end

local function emptyVehicle(veh)
    return IsVehicleSeatFree(veh, -1) and GetVehicleNumberOfPassengers(veh) == 0
end

local function wheelTarget(pos)
    local veh = nearestVehicle(pos, 5.0)
    if not veh or not emptyVehicle(veh) or not NetworkGetEntityIsNetworked(veh) then return nil end
    local class = GetVehicleClass(veh)
    if class == 8 or class >= 13 then return nil end -- 오토바이, 자전거, 배, 비행기, 긴급차 등은 제외
    local netId = VehToNet(veh)
    for _, w in ipairs(WHEELS) do
        local bone = GetEntityBoneIndexByName(veh, w.bone)
        if bone ~= -1 and not BrokenLocal[netId .. ':' .. w.index] then
            if #(GetWorldPositionOfEntityBone(veh, bone) - pos) < 1.3 then
                return { kind = 'tire', veh = veh, netId = netId, wheel = w.index }
            end
        end
    end
    return nil
end

local function chopTarget(pos)
    if not Shop or #(pos - vector3(Shop.x, Shop.y, Shop.z)) > Config.Shop.radius then return nil end
    local veh = nearestVehicle(pos, 4.0)
    if not veh or not emptyVehicle(veh) then return nil end
    local class = GetVehicleClass(veh)
    if class > 12 then
        local m = GetEntityModel(veh)
        for name in pairs(Config.CarTheft.JobModels or {}) do if joaat(name) == m then return { kind = 'chop', veh = veh, class = class } end end   -- 공공 직업 차
        return nil
    end
    return { kind = 'chop', veh = veh, class = class }
end

local function takeControl(entity)
    local timeout = GetGameTimer() + 1500
    NetworkRequestControlOfEntity(entity)
    while not NetworkHasControlOfEntity(entity) and GetGameTimer() < timeout do
        Wait(50)
        NetworkRequestControlOfEntity(entity)
    end
    return NetworkHasControlOfEntity(entity)
end

local function progress(name, label, seconds, animation, onDone, onCancel)
    Busy = true
    QBCore.Functions.Progressbar(name, label, seconds * 1000, false, true, {
        disableMovement = true, disableCarMovement = true, disableMouse = false, disableCombat = true,
    }, animation, {}, {}, function()
        ClearPedTasks(PlayerPedId())
        Busy = false
        onDone()
    end, function()
        ClearPedTasks(PlayerPedId())
        Busy = false
        if onCancel then onCancel() end
    end)
end

--------------------------------------------------------------------------------
-- 드릴 손에 들기 (가방에서 드릴 사용 → 들기 · 한 번 더 → 넣기)
--------------------------------------------------------------------------------
local DrillObj = nil
local function holdingDrill() return DrillObj ~= nil and DoesEntityExist(DrillObj) end
local function dropDrill(silent)
    if DrillObj and DoesEntityExist(DrillObj) then DeleteEntity(DrillObj) end
    if DrillObj and not silent then QBCore.Functions.Notify('드릴을 가방에 넣었어요.', 'primary') end
    DrillObj = nil
    TriggerServerEvent('bnd_crime:server:holdDrill', false)
end
RegisterNetEvent('bnd_crime:client:toggleDrill', function()
    if holdingDrill() then return dropDrill() end
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) then return QBCore.Functions.Notify('차 안에서는 못 들어요.', 'error') end
    local h = joaat(Config.Atm.DrillProp or 'hei_prop_heist_drill')
    RequestModel(h)
    local t = GetGameTimer() + 4000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
    if not HasModelLoaded(h) then return end
    SetCurrentPedWeapon(ped, joaat('WEAPON_UNARMED'), true)
    local c = GetEntityCoords(ped)
    DrillObj = CreateObject(h, c.x, c.y, c.z, true, true, false)
    AttachEntityToEntity(DrillObj, ped, GetPedBoneIndex(ped, 57005), 0.14, 0.0, -0.01, 90.0, -90.0, 180.0, true, true, false, true, 1, true)
    SetModelAsNoLongerNeeded(h)
    TriggerServerEvent('bnd_crime:server:holdDrill', true)
    QBCore.Functions.Notify('드릴을 손에 들었어요. ATM 앞에서 [E] · 다시 사용하면 넣어요.', 'success')
end)
-- 드릴이 가방에서 없어지거나 차를 타면 내려놔요
CreateThread(function()
    while true do
        Wait(1000)
        if holdingDrill() then
            local ped = PlayerPedId()
            if IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) or not hasTool({ 'drill' }) then dropDrill(true) end
        end
    end
end)

--------------------------------------------------------------------------------
-- 스킬 체크 미니게임 (html/hack.html #skill): 바늘이 파란 칸에 있을 때 W 또는 S
--------------------------------------------------------------------------------
local SkillCb = nil
function skillCheck(cfg, cb)
    if SkillCb then return end
    SkillCb = cb
    Busy = true
    local ped = PlayerPedId()
    TaskStartScenarioInPlace(ped, 'PROP_HUMAN_BUM_BIN', 0, true)
    SetNuiFocus(true, false)   -- 키보드만 (커서 없음)
    SendNUIMessage({ action = 'skill', rounds = cfg.Rounds or 3, speed = cfg.Speed or 1.15, zone = cfg.Zone or 42 })
    -- 혹시 화면이 답을 안 보내면 15초 뒤 실패로 풀어요 (화면 멈춤 방지)
    local mine = cb
    SetTimeout(15000, function()
        if SkillCb == mine then
            SkillCb = nil Busy = false
            SetNuiFocus(false, false)
            SendNUIMessage({ action = 'skillClose' })
            ClearPedTasks(PlayerPedId())
            mine(false)
        end
    end)
end
RegisterNUICallback('skillResult', function(data, cb)
    cb('ok')
    local f = SkillCb
    SkillCb = nil
    Busy = false
    SetNuiFocus(false, false)
    ClearPedTasks(PlayerPedId())
    if f then f(type(data) == 'table' and data.ok == true) end
end)

--------------------------------------------------------------------------------
-- 행동
--------------------------------------------------------------------------------
local function doActionNow(a)
    if a.kind == 'sell' then
        local menu = { { header = '🕶️ 장물아비', isMenuHeader = true } }
        if Config.Tire.Enabled then
            menu[#menu + 1] = { header = '타이어 팔기', txt = '들고 있는 타이어를 전부 팔아요', params = { isServer = true, event = 'bnd_crime:server:sellTires' } }
        end
        for i, t in ipairs(Config.ToolShop or {}) do
            menu[#menu + 1] = { header = t.label, txt = ('현금 %s원'):format(tostring(t.price):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')), params = { isServer = true, event = 'bnd_crime:server:buyTool', args = i } }
        end
        exports['qb-menu']:openMenu(menu)
    elseif a.kind == 'mailbox' then
        if not hasTool(Config.Mailbox.Tools) then return QBCore.Functions.Notify(toolLabel(Config.Mailbox.Tools) .. ' 가 있어야 우편함을 딸 수 있어요. (장물아비에게서 살 수 있어요)', 'error') end
        local hw = Config.Mailbox.HoldWeapon
        if hw and hw ~= '' and GetSelectedPedWeapon(PlayerPedId()) ~= joaat(hw) then return QBCore.Functions.Notify('쇠지렛대를 손에 들고 있어야 우편함을 딸 수 있어요.', 'error') end
        local where = coordsOf(a.obj)
        local function rummage()
            progress('bnd_crime_mail', '우편함 뒤지는 중...', Config.Mailbox.Seconds, { task = 'PROP_HUMAN_BUM_BIN' }, function()
                TriggerServerEvent('bnd_crime:server:mailbox', where)
            end)
        end
        if not Config.Mailbox.Skill then return rummage() end
        skillCheck(Config.Mailbox.Skill, function(ok)
            TriggerServerEvent('bnd_crime:server:mailSkill', ok)
            if ok then rummage() else QBCore.Functions.Notify('자물쇠 따기에 실패했어요. 다시 해 보세요.', 'error') end
        end)
    elseif a.kind == 'atm' then
        if Config.Atm.Tools and not hasTool(Config.Atm.Tools) then return QBCore.Functions.Notify(toolLabel(Config.Atm.Tools) .. ' 이 있어야 ATM 을 뚫을 수 있어요. (뒷골목 장물아비에게서 살 수 있어요)', 'error') end
        if Config.Atm.HoldDrill and not holdingDrill() then return QBCore.Functions.Notify('드릴을 손에 들고 있어야 ATM 을 뚫을 수 있어요. (가방에서 드릴 사용)', 'error') end
        TriggerServerEvent('bnd_crime:server:atmStart', coordsOf(a.obj))
    elseif a.kind == 'trash' then
        local where = coordsOf(a.obj)
        progress('bnd_crime_trash', '쓰레기통 뒤지는 중...', Config.Trash.Seconds or 5, { task = 'PROP_HUMAN_BUM_BIN' }, function()
            TriggerServerEvent('bnd_crime:server:trash', where)
        end)
    elseif a.kind == 'tire' then
        if not hasTool(Config.Tire.Tools) then return QBCore.Functions.Notify(toolLabel(Config.Tire.Tools) .. ' 가 있어야 타이어를 뺄 수 있어요. (장물아비에게서 살 수 있어요)', 'error') end
        progress('bnd_crime_tire', '타이어 빼는 중...', Config.Tire.Seconds, MECHANIC, function()
            if not DoesEntityExist(a.veh) or not emptyVehicle(a.veh) then
                return QBCore.Functions.Notify('차가 움직였어요.', 'error')
            end
            if not takeControl(a.veh) then
                return QBCore.Functions.Notify('타이어가 꽉 끼어서 안 빠져요. 다시 해 보세요.', 'error')
            end
            BreakOffVehicleWheel(a.veh, a.wheel, false, true, true, false)
            BrokenLocal[a.netId .. ':' .. a.wheel] = true
            TriggerServerEvent('bnd_crime:server:tire', a.netId, a.wheel)
        end)
    elseif a.kind == 'chop' then
        progress('bnd_crime_chop', '차 분해하는 중...', Config.CarTheft.Seconds, MECHANIC, function()
            if not DoesEntityExist(a.veh) then return end
            TriggerServerEvent('bnd_crime:server:chop', VehToNet(a.veh), a.class)
        end)
    end
end

-- 범죄는 시작하기 전에 시민 업무 중인지 서버에 먼저 물어봐요 (업무 중이면 시작도 안 해요)
local CRIMES = { mailbox = true, atm = true, tire = true, chop = true }
local function doAction(a)
    if not CRIMES[a.kind] then return doActionNow(a) end
    QBCore.Functions.TriggerCallback('bnd_crime:server:canCrime', function(ok, msg)
        if not ok then return QBCore.Functions.Notify(msg or '지금은 할 수 없어요.', 'error') end
        doActionNow(a)
    end)
end

--------------------------------------------------------------------------------
-- 주변 살피기 (0.4초마다) + 키 입력 (매 프레임)
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local found = nil
        local ped = PlayerPedId()
        if not Busy and not IsPedInAnyVehicle(ped, false) and not IsEntityDead(ped) then
            local pos = GetEntityCoords(ped)
            if Shop and #(pos - vector3(Shop.x, Shop.y, Shop.z)) < 2.0 then found = { kind = 'sell' } end
            if not found and Config.CarTheft.Enabled then found = chopTarget(pos) end
            if not found and Config.Atm.Enabled then
                local obj = closestObject(ATMS, pos, 1.2)
                if obj then found = { kind = 'atm', obj = obj } end
            end
            if not found and Config.Mailbox.Enabled then
                local obj = closestObject(MAILBOXES, pos, 1.3)
                if obj then found = { kind = 'mailbox', obj = obj } end
            end
            if not found and Config.Tire.Enabled then found = wheelTarget(pos) end
            if not found and (Config.Trash or {}).Enabled ~= false and #TRASH > 0 and not onGarbageJob() then
                local obj = closestObject(TRASH, pos, 1.6)
                if obj then found = { kind = 'trash', obj = obj } end
            end
        end
        Current = found
        Wait(400)
    end
end)

CreateThread(function()
    while true do
        if Current and not Busy then
            setPrompt(PROMPTS[Current.kind])
            if IsControlJustReleased(0, 38) then
                local a = Current
                Current = nil
                setPrompt(nil)
                doAction(a)
                Wait(500)
            end
            Wait(0)
        else
            setPrompt(nil)
            Wait(200)
        end
    end
end)

--------------------------------------------------------------------------------
-- ATM 해킹 미니게임 (html/hack.html)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_crime:client:atmHack', function(seq, showSeconds, inputSeconds)
    if Hacking then return end
    Hacking = true
    Busy = true
    TaskStartScenarioInPlace(PlayerPedId(), 'PROP_HUMAN_ATM', 0, true)
    SetNuiFocus(true, false)
    SendNUIMessage({ action = 'hack', seq = seq, show = showSeconds, seconds = inputSeconds })
end)

RegisterNUICallback('hackResult', function(data, cb)
    if Hacking then
        Hacking = false
        Busy = false
        SetNuiFocus(false, false)
        ClearPedTasks(PlayerPedId())
        local inputs = type(data) == 'table' and type(data.inputs) == 'table' and data.inputs or {}
        TriggerServerEvent('bnd_crime:server:atmHackResult', inputs)
    end
    cb({ ok = true })
end)

RegisterNetEvent('bnd_crime:client:atmLoot', function(seconds, drilling)
    local anim = drilling and { animDict = 'anim@heists@fleeca_bank@drilling', anim = 'drill_straight_idle', flags = 1 } or { task = 'PROP_HUMAN_ATM' }
    progress('bnd_crime_atm', drilling and 'ATM 을 드릴로 뚫는 중...' or 'ATM 에서 현금 빼는 중...', seconds, anim, function()
        TriggerServerEvent('bnd_crime:server:atmLoot')
    end, function()
        TriggerServerEvent('bnd_crime:server:atmCancel')
    end)
end)

--------------------------------------------------------------------------------
-- 경찰 신고 알림 (근무 중인 경찰에게만 와요)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_crime:client:alert', function(title, msg, coords)
    PlaySoundFrontend(-1, 'Event_Start_Text', 'GTAO_FM_Events_Soundset', true)
    QBCore.Functions.Notify(('[신고] %s · %s'):format(title, msg), 'error', 10000)
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, 161)
    SetBlipColour(blip, 1)
    SetBlipScale(blip, 1.1)
    SetBlipAsShortRange(blip, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('신고: ' .. title)
    EndTextCommandSetBlipName(blip)
    SetTimeout(Config.AlertSeconds * 1000, function() RemoveBlip(blip) end)
end)

--------------------------------------------------------------------------------
-- 장물아비 NPC
--------------------------------------------------------------------------------
local function deleteShopPed()
    if ShopPed and DoesEntityExist(ShopPed) then DeleteEntity(ShopPed) end
    ShopPed = nil
end

local function applyShop(s)
    deleteShopPed()
    if ShopBlip then RemoveBlip(ShopBlip) ShopBlip = nil end
    Shop = s
    if Shop and Config.Shop.blip then
        ShopBlip = AddBlipForCoord(Shop.x, Shop.y, Shop.z)
        SetBlipSprite(ShopBlip, 380)
        SetBlipColour(ShopBlip, 1)
        SetBlipScale(ShopBlip, 0.8)
        SetBlipAsShortRange(ShopBlip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName('폐차장')
        EndTextCommandSetBlipName(ShopBlip)
    end
end

RegisterNetEvent('bnd_crime:client:shop', applyShop)

CreateThread(function()
    Wait(1500)
    QBCore.Functions.TriggerCallback('bnd_crime:server:getShop', applyShop)
    while true do
        if Shop then
            local d = #(GetEntityCoords(PlayerPedId()) - vector3(Shop.x, Shop.y, Shop.z))
            if d < 60.0 and not ShopPed then
                local model = joaat(Config.Shop.model)
                RequestModel(model)
                local timeout = GetGameTimer() + 5000
                while not HasModelLoaded(model) and GetGameTimer() < timeout do Wait(10) end
                if HasModelLoaded(model) then
                    ShopPed = CreatePed(4, model, Shop.x, Shop.y, Shop.z - 1.0, Shop.h or 0.0, false, true)
                    SetModelAsNoLongerNeeded(model)
                    FreezeEntityPosition(ShopPed, true)
                    SetEntityInvincible(ShopPed, true)
                    SetBlockingOfNonTemporaryEvents(ShopPed, true)
                    TaskStartScenarioInPlace(ShopPed, 'WORLD_HUMAN_SMOKING', 0, true)
                end
            elseif d > 80.0 and ShopPed then
                deleteShopPed()
            end
        end
        Wait(1000)
    end
end)

--------------------------------------------------------------------------------
-- 뒷골목 장물아비 (지도에 안 나와요 · 대화 화면으로 드릴 · 쇠지렛대 팔기)
--------------------------------------------------------------------------------
local Alley, AlleyPed, AlleyPrompt = nil, nil, false
local function deleteAlleyPed() if AlleyPed and DoesEntityExist(AlleyPed) then DeleteEntity(AlleyPed) end AlleyPed = nil end

-- 쓰레기통 쪽지를 찾은 캐릭터: 장물아비 위치가 지도에 계속 찍혀요
local Known, AlleyBlip = false, nil
local function refreshAlleyBlip()
    if AlleyBlip and DoesBlipExist(AlleyBlip) then RemoveBlip(AlleyBlip) end
    AlleyBlip = nil
    if not Known or not Alley then return end
    local B = (Config.Alley or {}).blip or {}
    AlleyBlip = AddBlipForCoord(Alley.x, Alley.y, Alley.z)
    SetBlipSprite(AlleyBlip, B.sprite or 66) SetBlipColour(AlleyBlip, B.colour or 1) SetBlipScale(AlleyBlip, B.scale or 0.8)
    SetBlipAsShortRange(AlleyBlip, false)   -- 쪽지를 찾은 뒤엔 멀리서도 계속 보여요
    BeginTextCommandSetBlipName('STRING') AddTextComponentSubstringPlayerName(B.name or '뒷골목 장물아비') EndTextCommandSetBlipName(AlleyBlip)
end
RegisterNetEvent('bnd_crime:client:alley', function(a) deleteAlleyPed() Alley = a refreshAlleyBlip() end)
RegisterNetEvent('bnd_crime:client:alleyClue', function(a, route)
    Alley = a Known = true refreshAlleyBlip()
    if route then SetNewWaypoint(a.x + 0.0, a.y + 0.0) end
end)
local function fetchAlley()
    QBCore.Functions.TriggerCallback('bnd_crime:server:getAlley', function(a, known) Alley = a Known = known == true refreshAlleyBlip() end)
end
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() Wait(1500) fetchAlley() end)
RegisterNetEvent('QBCore:Client:OnPlayerUnload', function() Known = false refreshAlleyBlip() end)

local function wonText(n) return (tostring(n):reverse():gsub('(%d%d%d)', '%1,'):reverse():gsub('^,', '')) .. '원' end
local function talkAlley()
    local A = Config.Alley
    local cur = A.currency == 'dirty' and '검은돈' or '현금'
    local function opts()
        local o = {}
        for i, t in ipairs(A.Items or {}) do o[#o + 1] = { id = 'it' .. i, label = ('%s · %s %s'):format(t.label, cur, wonText(t.price)), icon = 'cart' } end
        o[#o + 1] = { id = 'exit', label = '나가기', icon = 'exit' }
        return o
    end
    if GetResourceState('bnd_npc') ~= 'started' then
        local menu = { { header = A.name or '수상한 남자', isMenuHeader = true } }
        for i, t in ipairs(A.Items or {}) do menu[#menu + 1] = { header = t.label, txt = cur .. ' ' .. wonText(t.price), params = { isServer = true, event = 'bnd_crime:server:buyAlley', args = i } } end
        return exports['qb-menu']:openMenu(menu)
    end
    exports.bnd_npc:Talk({ ped = AlleyPed, name = A.name or '수상한 남자', text = A.greeting or '뭘 찾아?', speech = false, options = opts() }, function(id)
        local i = tonumber(tostring(id or ''):match('^it(%d+)$'))
        if i then
            TriggerServerEvent('bnd_crime:server:buyAlley', i)
            exports.bnd_npc:Say('...조용히 가져가. 어디서 샀는지는 잊어버리고.', opts())
            return true
        end
    end)
end

CreateThread(function()
    if (Config.Alley or {}).Enabled == false then return end
    Wait(2000)
    fetchAlley()
    while true do
        local sleep = 1000
        if Alley then
            local pos = GetEntityCoords(PlayerPedId())
            local d = #(pos - vector3(Alley.x, Alley.y, Alley.z))
            if d < 60.0 and not AlleyPed then
                local model = joaat(Config.Alley.model)
                RequestModel(model)
                local timeout = GetGameTimer() + 5000
                while not HasModelLoaded(model) and GetGameTimer() < timeout do Wait(10) end
                if HasModelLoaded(model) then
                    local z = Alley.z - 1.0
                    local okG, gz = GetGroundZFor_3dCoord(Alley.x + 0.0, Alley.y + 0.0, Alley.z + 1.0, false)
                    if okG and math.abs(gz - z) < 3.0 then z = gz end
                    AlleyPed = CreatePed(4, model, Alley.x, Alley.y, z, Alley.h or 0.0, false, true)
                    SetModelAsNoLongerNeeded(model)
                    FreezeEntityPosition(AlleyPed, true)
                    SetEntityInvincible(AlleyPed, true)
                    SetBlockingOfNonTemporaryEvents(AlleyPed, true)
                    TaskStartScenarioInPlace(AlleyPed, 'WORLD_HUMAN_LEANING', 0, true)
                end
            elseif d > 80.0 and AlleyPed then
                deleteAlleyPed()
            end
            if d < 2.2 and not (GetResourceState('bnd_npc') == 'started' and exports.bnd_npc:IsTalking()) then
                sleep = 0
                if not AlleyPrompt then exports['qb-core']:DrawText('[E] 수상한 남자에게 말 걸기', 'left') AlleyPrompt = true end
                if IsControlJustReleased(0, 38) then
                    exports['qb-core']:HideText() AlleyPrompt = false
                    talkAlley()
                end
            elseif AlleyPrompt then
                exports['qb-core']:HideText() AlleyPrompt = false
            elseif d < 10.0 then
                sleep = 200
            end
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    deleteAlleyPed()
    if AlleyBlip and DoesBlipExist(AlleyBlip) then RemoveBlip(AlleyBlip) end
    if AlleyPrompt then exports['qb-core']:HideText() end
    deleteShopPed()
    setPrompt(nil)
    if Hacking or SkillCb then SetNuiFocus(false, false) end
    if DrillObj and DoesEntityExist(DrillObj) then DeleteEntity(DrillObj) end
end)
