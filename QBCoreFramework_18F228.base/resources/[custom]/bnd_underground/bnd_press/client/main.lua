local QBCore = exports['qb-core']:GetCoreObject()
local isOpen = false

RegisterNetEvent('QBCore:Client:UpdateObject', function()
    QBCore = exports['qb-core']:GetCoreObject()
end)

--------------------------------------------------------------------------------
-- 신문 창 열고 닫기
--------------------------------------------------------------------------------
local function closePaper()
    isOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

local function openPaper()
    if GetResourceState('bnd_mdt') == 'started' then
        TriggerEvent('bnd_mdt:client:open', 'press')
        return
    end
    if isOpen then return end
    QBCore.Functions.TriggerCallback('bnd_press:server:open', function(data)
        if not data then return end
        if data.error then
            QBCore.Functions.Notify(data.error, 'error')
            return
        end
        isOpen = true
        SetNuiFocus(true, true)
        SendNUIMessage({ action = 'open', data = data })
    end)
end

RegisterCommand(Config.Command, openPaper, false)
AddEventHandler('bnd_press:client:open', openPaper)   -- 휴대폰 방송국 앱에서 열어요

CreateThread(function()
    TriggerEvent('chat:addSuggestion', '/' .. Config.Command, ('%s 열기 (기자: 기사 쓰기 · 편집국장: 데스크)'):format(Config.PaperName))
end)

RegisterNUICallback('close', function(_, cb)
    closePaper()
    cb({ ok = true })
end)

--------------------------------------------------------------------------------
-- 화면 버튼 -> 서버 (결과를 그대로 화면에 돌려줌)
--------------------------------------------------------------------------------
local relays = {
    list = 'bnd_press:server:list',
    article = 'bnd_press:server:article',
    submit = 'bnd_press:server:submit',
    mine = 'bnd_press:server:mine',
    withdraw = 'bnd_press:server:withdraw',
    gangApps = 'bnd_press:server:gangApps',
    pending = 'bnd_press:server:pending',
    decide = 'bnd_press:server:decide',
    takedown = 'bnd_press:server:takedown',
    gallery = 'bnd_press:server:gallery',
}

for nuiName, serverName in pairs(relays) do
    RegisterNUICallback(nuiName, function(data, cb)
        QBCore.Functions.TriggerCallback(serverName, function(res)
            cb(res or { ok = false, error = '서버 응답이 없어요.' })
        end, data)
    end)
end

--------------------------------------------------------------------------------
-- 발행 속보 배너 (창을 안 열어도 모두에게 보여요)
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_press:client:breaking', function(info)
    -- 휴대폰이 있으면 휴대폰 알림(오른쪽 아래 팝업)으로, 없으면 화면 위 배너로
    if GetResourceState('bnd_phone') == 'started' then
        local tag = (info.kind == 'gang' and '속보') or (info.scale == 'scoop' and '특종') or '새 기사'
        local ok = pcall(function() exports.bnd_phone:AppNotify('news', ('%s · %s'):format(info.paper or '신문', tag), info.title or '') end)
        if ok then return end
    end
    PlaySoundFrontend(-1, 'Text_Arrive_Tone', 'Phone_SoundSet_Default', true)
    SendNUIMessage({ action = 'breaking', info = info, seconds = Config.BannerSeconds, command = Config.Command })
end)

AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end
    if isOpen then SetNuiFocus(false, false) end
end)
