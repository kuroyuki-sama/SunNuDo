local QBCore = exports['qb-core']:GetCoreObject()

RegisterNetEvent('bnd_skill:client:show', function()
    QBCore.Functions.TriggerCallback('bnd_skill:server:all', function(list)
        local menu = { { header = '📈 내 숙련도', isMenuHeader = true } }
        for _, s in ipairs(list or {}) do
            local nextTxt = s.next and ('다음 레벨까지 %d'):format(s.next - s.xp) or '최고 레벨'
            menu[#menu + 1] = { header = ('%s %s  Lv.%d'):format(s.icon, s.label, s.level), txt = ('경험치 %d · %s · 돈 +%d%%'):format(s.xp, nextTxt, math.floor(s.bonus * 100 + 0.5)), disabled = true }
        end
        exports['qb-menu']:openMenu(menu)
    end)
end)
