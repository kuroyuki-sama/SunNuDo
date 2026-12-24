Config = {}

--------------------------------------------------------------------------------
-- 선누도 재료 소탕 (bnd_sweep)
--   불법 사업체(bnd_illegal)마다 하나씩 있는 PVE 예요. 언더그라운드 강실장에게 작전을 받아요
--   건물 앞 [E] → 크루만 있는 세션으로 이동 → 경비를 모두 소탕 → 재료 상자 뒤지기 → 나가면 끝
--
--   관리자가 게임 안에서 정하는 것 (서버의 points.json 에 저장돼요)
--     /sweepgo 약국                  건물 안으로 이동 (총기 = 총기 창고)
--     /sweeppoint loot               재료 상자를 지금 자리에 추가 (바라보는 방향)
--     /sweeppoint guard [무기] [체력] 경비를 지금 자리에 추가 (안 쓰면 아래 기본 스펙)
--     /sweeppoint inside             들어왔을 때 서는 자리 = 나가는 자리
--     /sweeppoint street 약국         건물 앞 자리 (길에서는 이름을 꼭 써요)
--     /sweeppoint undo loot · clear guard   마지막 하나 지우기 · 모두 지우기
--     /재료지급 약국 [개수] [ID]     제작 재료 한 세트 받기 (제작이 되는지 확인용)
--     /sweepshow 자리 표시 · /sweepstart 약국 바로 시작 · /sweepstop 모두 끝내기
--------------------------------------------------------------------------------
Config.MaxCrew = 4                 -- 크루(파티) 최대 인원
Config.TimeLimit = 15 * 60         -- 들어간 뒤 제한 시간 (초)
Config.StartLimit = 60 * 60        -- 작전을 받고 들어가기까지 (초)
Config.PlayerCooldown = 30 * 60    -- 끝난 뒤 (성공 · 실패) 그 크루가 다시 할 수 있을 때까지 (초) · 장소마다 따로
Config.LootSeconds = 6             -- 상자 하나 뒤지는 시간 (초)
Config.Lives = { Count = 2, ReviveDelay = 3 }   -- 공용 목숨 · 다시 일어나기까지 (초)
Config.BucketBase = 6500           -- 크루 전용 세션 번호 시작 (bnd_raid 는 6000 부터)

-- 장소
--   Business : 이 사업체를 인수한 갱단만 (bnd_illegal id) · Gangs : 인수하지 않아도 할 수 있는 갱
--   Loot     : 상자 하나를 뒤지면 이 중 하나가 나와요. weight 가 클수록 자주 · min~max 개
--   Guard    : 경비 기본 스펙 (F9 › 설정 탭에서도 바로 바꿔요 · 다음에 나오는 경비부터)
--     Health 체력 (100 = 바로 쓰러짐 · 200 = 보통 사람) · Armor 방탄 0~100 · Accuracy 명중률 0~100
--     Ability 전투 실력 0~2 · Sight 알아채는 거리 (m) · Damage 주는 피해 배율 (1.0 = 플레이어와 같음)
Config.Sites = {
    pharmacy = {
        label = '약국 소탕',
        Alias = '약국',
        Business = 'pandora', BusinessName = '판도라 연구소',
        Gangs = { pandora = true },
        -- 밖: 미션 로우 약국 앞 · 안: 약품 제조실 (바이커 제조실 실내, bob74_ipl)
        Street = vector4(318.2, -1076.7, 29.48, 0.0),        -- ⚠️ 추정값 · /sweeppoint street 약국
        Inside = vector4(997.47, -3200.68, -36.39, 307.0),
        LabStyle = true,                                      -- 실내에 약품 제조 설비를 놓아요 (false = 빈 방)
        Loot = {
            { item = 'chem_reagent',  min = 2, max = 4, weight = 55 },
            { item = 'empty_syringe', min = 1, max = 3, weight = 45 },
        },
        TestExtra = { 'iron_ore', 'copper_ore', 'bandage', 'apple', 'beehive' },   -- /재료지급 때 같이 주는 다른 재료
        LootModels = { 'prop_cs_cardbox_01', 'hei_prop_heist_box' },
        Guard = { Health = 200, Armor = 25, Accuracy = 25, Ability = 1, Sight = 35.0, Damage = 1.0 },
        GuardModels = { 'g_m_m_chemwork_01', 's_m_m_chemsec_01' },
        GuardWeapons = { 'weapon_pistol', 'weapon_microsmg' },
    },
    armory = {
        label = '총기 창고 소탕',
        Alias = '총기',
        Business = 'gunmaker', BusinessName = '불법 총기 제작소',
        Gangs = {},
        -- 밖: 사이프러스 플랫 창고 · 안: 대형 화물 창고 (GTA 온라인 실내)
        Street = vector4(1019.12, -2511.69, 28.30, 0.0),     -- ⚠️ 추정값 · /sweeppoint street 총기
        Inside = vector4(992.38, -3097.87, -38.99, 270.0),   -- ⚠️ 추정값 · /sweeppoint inside 총기
        Ipl = 'ex_exec_warehouse_placement_interior_2_int_warehouse_l_dlc_milo_',
        Loot = {
            { item = 'gun_frame',   min = 1, max = 2, weight = 30 },
            { item = 'gun_trigger', min = 1, max = 2, weight = 30 },
            { item = 'gun_barrel',  min = 1, max = 1, weight = 25 },
            { item = 'optic_lens',  min = 1, max = 2, weight = 15 },
        },
        TestExtra = { 'iron_ore', 'copper_ore', 'wood' },
        LootModels = { 'prop_box_guncase_03a', 'prop_box_guncase_01a', 'hei_prop_heist_box' },
        Guard = { Health = 200, Armor = 50, Accuracy = 30, Ability = 2, Sight = 45.0, Damage = 1.0 },
        GuardModels = { 's_m_y_blackops_01', 's_m_y_blackops_02' },
        GuardWeapons = { 'weapon_smg', 'weapon_pistol', 'weapon_carbinerifle' },
    },
}
