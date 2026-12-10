local QBCore = exports['qb-core']:GetCoreObject()
local shown = nil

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

CreateThread(function()
    while true do
        local sleep = 800
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)
        local want = nil
        if LocalPlayer.state.isLoggedIn and not IsPedInAnyVehicle(ped, false) and not IsNuiFocused() then
            for _, s in ipairs(Config.Stores) do
                local d = #(pos - s.c)
                if d < 12.0 then
                    sleep = 0
                    DrawMarker(27, s.c.x, s.c.y, s.c.z + 0.03, 0, 0, 0, 0, 0, 0, 1.2, 1.2, 1.0, 255, 255, 255, 110, false, false, 2, true, nil, nil, false)
                    if d < Config.Range then want = s end
                end
            end
        end
        if want then
            local okc, cur = pcall(function() return exports['qb-core']:CurrentText() end)
            if okc and type(cur) == 'string' and cur ~= '' and cur ~= shown then
                hide()
            else
                prompt(want.kind == 'barber' and '[E] 머리 · 메이크업 고르기' or '[E] 옷 고르기')
                if IsControlJustPressed(0, 38) then
                    hide()
                    local ok, why = canUse()
                    if ok then TriggerEvent('bnd_creator:client:shop', want.kind, want.name)
                    elseif why then QBCore.Functions.Notify(why, 'error') end
                    Wait(500)
                end
            end
        else
            hide()
        end
        Wait(sleep)
    end
end)

AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() then hide() end end)
