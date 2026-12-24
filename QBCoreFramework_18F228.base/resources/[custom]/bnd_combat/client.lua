-- 선누도 총기 밸런스: 내가 사람에게 총을 맞으면, GTA 가 깎은 체력 대신 정해 둔 데미지로 다시 계산해요
local QBCore = exports['qb-core']:GetCoreObject()

local W = {}
for name, v in pairs(Config.Weapons) do W[GetHashKey(name)] = v end
local GROUPS = {
    [GetHashKey('GROUP_PISTOL')] = 'pistol', [GetHashKey('GROUP_SMG')] = 'smg', [GetHashKey('GROUP_RIFLE')] = 'rifle',
    [GetHashKey('GROUP_MG')] = 'mg', [GetHashKey('GROUP_SHOTGUN')] = 'shotgun', [GetHashKey('GROUP_SNIPER')] = 'sniper',
}
-- 주먹 · 둔기는 한 값 (주먹 = 둔기)
local Melee = { [GetHashKey('weapon_unarmed')] = true }
for _, name in ipairs(Config.Melee.Weapons) do Melee[GetHashKey(name)] = true end
local FIST = { head = Config.Melee.Damage, body = Config.Melee.Damage }
local HEAD_BONES = { [31086] = true, [39317] = true }   -- 머리 · 목

local function dmgFor(weapon)
    local d = W[weapon]
    if d then return d end
    local g = GROUPS[GetWeapontypeGroup(weapon)]
    return g and Config.Groups[g] or nil
end

-- 맞기 직전 체력 · 방탄 (매 프레임 기억)
local lastHp, lastArmor = 200, 0
CreateThread(function()
    while true do
        local ped = PlayerPedId()
        SetPedSuffersCriticalHits(ped, false)   -- GTA 머리 한 방 즉사 끄기 (머리 데미지는 아래 표로)
        lastHp, lastArmor = GetEntityHealth(ped), GetPedArmour(ped)
        Wait(0)
    end
end)

-- cap 총 (리볼버 · .50 구경 등): GTA 원래 데미지가 커서 표를 계산하기도 전에 쓰러져요
--   → 원래 데미지를 표의 몸 데미지 아래로 낮춰요. NPC 를 겨눌 때는 원래 세기 그대로 (습격 경비 등)
local Caps = {}
for name, v in pairs(Config.Weapons) do
    if v.cap then
        local h = GetHashKey(name)
        local base = GetWeaponDamage(h, 0) or 0.0
        if base > 0.0 then Caps[h] = math.min(1.0, v.body * 0.9 / base) end
    end
end
-- 둔기도 원래 데미지가 커서 낮춰 둬요 (체력이 조금 남았을 때 주먹보다 빨리 쓰러지는 것 막기)
for _, name in ipairs(Config.Melee.Weapons) do Caps[GetHashKey(name)] = 0.15 end
CreateThread(function()
    while next(Caps) do
        local held = GetSelectedPedWeapon(PlayerPedId())
        local atNpc = false
        if Caps[held] then
            local aim, ent = GetEntityPlayerIsFreeAimingAt(PlayerId())
            if Melee[held] then ent = GetMeleeTargetForPed(PlayerPedId()) aim = ent ~= 0 end
            atNpc = aim and ent and ent ~= 0 and IsEntityAPed(ent) and not IsPedAPlayer(ent) or false
        end
        for h, m in pairs(Caps) do SetWeaponDamageModifier(h, (atNpc and h == held) and 1.0 or m) end
        Wait(0)
    end
end)

AddEventHandler('gameEventTriggered', function(name, args)
    if name ~= 'CEventNetworkEntityDamage' then return end
    local ped = PlayerPedId()
    local victim, attacker, weapon = args[1], args[2], args[7]
    if victim ~= ped or not attacker or attacker == ped or not DoesEntityExist(attacker) then return end
    if not IsEntityAPed(attacker) then return end
    -- 습격 경비 NPC (bnd_npcDmg 가 붙은 NPC) 는 같은 총 표 × 주는 피해 배율 · 그 밖의 NPC 는 원래대로
    local npcMul = nil
    if not IsPedAPlayer(attacker) then
        npcMul = tonumber(Entity(attacker).state.bnd_npcDmg)
        if not npcMul then return end
    else
        -- 마지막으로 나를 친 사람 (기절했을 때 범인 찾기 · bnd_death)
        local pl = NetworkGetPlayerIndexFromPed(attacker)
        if pl and pl ~= -1 then LocalPlayer.state:set('bnd_lastHitBy', { id = GetPlayerServerId(pl), t = GetGameTimer() }, false) end
    end
    local d = dmgFor(weapon)
    if Melee[weapon] and not npcMul then d = FIST end   -- 주먹 · 둔기는 같은 데미지 (사람이 때릴 때)
    if not d then return end   -- 총도 둔기도 아니면 (칼 · 차) 원래대로
    if IsEntityDead(ped) then return end
    local _, bone = GetPedLastDamageBone(ped)
    local dmg = HEAD_BONES[bone] and d.head or d.body
    if npcMul then dmg = dmg * math.max(0.0, npcMul) end
    -- 방탄 먼저
    local armor, hp = lastArmor, lastHp
    if armor > 0 then
        local per = Config.Vest.ArmorPerDamage or 2
        local need = dmg * per
        if need <= armor then armor, dmg = armor - need, 0
        else dmg, armor = dmg - armor / per, 0 end
    end
    hp = hp - dmg
    SetPedArmour(ped, math.floor(armor + 0.5))
    if hp <= 100 then
        SetEntityHealth(ped, 0)
    else
        SetEntityHealth(ped, math.floor(hp + 0.5))
    end
    lastHp, lastArmor = GetEntityHealth(ped), GetPedArmour(ped)
end)

-- 방탄복 입기
RegisterNetEvent('bnd_combat:client:wearVest', function()
    local ped = PlayerPedId()
    if GetPedArmour(ped) >= Config.Vest.Armor then return QBCore.Functions.Notify('방탄복을 이미 입고 있어요.', 'error') end
    TriggerServerEvent('bnd_combat:server:wearStart')
    QBCore.Functions.Progressbar('bnd_vest', '방탄복 입는 중...', Config.Vest.Seconds * 1000, false, true, {
        disableMovement = false, disableCarMovement = false, disableMouse = false, disableCombat = true,
    }, { animDict = 'clothingtie', anim = 'try_tie_negative_a', flags = 49 }, {}, {}, function()
        ClearPedTasks(PlayerPedId())
        TriggerServerEvent('bnd_combat:server:wearVest')
    end, function()
        ClearPedTasks(PlayerPedId())
    end)
end)
RegisterNetEvent('bnd_combat:client:setArmor', function(v)
    SetPlayerMaxArmour(PlayerId(), 100)
    SetPedArmour(PlayerPedId(), math.max(0, math.min(100, tonumber(v) or 0)))
    lastArmor = GetPedArmour(PlayerPedId())
    QBCore.Functions.Notify('방탄복을 입었어요. (방탄 게이지 가득)', 'success')
end)
