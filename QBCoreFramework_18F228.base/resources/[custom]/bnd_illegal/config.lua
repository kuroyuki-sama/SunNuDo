Config = {}

--------------------------------------------------------------------------------
-- 선누도 불법 사업체 인수 (bnd_illegal)
--   언더그라운드 한실장(갱단 창설 브로커) → [불법 사업체 인수] → 목록 창
--   규칙 (봉누도2): 극악 평판 조직원이 직접 인수 · 갱단마다 하나만 · 사업체마다 주인 갱단 하나
--------------------------------------------------------------------------------
Config.MaxRep = -1000          -- 인수 버튼을 누르는 사람의 평판이 이 값 이하 (극악)
Config.PayWith = 'cash'        -- 인수 비용을 내는 돈: 'cash' 현금 · 'bank' 통장

-- 사업체 목록 (ready = false 는 목록에 '준비 중'으로만 보이고 인수할 수 없어요. 기능을 만들면 true 로)
--   cost = 인수 비용 (원) · perks = 인수하면 할 수 있는 일 · items = 창에 그림으로 보여 줄 아이템
Config.Businesses = {
    { id = 'pandora', icon = 'flask', name = '판도라 연구소', ready = true, cost = 100000000,
        desc = '특수 약품을 만드는 비밀 연구소예요.',
        perks = { '언더그라운드 약품 작업대를 조직원 모두 사용', '약품 4종 제작 · 거래' },
        items = { 'revive_kit', 'limit_over_patch', 'recovery_syringe', 'h_patch' } },
    { id = 'smuggle', icon = 'ship', name = '밀수업체', ready = false, cost = 100000000, desc = '금지된 물건을 몰래 들여와요.' },
    { id = 'gunmaker', icon = 'gun', name = '불법 총기 제작소', ready = true, cost = 100000000,
        desc = '상점에 없는 총기와 총기 부품을 만드는 제작소예요.',
        perks = { '언더그라운드 총기 제작대를 조직원 모두 사용', '총기 9종 · 총기 부품 7종 제작' },
        items = { 'weapon_snspistol', 'weapon_pistol50', 'weapon_microsmg', 'weapon_assaultrifle', 'smallscope_attachment', 'suppressor_attachment', 'clip_attachment', 'drum_attachment' } },
    { id = 'tuning', icon = 'car', name = '불법 튜닝소', ready = false, cost = 100000000, desc = '규정을 넘는 차량 개조를 해요.' },
    { id = 'blackmarket', icon = 'box', name = '블랙 마켓', ready = false, cost = 100000000, desc = '불법 물품을 사고팔아요.' },
    { id = 'whisper', icon = 'ear', name = '위스퍼', ready = false, cost = 100000000, desc = '도시의 정보를 다뤄요.' },
    { id = 'launder', icon = 'cash', name = '자금 세탁소', ready = false, cost = 100000000, desc = '검은돈을 깨끗한 돈으로 바꿔요.' },
}
