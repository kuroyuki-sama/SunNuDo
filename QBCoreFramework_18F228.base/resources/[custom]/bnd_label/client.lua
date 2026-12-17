-- 선누도 글자 표시
-- GTA 글꼴(SetTextFont)은 한국어 게임 설정이 아니면 한글이 깨져요.
-- 그래서 글자를 HTML 로 그려요. 다른 모드에서 매 프레임 부르면 돼요:
--   exports.bnd_label:Text3D(vector3 좌표, '글자', 크기)              -- 공중 글자 (크기는 GTA SetTextScale 과 비슷하게)
--   exports.bnd_label:Text2D('글자', x, y, 크기, r, g, b, 오른쪽정렬)  -- 화면 글자 (x, y 는 0~1)
-- 한 프레임에 모인 글자를 한 번에 화면으로 보내요.

local Queue, n, shown = {}, 0, false

local function push(t)
    if LocalPlayer.state.bnd_cinema then return end   -- 촬영 모드(bnd_cinema) 중엔 이름표 · 글자 숨김
    n = n + 1
    Queue[n] = t
end

exports('Text3D', function(p, text, scale, r, g, b)
    if not p or not text then return end
    local on, x, y = GetScreenCoordFromWorldCoord(p.x + 0.0, p.y + 0.0, p.z + 0.0)
    if not on then return end
    push({ x = x, y = y, t = tostring(text), s = scale or 0.42, c = { r or 255, g or 255, b or 255 }, m = 1 })
end)

exports('Text2D', function(text, x, y, scale, r, g, b, right)
    if not text then return end
    push({ x = x, y = y, t = tostring(text), s = scale or 0.36, c = { r or 255, g or 255, b or 255 }, m = right and 2 or 0 })
end)

-- 매 프레임: 모인 글자 보내기 (글자가 없어지면 한 번만 지우기)
CreateThread(function()
    while true do
        if n > 0 then
            SendNUIMessage({ l = Queue })
            Queue, n, shown = {}, 0, true
            Wait(0)
        elseif shown then
            SendNUIMessage({ l = {} })
            shown = false
            Wait(0)
        else
            Wait(100)
        end
    end
end)
