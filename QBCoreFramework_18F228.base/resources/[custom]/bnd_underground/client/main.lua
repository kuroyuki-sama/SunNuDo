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
    for _, startZ in ipairs({ zHint + 25.0, zHint + 100.0, 1000.0 }) do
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

local function deleteBroker()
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
end

local BrokerBlipAllowed = false   -- 서버가 알려줘요 (평판이 blipMaxRep 이하면 true)
local function updateBrokerBlip()
    if BrokerBlip then RemoveBlip(BrokerBlip) BrokerBlip = nil end
    if not (Config.Broker.showBlip or BrokerBlipAllowed) or not Broker then return end
    BrokerBlip = AddBlipForCoord(Broker.x, Broker.y, Broker.z)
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
-- 메뉴
--------------------------------------------------------------------------------
local function openHeistMenu(data)
    local partyText
    if data.partyMode then
        partyText = ('파티원 모두 함께 가요 (최대 %d명) · 파티장만 의뢰 가능'):format(Config.Heist.MaxParty)
    else
        partyText = ('주변 %dm 안의 사람이 함께 가요 (최대 %d명)'):format(math.floor(Config.Heist.PartyRadius), Config.Heist.MaxParty)
    end
    local menu = {
        { header = '습격 의뢰', txt = ('내 평판 %d · %s'):format(data.rep, partyText), isMenuHeader = true },
    }
    for i, t in ipairs(data.tiers) do
        local status
        local disabled = false
        if not t.unlocked then
            status = ('잠김 · 평판 %d(%s) 이하 필요'):format(t.maxRep, Config.RankOf(t.maxRep).name)
            disabled = true
        elseif t.cooldown > 0 then
            status = ('%d분 뒤 가능'):format(math.ceil(t.cooldown / 60))
            disabled = true
        elseif not t.enoughPolice then
            status = '지금은 판이 조용해 (경찰 인원 부족)'
            disabled = true
        elseif data.heistActive then
            status = '다른 팀이 습격 중'
            disabled = true
        else
            status = '의뢰 가능'
        end
        menu[#menu + 1] = {
            header = t.label,
            txt = status,
            disabled = disabled,
            params = { event = 'bnd_ug:server:startHeist', isServer = true, args = i },
        }
    end
    menu[#menu + 1] = { header = '← 뒤로', params = { event = 'bnd_ug:client:openMenu' } }
    exports['qb-menu']:openMenu(menu)
end

local function openMainMenu()
    QBCore.Functions.TriggerCallback('bnd_ug:server:getMenuData', function(data)
        if not data then return end
        local gangText = (data.gang and data.gang.name ~= 'none') and ('소속: %s'):format(data.gang.label) or '소속 없음'
        local rank = Config.RankOf(data.rep)
        local menu = {
            { header = '언더그라운드', txt = ('평판 %d · %s(%s) · %s'):format(data.rep, rank.name, rank.title, gangText), isMenuHeader = true },
            { header = '습격 의뢰', txt = '평판이 낮을수록 큰 판이 열려', params = { event = 'bnd_ug:client:heistMenu', args = data } },
            {
                header = '장물 팔기',
                txt = data.inChase and '경찰 추격이 끝난 뒤에 팔 수 있어' or commas(('가진 장물 %d개 · 개당 %d원'):format(data.loot, data.price)),
                disabled = data.inChase or data.loot == 0,
                params = { event = 'bnd_ug:server:sellLoot', isServer = true },
            },
            {
                header = '갱단 창설 신청',
                txt = ('평판 %d(%s) 이하%s'):format(data.gangMaxRep, Config.RankOf(data.gangMaxRep).name, data.requireArticle and ' · 방송국 창설 기사 필요' or ''),
                disabled = data.rep > data.gangMaxRep or (data.gang and data.gang.name ~= 'none'),
                params = { event = 'bnd_ug:client:gangApply' },
            },
            { header = '갱단 명령어 안내', txt = '초대, 수락, 등급, 탈퇴, 해체', params = { event = 'bnd_ug:client:gangHelp' } },
        }
        exports['qb-menu']:openMenu(menu)
    end)
end

RegisterNetEvent('bnd_ug:client:openMenu', openMainMenu)
RegisterNetEvent('bnd_ug:client:heistMenu', function(data)
    if type(data) ~= 'table' or not data.tiers then return openMainMenu() end
    openHeistMenu(data)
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

RegisterNetEvent('bnd_ug:client:gangHelp', function()
    local lines = {
        { '/ganginvite [ID]', '조직에 초대 (간부 이상, 10m 안)' },
        { '/gangaccept', '받은 초대 수락 (60초 안)' },
        { '/gangpromote [ID] [0~2]', '등급 바꾸기 (보스)' },
        { '/gangkick [ID]', '내보내기 (보스)' },
        { '/gangleave', '조직에서 나가기' },
        { '/gangdisband', '조직 해체 (보스, 언더그라운드에서 만든 조직만)' },
        { '/rep', '내 평판 보기' },
        { '/heistcancel', '습격 포기 (파티장, 금고 열기 전까지)' },
    }
    local menu = { { header = '갱단 명령어', txt = '게임 채팅창에 입력하세요', isMenuHeader = true } }
    for _, l in ipairs(lines) do
        menu[#menu + 1] = { header = l[1], txt = l[2], isMenuHeader = true }
    end
    menu[#menu + 1] = { header = '← 뒤로', params = { event = 'bnd_ug:client:openMenu' } }
    exports['qb-menu']:openMenu(menu)
end)

--------------------------------------------------------------------------------
-- 브로커 근처 상호작용
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local sleep = 1000
        if Broker then
            local pos = GetEntityCoords(PlayerPedId())
            local dist = #(vector2(pos.x, pos.y) - vector2(Broker.x, Broker.y))
            if dist < 80.0 and not BrokerPed then
                spawnBroker()
            elseif dist > 120.0 and BrokerPed then
                deleteBroker()
            end
            if BrokerPed and dist < Config.Broker.interactDistance and math.abs(pos.z - GetEntityCoords(BrokerPed).z) < 3.0 then
                sleep = 0
                if BNDC.InChase then
                    BNDC.HidePrompt('broker')
                else
                    BNDC.ShowPrompt('broker', '[E] 언더그라운드')
                    if IsControlJustReleased(0, 38) then
                        BNDC.HidePrompt('broker')
                        openMainMenu()
                        Wait(500)
                    end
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
