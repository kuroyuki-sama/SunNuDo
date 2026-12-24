Config = {}

-- Key System Settings
Config.PersistentKeys = true -- Whether keys received should be saved after server restart, or not

-- Vehicle lock settings
Config.LockToggleAnimation = {
    AnimDict = 'anim@mp_player_intmenu@key_fob@',
    Anim = 'fob_click',
    Prop = 'prop_cuff_keys_01',
    PropBone = 57005,
    WaitTime = 500,
}
Config.LockAnimSound = 'keys'
Config.LockToggleSound = 'lock'
Config.LockToggleDist = 8.0

-- NPC Vehicle Lock States
Config.LockNPCDrivingCars = true       -- Lock state for NPC cars being driven by NPCs [true = locked, false = unlocked]
Config.LockNPCParkedCars = true        -- Lock state for NPC parked cars [true = locked, false = unlocked]
Config.UseKeyfob = false               -- you can set this true if you dont need ui
-- Lockpick Settings
Config.RemoveLockpickNormal = 0.5      -- Chance to remove lockpick on fail
Config.RemoveLockpickAdvanced = 0.2    -- Chance to remove advanced lockpick on fail
-- Carjack Settings
Config.CarJackEnable = true            -- True allows for the ability to car jack peds.
Config.CarjackingTime = 7500           -- How long it takes to carjack
Config.DelayBetweenCarjackings = 10000 -- Time before you can carjack again
Config.CarjackChance = {
    ['2685387236'] = 0.0,              -- melee
    ['416676503'] = 0.5,               -- handguns
    ['-957766203'] = 0.75,             -- SMG
    ['860033945'] = 0.90,              -- shotgun
    ['970310034'] = 0.90,              -- assault
    ['1159398588'] = 0.99,             -- LMG
    ['3082541095'] = 0.99,             -- sniper
    ['2725924767'] = 0.99,             -- heavy
    ['1548507267'] = 0.0,              -- throwable
    ['4257178988'] = 0.0,              -- misc
}

-- Hotwire Settings
Config.HotwireChance = 0.5        -- Chance for successful hotwire or not
Config.TimeBetweenHotwires = 5000 -- Time in ms between hotwire attempts
Config.minHotwireTime = 20000     -- Minimum hotwire time in ms
Config.maxHotwireTime = 40000     --  Maximum hotwire time in ms

-- Police Alert Settings
Config.AlertCooldown = 10000         -- 10 seconds
Config.PoliceAlertChance = 0.75      -- Chance of alerting police during the day
Config.PoliceNightAlertChance = 0.50 -- Chance of alerting police at night (times:01-06)

-- Job Settings
Config.SharedKeys = { -- Share keys amongst employees. Employees can lock/unlock any job-listed vehicle
    ['police'] = {    -- Job name
        requireOnduty = false,
        vehicles = {
            'police', -- Vehicle model
            'police2', -- Vehicle model
        }
    },

    ['mechanic'] = {
        requireOnduty = false,
        vehicles = {
            'towtruck',
        }
    }
}

-- These vehicles cannot be jacked
Config.ImmuneVehicles = {
    'stockade'
}

-- 선누도: 업무차 (경찰 · EMS · 교통공사 · 방송국 · 시민 일 차 · 트럭 · 배달 오토바이)
--   열쇠 없는 사람이 타려고 해도 저절로 잠기지 않아요. 주인이 L 로 잠갔을 때만 잠겨요 (안 잠그면 누구나 타고 트렁크도 열어요)
Config.WorkVehicleStates = { 'policeOwner', 'emsOwner', 'trafficOwner', 'pressOwner' }
Config.WorkVehiclePlates = { '^WORK%d+$', '^SND%d+$', '^TRL%d+$', '^DELV%d+$', '^POL%d+$', '^EMS%d+$', '^TRF%d+$', '^NEWS%d+$' }

-- These vehicles will never lock
Config.NoLockVehicles = {}

-- These weapons cannot be used for carjacking
Config.NoCarjackWeapons = {
    'WEAPON_UNARMED',
    'WEAPON_Knife',
    'WEAPON_Nightstick',
    'WEAPON_HAMMER',
    'WEAPON_Bat',
    'WEAPON_Crowbar',
    'WEAPON_Golfclub',
    'WEAPON_Bottle',
    'WEAPON_Dagger',
    'WEAPON_Hatchet',
    'WEAPON_KnuckleDuster',
    'WEAPON_Machete',
    'WEAPON_Flashlight',
    'WEAPON_SwitchBlade',
    'WEAPON_Poolcue',
    'WEAPON_Wrench',
    'WEAPON_Battleaxe',
    'WEAPON_Grenade',
    'WEAPON_StickyBomb',
    'WEAPON_ProximityMine',
    'WEAPON_BZGas',
    'WEAPON_Molotov',
    'WEAPON_FireExtinguisher',
    'WEAPON_PetrolCan',
    'WEAPON_Flare',
    'WEAPON_Ball',
    'WEAPON_Snowball',
    'WEAPON_SmokeGrenade',
}
