Config = {}

-- 그룹 = 공무직이 아닌 조직 (지금은 QBCore 갱단. 사업체 · 불법 사업체도 나중에 같은 그룹 MDT 를 써요)
Config.MaxMembers = 8               -- 공무직 제외 모든 그룹 최대 인원 (봉누도2 기준)
Config.MaxRanks = 8                 -- 계급은 최대 몇 개까지
Config.InviteSeconds = 30           -- 고용(초대) 응답 시간
Config.OneGroupOnly = true     -- 갱단과 사업체 중 하나만 할 수 있어요 (false 면 둘 다 가능)
Config.GangJoinMaxRep = -200        -- 갱단은 평판이 이 값 이하(악명 · 흉악 · 극악)인 사람만 고용할 수 있어요

-- 공용 계좌: 구성원이 번 돈의 몇 %가 자동으로 들어가요 (사장 · 두목이 MDT 에서 0~50% 로 바꿔요)
-- 공용 계좌 (갱단 · 사업체): false = 기능 끔 (번 돈 자동 입금 · 입금 · 비율 없음 · MDT 메뉴 숨김)
--   예전에 쌓인 잔액이 있으면 그 잔액이 0 이 될 때까지만 [공용 계좌] 에서 출금할 수 있어요
Config.Account = false
Config.DefaultRate = 10
Config.MaxRate = 50
-- 이런 이유로 들어온 돈만 "번 돈"으로 쳐요 (QBCore AddMoney 의 reason 앞부분)
Config.EarnReasons = {
    'bnd-cook', 'bnd-shop', 'bnd-business', 'bnd-work-', 'bnd-crime-', 'bnd-heist-', 'bnd_pve:', 'bnd-underground-fence', 'bnd-hideout-launder',
    'bnd_dirtymoney:wash_payout', 'bnd-logi-', 'bnd-truck-run', 'bnd-taxi', 'bnd-mechanic',
}
Config.SkipWords = { 'refund', 'deposit' }   -- 이 단어가 들어간 건 환불이라 빼요
-- 이 중 합법적인 벌이 → 사업체에 다니면 사업체 공용 계좌로 (아니면 갱단으로)
Config.BusinessEarnReasons = { 'bnd-work-', 'bnd-logi-', 'bnd-truck-run', 'bnd-taxi', 'bnd-mechanic', 'bnd-cook', 'bnd-shop', 'bnd-business' }

-- 처음 만들어지는 계급 (위에서부터 높은 계급). boss = 두목 · 사장 (모든 권한, 1명)
--   권한: notice 공지 쓰기 · hire 고용 · fire 해고 · rank 직급 변경 · account 공용 계좌 관리 · admin 관리자(계급 · 이모지 · 기록)
Config.DefaultRanks = {
    gang = {
        { id = 'boss', name = '두목', boss = true },
        { id = 'r3', name = '간부', perms = { notice = true, hire = true, rank = true } },
        { id = 'r2', name = '행동대원', perms = {} },
        { id = 'r1', name = '조직원', perms = {} },
    },
    business = {
        { id = 'boss', name = '사장', boss = true },
        { id = 'r3', name = '간부', perms = { notice = true, hire = true, rank = true } },
        { id = 'r1', name = '직원', perms = {} },
    },
}
Config.PermLabels = { notice = '공지 작성', hire = '고용', fire = '해고', rank = '직급 변경', account = '공용 계좌', admin = '관리자' }

Config.KeepPosts = 80      -- 게시판 · 공지 · 채팅 · 기록은 최근 이만큼만 남겨요
Config.KeepChat = 120
Config.KeepLog = 150
