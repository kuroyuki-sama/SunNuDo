-- 지도에 성당 표시
local POS = vector3(-776.0, -3.0, 10.0)

CreateThread(function()
    local b = AddBlipForCoord(POS.x, POS.y, POS.z)
    SetBlipSprite(b, 305)          -- 십자가 · 교회 모양
    SetBlipColour(b, 0)
    SetBlipScale(b, 0.75)
    SetBlipAsShortRange(b, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('선누도 성당')
    EndTextCommandSetBlipName(b)
end)
