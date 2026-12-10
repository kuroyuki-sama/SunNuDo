-- 선누도: 상호작용 안내 (화면 가운데 아래)
--   · 같은 글자를 계속 보내도 깜빡이지 않게 한 번만 보내요
--   · HideText(글자) 처럼 글자를 넘기면, 지금 그 글자가 떠 있을 때만 숨겨요
--     (다른 모드가 띄운 안내를 실수로 지우지 않게)
--   · exports['qb-core']:CurrentText() 로 지금 떠 있는 안내를 알 수 있어요
local current = nil

local function hideText(onlyText)
    if onlyText ~= nil and onlyText ~= current then return end
    if current == nil then return end
    current = nil
    SendNUIMessage({ action = 'HIDE_TEXT' })
end

local function drawText(text, position)
    if type(position) ~= 'string' then position = 'left' end
    if current == text then return end
    local wasShown = current ~= nil
    current = text
    SendNUIMessage({ action = wasShown and 'CHANGE_TEXT' or 'DRAW_TEXT', data = { text = text, position = position } })
end

local function changeText(text, position)
    if type(position) ~= 'string' then position = 'left' end
    if current == text then return end
    current = text
    SendNUIMessage({ action = 'CHANGE_TEXT', data = { text = text, position = position } })
end

local function keyPressed()
    SendNUIMessage({ action = 'KEY_PRESSED' })
end

local function currentText() return current end

RegisterNetEvent('qb-core:client:DrawText', function(text, position) drawText(text, position) end)
RegisterNetEvent('qb-core:client:ChangeText', function(text, position) changeText(text, position) end)
RegisterNetEvent('qb-core:client:HideText', function() hideText() end)
RegisterNetEvent('qb-core:client:KeyPressed', function() keyPressed() end)

exports('DrawText', drawText)
exports('ChangeText', changeText)
exports('HideText', hideText)
exports('KeyPressed', keyPressed)
exports('CurrentText', currentText)
