-- 지도에 성당 표시
local POS = vector3(370.6, -926.0, 28.4)

CreateThread(function()
    local b = AddBlipForCoord(POS.x, POS.y, POS.z)
    SetBlipSprite(b, 305)
    SetBlipColour(b, 0)
    SetBlipScale(b, 0.75)
    SetBlipAsShortRange(b, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName('선누도 성당')
    EndTextCommandSetBlipName(b)
end)
