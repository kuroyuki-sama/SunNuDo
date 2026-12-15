local QBCore = exports['qb-core']:GetCoreObject()

-- 금액 읽기 쉽게: 25000원 → 25,000원
local function commas(s)
    return (tostring(s):gsub('(%d+)원', function(n)
        local r = n:reverse():gsub('(%d%d%d)', '%1,'):reverse()
        if r:sub(1, 1) == ',' then r = r:sub(2) end
        return r .. '원'
    end))
end


RegisterNetEvent('QBCore:Client:UpdateObject', function()
    QBCore = exports['qb-core']:GetCoreObject()
end)

-- 클라이언트 파일끼리 나눠 쓰는 전역 테이블
BNDC = BNDC or {}
BNDC.InChase = false

--------------------------------------------------------------------------------
-- 화면 안내 문구 (qb-core DrawText 하나를 여러 기능이 같이 써서 정리용)
--------------------------------------------------------------------------------
local promptOwner, promptText = nil, nil

function BNDC.ShowPrompt(owner, text, position)
    if promptOwner == owner and promptText == text then return end
    exports['qb-core']:DrawText(text, position or 'left')
    promptOwner, promptText = owner, text
end

function BNDC.HidePrompt(owner)
    if promptOwner ~= owner then return end
    exports['qb-core']:HideText()
    promptOwner, promptText = nil, nil
end

function BNDC.Notify(msg, nType, length)
    QBCore.Functions.Notify(msg, nType or 'primary', length or 5000)
end

--------------------------------------------------------------------------------
-- 모델 / 땅 높이 도우미
--------------------------------------------------------------------------------
function BNDC.LoadModel(model)
    local hash = type(model) == 'number' and model or joaat(model)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local timeout = GetGameTimer() + 10000
    while not HasModelLoaded(hash) and GetGameTimer() < timeout do
        Wait(10)
    end
    return HasModelLoaded(hash) and hash or nil
end

function BNDC.GroundZ(x, y, zHint)
    RequestCollisionAtCoord(x, y, zHint)
    -- 지하 실내(z < -5)는 바로 위에서만 찾아요 (위로 올라가면 바깥 땅 위에 서요)
    for _, startZ in ipairs(zHint < -5.0 and { zHint + 3.0 } or { zHint + 25.0, zHint + 100.0, 1000.0 }) do
        local found, z = GetGroundZFor_3dCoord(x, y, startZ, false)
        if found then return z end
    end
    return zHint
end

--------------------------------------------------------------------------------
-- 브로커 NPC
--------------------------------------------------------------------------------
local Broker = nil
local BrokerPed = nil
local BrokerBlip = nil

local Washer = nil   -- 세탁기 물건

local function deleteWasher()
    if Washer and DoesEntityExist(Washer) then DeleteEntity(Washer) end
    Washer = nil
end

local function spawnWasher()
    deleteWasher()
    if not Config.Washer or Config.Washer.Enabled == false or (not Broker and not Config.Washer.UseCoords) then return end
    local model
    for _, m in ipairs(Config.Washer.Models or {}) do
        if IsModelInCdimage(GetHashKey(m)) then model = m break end
    end
    if not model then return end
    local h = BNDC.LoadModel(model)
    if not h then return end
    local w = Config.WasherPos(Broker)
    local z = BNDC.GroundZ(w.x, w.y, w.z)
    Washer = CreateObject(h, w.x, w.y, z, false, false, false)
    SetEntityHeading(Washer, w.w)
    PlaceObjectOnGroundProperly(Washer)
    FreezeEntityPosition(Washer, true)
    SetModelAsNoLongerNeeded(h)
end

local function deleteBroker()
    if not Config.Washer.UseCoords then deleteWasher() end   -- 따로 둔 세탁기는 자기 거리로 깔고 치워요
    if BrokerPed and DoesEntityExist(BrokerPed) then
        DeleteEntity(BrokerPed)
    end
    BrokerPed = nil
    BNDC.HidePrompt('broker')
end

local function spawnBroker()
    local model = BNDC.LoadModel(Config.Broker.model)
    if not model then return end
    local z = BNDC.GroundZ(Broker.x, Broker.y, Broker.z)
    BrokerPed = CreatePed(4, model, Broker.x, Broker.y, z, Broker.h or 0.0, false, true)
    SetModelAsNoLongerNeeded(model)
    SetEntityInvincible(BrokerPed, true)
    FreezeEntityPosition(BrokerPed, true)
    SetBlockingOfNonTemporaryEvents(BrokerPed, true)
    TaskStartScenarioInPlace(BrokerPed, 'WORLD_HUMAN_SMOKING', 0, true)
    if not Config.Washer.UseCoords then spawnWasher() end
end

-- 따로 둔 세탁기: 가까우면 깔고 멀면 치워요 · 설정이 바뀌면 다시 깔아요
CreateThread(function()
    while true do
        if Config.Washer and Config.Washer.Enabled ~= false and Config.Washer.UseCoords then
            local w = Config.Washer.Coords
            local d = #(GetEntityCoords(PlayerPedId()) - vector3(w.x, w.y, w.z))
            if d < 80.0 and not (Washer and DoesEntityExist(Washer)) then spawnWasher()
            elseif d > 120.0 and Washer then deleteWasher() end
        end
        Wait(1500)
    end
end)
RegisterNetEvent('bnd_cfg:set', function(res)
    if res ~= GetCurrentResourceName() then return end
    SetTimeout(200, function()
        if Config.Washer.UseCoords or BrokerPed then spawnWasher() else deleteWasher() end
    end)
end)

local BrokerBlipAllowed = false   -- 서버가 알려줘요 (평판이 blipMaxRep 이하면 true)
local function updateBrokerBlip()
    if BrokerBlip then RemoveBlip(BrokerBlip) BrokerBlip = nil end
    if Config.Broker.enabled == false or not (Config.Broker.showBlip or BrokerBlipAllowed) or not Broker then return end
    local at = Config.Broker.blipAt or Broker
    BrokerBlip = AddBlipForCoord(at.x, at.y, at.z)
    SetBlipSprite(BrokerBlip, 84)
    SetBlipColour(BrokerBlip, 1)
    SetBlipScale(BrokerBlip, 0.8)
    SetBlipAsShortRange(BrokerBlip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(Config.Broker.blipLabel)
    EndTextCommandSetBlipName(BrokerBlip)
end

local function setBroker(data)
    deleteBroker()
    Broker = data
    updateBrokerBlip()
end

RegisterNetEvent('bnd_ug:client:setBroker', setBroker)

-- 평판이 바뀌면 서버가 보내요: 지도 표시 켜기 · 끄기
RegisterNetEvent('bnd_ug:client:brokerBlip', function(allowed)
    allowed = allowed == true
    if allowed == BrokerBlipAllowed then return end
    BrokerBlipAllowed = allowed
    updateBrokerBlip()
    if allowed then BNDC.Notify('뒷골목 소문을 들었어요. 언더그라운드 위치가 지도에 표시돼요.', 'primary', 8000) end
end)

RegisterNetEvent('bnd_ug:client:brokerWaypoint', function(b)
    if b and b.x then SetNewWaypoint(b.x + 0.0, b.y + 0.0) end
end)

local function fetchBroker()
    QBCore.Functions.TriggerCallback('bnd_ug:server:getBroker', function(data, allowed)
        BrokerBlipAllowed = allowed == true
        if data then setBroker(data) end
    end)
end
CreateThread(fetchBroker)
RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function() SetTimeout(1500, fetchBroker) end)

--------------------------------------------------------------------------------
-- 브로커 대화 (다른 NPC 와 같은 대화 화면: bnd_npc)
--------------------------------------------------------------------------------
local function useNpc() return GetResourceState('bnd_npc') == 'started' end

local function tierStatus(t, data)
    if not t.unlocked then return ('평판 %d 이하'):format(t.maxRep), true end
    if t.cooldown > 0 then return ('%d분 뒤'):format(math.ceil(t.cooldown / 60)), true end
    if not t.enoughPolice then return '경찰 부족', true end
    if data.heistActive then return '다른 팀 진행 중', true end
    return '의뢰 가능', false
end

local function mainText(data)
    local rank = Config.RankOf(data.rep)
    local gangText = (data.gang and data.gang.name ~= 'none') and (' · ' .. data.gang.label) or ''
    return ('뭘 찾아? (평판 %d · %s%s)'):format(data.rep, rank.name, gangText)
end

local function atBroker()
    if not BrokerPed or not DoesEntityExist(BrokerPed) then return false end
    return #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(BrokerPed)) < 6.0
end

local function mainOptions(data)
    local inGang = data.gang and data.gang.name ~= 'none'
    return {
        { id = 'heist', label = '습격 의뢰', icon = 'job' },
        { id = 'loot', label = data.loot > 0 and commas(('장물 팔기 (%d개 · 개당 %d원)'):format(data.loot, data.price)) or '장물 팔기 (가진 장물 없음)', icon = 'money', disabled = data.inChase or data.loot == 0 },
        { id = 'wash', label = '검은돈 세탁기 쓰기', icon = 'money', disabled = not (Config.Washer and Config.Washer.Enabled ~= false) or not atBroker() },
        { id = 'gang', label = '갱단 창설 신청', icon = 'job', disabled = data.rep > data.gangMaxRep or inGang },
        { id = 'help', label = '갱단 명령어 안내', icon = 'info' },
        { id = 'exit', label = '나가기', icon = 'exit' },
    }
end

local HELP = {
    '/ganginvite [ID] 초대 · /gangaccept 수락',
    '/gangpromote [ID] [0~2] 등급 · /gangkick [ID] 내보내기',
    '/gangleave 나가기 · /gangdisband 해체 · /rep 평판 · /heistcancel 습격 포기',
}

local function openMainMenu()
    QBCore.Functions.TriggerCallback('bnd_ug:server:getMenuData', function(data)
        if not data then return end
        if not useNpc() then return BNDC.Notify('대화 모드(bnd_npc)가 꺼져 있어요.', 'error') end
        local page = 'main'
        exports.bnd_npc:Talk({
            ped = atBroker() and BrokerPed or nil, name = '언더그라운드 브로커', text = mainText(data), speech = false,
            options = mainOptions(data),
        }, function(id)
            if page == 'heist' then
                if id == 'back' then
                    page = 'main'
                    exports.bnd_npc:Say(mainText(data), mainOptions(data))
                    return true
                end
                local i = tonumber(tostring(id or ''):match('^tier(%d+)$'))
                if i then TriggerServerEvent('bnd_ug:server:startHeist', i) end
                return
            end
            if page == 'help' then
                page = 'main'
                exports.bnd_npc:Say(mainText(data), mainOptions(data))
                return true
            end
            if id == 'heist' then
                page = 'heist'
                local opts = {}
                for i, t in ipairs(data.tiers) do
                    local st, off = tierStatus(t, data)
                    opts[#opts + 1] = { id = 'tier' .. i, label = ('%s · %s'):format(t.label, st), icon = 'job', disabled = off }
                end
                opts[#opts + 1] = { id = 'back', label = '뒤로', icon = 'back' }
                local party = data.partyMode and ('파티원이 다 같이 가 (최대 %d명, 파티장만 의뢰)'):format(Config.Heist.MaxParty)
                    or ('주변 %dm 안 사람들이 같이 가 (최대 %d명)'):format(math.floor(Config.Heist.PartyRadius), Config.Heist.MaxParty)
                exports.bnd_npc:Say('평판이 낮을수록 큰 판을 줄게. ' .. party, opts)
                return true
            elseif id == 'loot' then
                TriggerServerEvent('bnd_ug:server:sellLoot')
            elseif id == 'wash' then
                SetTimeout(250, function() TriggerEvent('bnd_dirtymoney:client:openWasher', 'ug') end)
            elseif id == 'gang' then
                SetTimeout(250, function() TriggerEvent('bnd_ug:client:gangApply') end)
            elseif id == 'help' then
                page = 'help'
                exports.bnd_npc:Say(table.concat(HELP, '\n'), { { id = 'back', label = '뒤로', icon = 'back' } })
                return true
            end
        end)
    end)
end

RegisterNetEvent('bnd_ug:client:openMenu', function() openMainMenu() end)

-- 습격 의뢰 (언더그라운드 강실장이 불러요): 평판별 단계 목록 → 고르면 시작
RegisterNetEvent('bnd_ug:client:openHeist', function(ped, name)
    QBCore.Functions.TriggerCallback('bnd_ug:server:getMenuData', function(data)
        if not data then return end
        if not useNpc() then return BNDC.Notify('대화 모드(bnd_npc)가 꺼져 있어요.', 'error') end
        local opts = {}
        for i, t in ipairs(data.tiers) do
            local st, off = tierStatus(t, data)
            opts[#opts + 1] = { id = 'tier' .. i, label = ('%s · %s'):format(t.label, st), icon = 'job', disabled = off }
        end
        opts[#opts + 1] = { id = 'exit', label = '나가기', icon = 'exit' }
        local party = data.partyMode and ('파티원이 다 같이 가요 (최대 %d명, 파티장만 의뢰)'):format(Config.Heist.MaxParty)
            or ('주변 %dm 안 사람들이 같이 가요 (최대 %d명)'):format(math.floor(Config.Heist.PartyRadius), Config.Heist.MaxParty)
        exports.bnd_npc:Talk({ ped = ped, name = name or '습격 의뢰', text = mainText(data) .. ' · 평판이 낮을수록 큰 판이에요. ' .. party, speech = false, options = opts }, function(id)
            local i = tonumber(tostring(id or ''):match('^tier(%d+)$'))
            if i then TriggerServerEvent('bnd_ug:server:startHeist', i) end
        end)
    end)
end)

RegisterNetEvent('bnd_ug:client:gangApply', function()
    local dialog = exports['qb-input']:ShowInput({
        header = '갱단 창설 신청',
        submitText = '신청하기',
        inputs = {
            { text = ('갱단 이름 (%d~%d글자)'):format(Config.Gang.NameMin, Config.Gang.NameMax), name = 'gangname', type = 'text', isRequired = true },
        },
    })
    if dialog and dialog.gangname and dialog.gangname ~= '' then
        TriggerServerEvent('bnd_ug:server:applyGang', dialog.gangname)
    end
end)

--------------------------------------------------------------------------------
-- 브로커 · 세탁기 근처 상호작용
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local sleep = 1000
        if Broker then
            local pos = GetEntityCoords(PlayerPedId())
            local dist = #(vector2(pos.x, pos.y) - vector2(Broker.x, Broker.y))
            if dist < 80.0 and not BrokerPed and Config.Broker.enabled ~= false then
                spawnBroker()
            elseif dist > 120.0 and BrokerPed then
                deleteBroker()
            end
            local talking = useNpc() and exports.bnd_npc:IsTalking()
            local nearBroker = BrokerPed and dist < Config.Broker.interactDistance and math.abs(pos.z - GetEntityCoords(BrokerPed).z) < 3.0
            local nearWasher = false
            if Washer and DoesEntityExist(Washer) then
                local wc = GetEntityCoords(Washer)
                local wd = #(pos - wc)
                nearWasher = wd < (Config.Washer.InteractDistance or 1.6) and (not nearBroker or wd < dist)
            end
            if dist < 10.0 then sleep = 0 end
            if Washer and DoesEntityExist(Washer) and #(pos - GetEntityCoords(Washer)) < 10.0 then sleep = 0 end
            if talking or BNDC.InChase then
                BNDC.HidePrompt('broker')
            elseif nearWasher then
                BNDC.ShowPrompt('broker', '[E] 검은돈 세탁기')
                if IsControlJustReleased(0, 38) then
                    BNDC.HidePrompt('broker')
                    TriggerEvent('bnd_dirtymoney:client:openWasher', 'ug')
                    Wait(500)
                end
            elseif nearBroker then
                BNDC.ShowPrompt('broker', '[E] 언더그라운드 브로커와 대화하기')
                if IsControlJustReleased(0, 38) then
                    BNDC.HidePrompt('broker')
                    openMainMenu()
                    Wait(500)
                end
            else
                BNDC.HidePrompt('broker')
            end
        end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- 좌표 확인 (config 에 넣을 위치를 찾을 때)
--------------------------------------------------------------------------------
RegisterCommand('ugcoords', function()
    local ped = PlayerPedId()
    local c = GetEntityCoords(ped)
    local text = ('vector4(%.2f, %.2f, %.2f, %.2f)'):format(c.x, c.y, c.z - 1.0, GetEntityHeading(ped))
    print(text)
    TriggerEvent('chat:addMessage', { color = { 180, 180, 180 }, args = { '[현재 위치]', text } })
end, false)

--------------------------------------------------------------------------------
-- 정리
--------------------------------------------------------------------------------
AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    deleteBroker()
    if BrokerBlip then RemoveBlip(BrokerBlip) end
    if promptOwner then exports['qb-core']:HideText() end
end)
