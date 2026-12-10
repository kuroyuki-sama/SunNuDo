local QBCore = exports['qb-core']:GetCoreObject()
local shown = nil
local Clerks = {}
local talking = false

local function prompt(t)
    if shown == t then return end
    exports['qb-core']:DrawText(t, 'left')
    shown = t
end
local function hide()
    if not shown then return end
    exports['qb-core']:HideText()
    shown = nil
end

-- 지도 표시
CreateThread(function()
    if not Config.ShowBlips then return end
    for _, s in ipairs(Config.Stores) do
        local b = Config.Blip[s.kind] or Config.Blip.clothing
        local blip = AddBlipForCoord(s.c.x, s.c.y, s.c.z)
        SetBlipSprite(blip, b.sprite)
        SetBlipColour(blip, b.colour)
        SetBlipScale(blip, 0.7)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(b.label)
        EndTextCommandSetBlipName(blip)
    end
end)

local function canUse()
    local pd = QBCore.Functions.GetPlayerData() or {}
    local job = pd.job or {}
    if job.onduty and Config.UniformJobs[job.name or ''] then return false, '근무 중에는 근무복이라 옷을 살 수 없어요. 퇴근한 다음 와 주세요.' end
    local md = pd.metadata or {}
    if md.isdead or md.inlaststand or md.ishandcuffed then return false, nil end
    if GetResourceState('bnd_creator') ~= 'started' then return false, '꾸미기 화면(bnd_creator)이 꺼져 있어요.' end
    return true
end

--------------------------------------------------------------------------------
-- 점원 NPC (내 화면에만 있는 고정 NPC · 가까이 가면 나타나요)
--------------------------------------------------------------------------------
local function loadModel(m)
    local h = GetHashKey(m)
    if not IsModelInCdimage(h) then return nil end
    RequestModel(h)
    local t = GetGameTimer() + 5000
    while not HasModelLoaded(h) and GetGameTimer() < t do Wait(10) end
    return HasModelLoaded(h) and h or nil
end

local function clerkPos(s)
    if s.clerk then return vector3(s.clerk.x, s.clerk.y, s.clerk.z), s.clerk.w end
    return s.c, nil
end

local function spawnClerk(i)
    local s = Config.Stores[i]
    local h = loadModel(Config.ClerkModel[s.kind] or Config.ClerkModel.clothing) or loadModel('mp_m_shopkeep_01')
    if not h then return end
    local p, head = clerkPos(s)
    local ok, gz = GetGroundZFor_3dCoord(p.x, p.y, p.z + 1.0, false)
    local ped = CreatePed(4, h, p.x, p.y, ok and gz or p.z, head or 0.0, false, true)
    SetEntityAsMissionEntity(ped, true, true)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedDiesWhenInjured(ped, false)
    SetPedFleeAttributes(ped, 0, false)
    if head then TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_STAND_IMPATIENT', 0, true) end
    SetModelAsNoLongerNeeded(h)
    Clerks[i] = ped
end

local function removeClerk(i)
    if Clerks[i] and DoesEntityExist(Clerks[i]) then DeleteEntity(Clerks[i]) end
    Clerks[i] = nil
end

local LINES = {
    clothing = {
        '요즘은 어두운 자켓이 제일 잘 나가요. 밤에 지하철 타는 분들이 많아서 그런가 봐요.',
        '색만 바꿔도 느낌이 확 달라져요. 오른쪽 색상 칸을 눌러 보세요!',
        '입어 보는 건 공짜예요. 마음에 드는 것만 계산하시면 돼요.',
        '모자랑 안경만 바꿔도 다른 사람 같아요.',
    },
    barber = {
        '오늘은 어떤 스타일로 해 드릴까요? 짧게 가시는 분이 요즘 많아요.',
        '머리 색만 바꿔도 분위기가 완전 달라져요.',
        '수염 정리도 같이 하시면 훨씬 깔끔해 보여요.',
        '보시는 건 공짜예요. 바꾼 것만 계산해요.',
    },
}

local function openShop(s)
    local ok, why = canUse()
    if ok then TriggerEvent('bnd_creator:client:shop', s.kind, s.name)
    elseif why then QBCore.Functions.Notify(why, 'error') end
end

local function talk(i)
    local s, ped = Config.Stores[i], Clerks[i]
    hide()
    if GetResourceState('bnd_npc') ~= 'started' or not ped then return openShop(s) end
    talking = true
    local barber = s.kind == 'barber'
    exports.bnd_npc:Talk({
        ped = ped, name = barber and '미용사' or '옷가게 점원',
        text = barber and ('%s에 오신 걸 환영해요! 머리 하러 오셨어요?'):format(s.name) or ('어서 오세요, %s예요! 천천히 둘러보세요.'):format(s.name),
        options = {
            { id = 'shop', label = barber and '머리 · 메이크업 하기' or '옷 고르기', icon = 'cart' },
            { id = 'chat', label = barber and '요즘 유행 묻기' or '추천 받기', icon = 'chat' },
            { id = 'exit', label = '나가기', icon = 'exit' },
        },
    }, function(id)
        if id == 'chat' then
            local l = LINES[s.kind] or LINES.clothing
            exports.bnd_npc:Say(l[math.random(#l)])
            return true
        end
        talking = false
        if id == 'shop' then SetTimeout(350, function() openShop(s) end) end
    end)
end

CreateThread(function()
    while true do
        local sleep = 800
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local want = nil
        for i, s in ipairs(Config.Stores) do
            local p = clerkPos(s)
            local d = #(pos - p)
            if d < Config.ClerkSpawnDistance then
                if not Clerks[i] or not DoesEntityExist(Clerks[i]) then spawnClerk(i) end
                local c = Clerks[i]
                if c and d < 8.0 then
                    sleep = 0
                    -- 정해진 방향이 없으면 다가오는 손님 쪽으로 몸을 돌려요
                    if not s.clerk and not talking then
                        local cp = GetEntityCoords(c)
                        local want_h = (math.deg(math.atan(pos.y - cp.y, pos.x - cp.x)) - 90.0) % 360.0
                        local cur = GetEntityHeading(c)
                        local diff = (want_h - cur + 540.0) % 360.0 - 180.0
                        if math.abs(diff) > 2.0 then SetEntityHeading(c, cur + diff * 0.15) end
                    end
                    if d < Config.Range then want = i end
                end
            elseif Clerks[i] then
                removeClerk(i)
            end
        end
        local ok = want and LocalPlayer.state.isLoggedIn and not IsPedInAnyVehicle(ped, false) and not IsNuiFocused() and not talking
        if ok then
            local okc, cur = pcall(function() return exports['qb-core']:CurrentText() end)
            if okc and type(cur) == 'string' and cur ~= '' and cur ~= shown then
                hide()
            else
                local s = Config.Stores[want]
                prompt(s.kind == 'barber' and '[E] 미용사와 대화' or '[E] 점원과 대화')
                if IsControlJustPressed(0, 38) then talk(want) Wait(500) end
            end
        else
            hide()
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    hide()
    for i in pairs(Clerks) do removeClerk(i) end
end)
