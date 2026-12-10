local QBCore = exports['qb-core']:GetCoreObject()

local dirtyBalance = 0
local hudEnabled = true
local uiOpen = false
local uiMode = 'transfer'
local shownPrompt = nil
local isWashing = false
local spotBlips = {}

--------------------------------------------------------------------------------
-- 클라이언트 아이템 공유 테이블 동기화
--------------------------------------------------------------------------------
local function ensureClientItem()
    if not Config.AutoRegisterItem then return end
    local itemName = Config.ItemName or 'black_money'
    if QBCore and QBCore.Shared and QBCore.Shared.Items and not QBCore.Shared.Items[itemName] then
        QBCore.Shared.Items[itemName] = {
            name = itemName,
            label = Config.ItemLabel or '검은돈',
            weight = 0,
            type = 'item',
            image = 'markedbills.png',
            unique = false,
            useable = false,
            shouldClose = false,
            combinable = nil,
            description = '출처를 알 수 없는 불법 자금이에요.',
        }
    end
end

CreateThread(function()
    Wait(400)
    ensureClientItem()
    TriggerServerEvent('bnd_dirtymoney:server:requestBalance')
    rebuildSpotBlips()
end)

RegisterNetEvent('QBCore:Client:OnPlayerLoaded', function()
    ensureClientItem()
    TriggerServerEvent('bnd_dirtymoney:server:requestBalance')
    rebuildSpotBlips()
end)

exports('GetDirtyMoney', function()
    return dirtyBalance
end)

--------------------------------------------------------------------------------
-- 안내 문구 도우미 (다른 모드 DrawText 양보 규칙 준수)
--------------------------------------------------------------------------------
local function prompt(txt)
    if shownPrompt == txt then return end
    shownPrompt = txt
    pcall(function() exports['qb-core']:DrawText(txt, 'left') end)
end

local function hidePrompt()
    if not shownPrompt then return end
    shownPrompt = nil
    pcall(function() exports['qb-core']:HideText() end)
end

local function draw3DText(coords, text)
    local onScreen, sx, sy = World3dToScreen2d(coords.x, coords.y, coords.z)
    if not onScreen then return end
    SetTextScale(0.32, 0.32)
    SetTextFont(0)
    SetTextProportional(1)
    SetTextColour(235, 242, 238, 225)
    SetTextDropshadow(1, 0, 0, 0, 200)
    SetTextEdge(1, 0, 0, 0, 200)
    SetTextCentre(true)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(sx, sy)
end

--------------------------------------------------------------------------------
-- 잔액 HUD 동기화
--------------------------------------------------------------------------------
RegisterNetEvent('bnd_dirtymoney:client:syncBalance', function(bal)
    dirtyBalance = math.floor(tonumber(bal) or 0)
    SendNUIMessage({
        action = 'hud',
        show = (Config.ShowHud ~= false) and hudEnabled and (dirtyBalance > 0),
        balance = dirtyBalance,
    })
end)

RegisterCommand('검은돈hud', function()
    hudEnabled = not hudEnabled
    SendNUIMessage({
        action = 'hud',
        show = (Config.ShowHud ~= false) and hudEnabled and (dirtyBalance > 0),
        balance = dirtyBalance,
    })
    QBCore.Functions.Notify(hudEnabled and '검은돈 HUD 표시를 켰어요.' or '검은돈 HUD 표시를 껐어요.', 'primary')
end, false)

--------------------------------------------------------------------------------
-- 선택적 지도 블립 (기본값 false: 은밀 운영)
--------------------------------------------------------------------------------
function rebuildSpotBlips()
    for _, b in ipairs(spotBlips) do
        if DoesBlipExist(b) then RemoveBlip(b) end
    end
    spotBlips = {}
    for _, s in ipairs(Config.LaunderSpots or {}) do
        if s.showBlip then
            local b = AddBlipForCoord(s.coord.x, s.coord.y, s.coord.z)
            SetBlipSprite(b, 500)
            SetBlipColour(b, 1)
            SetBlipScale(b, 0.75)
            SetBlipAsShortRange(b, true)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(s.name or '비밀 자금 세탁소')
            EndTextCommandSetBlipName(b)
            spotBlips[#spotBlips + 1] = b
        end
    end
end

--------------------------------------------------------------------------------
-- NUI 열기 / 닫기 (개인 간 전달 & 비밀 세탁기)
--------------------------------------------------------------------------------
local function openTransferUI()
    QBCore.Functions.TriggerCallback('bnd_dirtymoney:server:getTransferInfo', function(data)
        if not data then return end
        uiOpen = true
        uiMode = 'transfer'
        SetNuiFocus(true, true)
        SendNUIMessage({
            action = 'openTransfer',
            data = data,
        })
    end)
end

local function openWasherUI(spotIdx)
    QBCore.Functions.TriggerCallback('bnd_dirtymoney:server:getWasherInfo', function(data)
        if not data then return end
        local spot = Config.LaunderSpots and Config.LaunderSpots[spotIdx]
        uiOpen = true
        uiMode = 'washer'
        SetNuiFocus(true, true)
        SendNUIMessage({
            action = 'openWasher',
            spotIdx = spotIdx,
            spotName = spot and spot.name or '비밀 자금 세탁기',
            data = data,
        })
    end)
end

local function closeUI()
    if not uiOpen then return end
    uiOpen = false
    SetNuiFocus(false, false)
    SendNUIMessage({ action = 'close' })
end

RegisterCommand('검은돈전달', function()
    if uiOpen or isWashing then return end
    openTransferUI()
end, false)

RegisterNetEvent('bnd_dirtymoney:client:refreshUI', function()
    if not uiOpen then return end
    if uiMode == 'transfer' then
        QBCore.Functions.TriggerCallback('bnd_dirtymoney:server:getTransferInfo', function(data)
            if data then
                SendNUIMessage({ action = 'openTransfer', data = data })
            end
        end)
    end
end)

--------------------------------------------------------------------------------
-- 비밀 자금 세탁기 근접 상호작용 루프
--------------------------------------------------------------------------------
CreateThread(function()
    while true do
        local sleep = 650
        if not uiOpen and not isWashing then
            local ped = PlayerPedId()
            if not IsPedInAnyVehicle(ped, false) then
                local pos = GetEntityCoords(ped)
                local nearIdx, nearDist = nil, 999.0

                for i, spot in ipairs(Config.LaunderSpots or {}) do
                    local sp = vector3(spot.coord.x, spot.coord.y, spot.coord.z)
                    local d = #(pos - sp)
                    if d < 12.0 then
                        sleep = 0
                        DrawMarker(27, sp.x, sp.y, sp.z - 0.96, 0, 0, 0, 0, 0, 0, 1.2, 1.2, 1.0, 61, 220, 132, 140, false, false, 2, true, nil, nil, false)
                        -- (GTA 글꼴은 한글이 깨져서 글자 대신 바닥 표시와 [E] 안내만 써요)
                    end
                    if d < 1.8 and d < nearDist then
                        nearDist = d
                        nearIdx = i
                    end
                end

                if nearIdx then
                    local okc, cur = pcall(function() return exports['qb-core']:CurrentText() end)
                    if not okc then cur = nil end
                    if type(cur) == 'string' and cur ~= '' and cur ~= shownPrompt then
                        hidePrompt()
                    else
                        prompt(('[E] 자금 세탁기 · %s'):format(Config.LaunderSpots[nearIdx].name or ''))
                        if IsControlJustPressed(0, 38) then
                            hidePrompt()
                            openWasherUI(nearIdx)
                        end
                    end
                else
                    hidePrompt()
                end
            else
                hidePrompt()
            end
        else
            hidePrompt()
        end
        Wait(sleep)
    end
end)

--------------------------------------------------------------------------------
-- NUI 콜백
--------------------------------------------------------------------------------
RegisterNUICallback('close', function(_, cb)
    closeUI()
    cb({ ok = true })
end)

RegisterNUICallback('transferDirty', function(data, cb)
    if data and data.targetSrc and data.amount then
        TriggerServerEvent('bnd_dirtymoney:server:transferDirty', data.targetSrc, data.amount)
    end
    cb({ ok = true })
end)

RegisterNUICallback('startWash', function(data, cb)
    if isWashing then return cb({ ok = false }) end
    local spotIdx = data and data.spotIdx
    local modeKey = data and data.modeKey
    local amount = data and data.amount

    QBCore.Functions.TriggerCallback('bnd_dirtymoney:server:startWash', function(ok, res)
        if not ok then
            QBCore.Functions.Notify(res or '세탁을 시작할 수 없어요.', 'error')
            return cb({ ok = false })
        end

        closeUI()
        isWashing = true
        local sec = tonumber(res.durationSec) or 15
        local label = ('%s 진행 중... (X 키로 취소)'):format(res.label or '자금 세탁')

        if GetResourceState('progressbar') == 'started' then
            exports['progressbar']:Progress({
                name = 'bnd_dirtymoney_wash',
                duration = sec * 1000,
                label = label,
                useWhileDead = false,
                canCancel = true,
                controlDisables = {
                    disableMovement = true,
                    disableCarMovement = true,
                    disableMouse = false,
                    disableCombat = true,
                },
                animation = {
                    animDict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@',
                    anim = 'machinic_loop_mechandplayer',
                    flags = 1,
                },
            }, function(cancelled)
                isWashing = false
                TriggerServerEvent('bnd_dirtymoney:server:finishWash', cancelled == true)
            end)
        else
            QBCore.Functions.Notify(('%s (%d초 소요)'):format(label, sec), 'primary')
            SetTimeout(sec * 1000, function()
                isWashing = false
                TriggerServerEvent('bnd_dirtymoney:server:finishWash', false)
            end)
        end

        cb({ ok = true })
    end, spotIdx, modeKey, amount)
end)

RegisterNetEvent('bnd_dirtymoney:client:updateSpot', function(idx, val)
    if Config.LaunderSpots and Config.LaunderSpots[idx] then
        Config.LaunderSpots[idx].coord = vector4(val.x, val.y, val.z, val.w or 0.0)
        rebuildSpotBlips()
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    hidePrompt()
    closeUI()
    for _, b in ipairs(spotBlips) do
        if DoesBlipExist(b) then RemoveBlip(b) end
    end
end)
