Config = {}

--------------------------------------------------------------------------------
-- 선누도 크리스마스 이벤트 (bnd_xmas)
--   관리자: /선물추가 (서 있는 자리) · /선물삭제 (5m 안) · /선물보기 (모든 자리 지도에) · /크리스마스 시작|종료
--   저장한 자리는 points.json (서버 PC 에만 · git 에 안 올라가요)
--------------------------------------------------------------------------------
Config.ActiveCount = 10        -- 맵에 한 번에 나와 있는 상자 수 (저장한 자리가 더 적으면 자리 수만큼)
Config.RespawnMinutes = 10     -- 몇 분마다 빈 만큼 다른 자리에 채울지
Config.DailyLimit = 10         -- 한 사람이 하루(한국 시간)에 열 수 있는 상자 수 · 0 = 제한 없음
Config.OpenSeconds = 3         -- 상자 여는 시간 (초)
Config.OpenDistance = 1.8      -- [E] 가 뜨는 거리 (m)
Config.Glow = true             -- 상자 주변에 은은한 빛

-- 상자 모양 (랜덤). 게임에 없는 모델이면 ModelFallback 을 써요
Config.Models = { 'm23_2_prop_m32_giftbox_small_01a', 'm23_2_prop_m32_giftbox_long_01a', 'xm3_prop_xm3_present_01a' }
Config.ModelFallback = 'prop_cs_cardbox_01'

-- 무조건 하나씩
Config.Always = { 'christmas_cookie', 'christmas_candy' }

-- 아래 중 하나 (chance 합 = 100)
--   items = 이 중 랜덤 · pick = 서로 다른 것 몇 개 · cash = 현금 (원) · carMax = 차량 판매소에서 파는 이 값 이하 차 한 대
Config.Rewards = {
    { label = '음식', chance = 40, pick = 2, items = {
        'sandwich', 'tosti', 'apple',
        'isak_toast', 'eternal_soup', 'hanjeong_seonjae', 'yoajeong', 'jiro_ramen', 'gorgonzola_pizza', 'golden_apple', 'gwamegi',
        'goldfish', 'cheese_omelet', 'unagi_don', 'vongole_pasta', 'janchi_guksu', 'bomdong_bibimbap', 'gao_tangsuyuk',
    } },
    { label = '현금', chance = 30, cash = 10000000 },
    { label = '총기', chance = 10, pick = 1, items = {   -- 총기 상점 5종 + 불법 총기 제작소 9종
        'weapon_pistol', 'weapon_combatpistol', 'weapon_smg', 'weapon_compactrifle', 'weapon_carbinerifle',
        'weapon_snspistol', 'weapon_heavypistol', 'weapon_machinepistol', 'weapon_microsmg', 'weapon_assaultrifle',
        'weapon_ceramicpistol', 'weapon_revolver', 'weapon_pistol50', 'weapon_appistol',
    } },
    { label = '의료용품', chance = 15, pick = 1, items = { 'bandage', 'revive_kit', 'limit_over_patch', 'recovery_syringe', 'h_patch' } },
    { label = '차량', chance = 5, carMax = 60000000 },
}
Config.CarFallbackCash = 10000000   -- 줄 차가 없을 때 대신 주는 현금 (차량 판매소가 꺼져 있을 때 등)
