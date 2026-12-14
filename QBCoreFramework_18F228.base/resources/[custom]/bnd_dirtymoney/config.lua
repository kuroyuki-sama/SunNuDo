Config = {}

--------------------------------------------------------------------------------
-- 1. 기본 검은돈 아이템 설정 (F9 › ⚙ 설정에서 바로 수정 가능)
--------------------------------------------------------------------------------
Config.ItemName = 'black_money'          -- 기본 검은돈 아이템 코드 (1개 = 1원 단위)
Config.ItemLabel = '검은돈'              -- 인벤토리에 표시될 이름
Config.AutoRegisterItem = true           -- true 면 서버 시작 시 items.lua 에 없어도 자동으로 등록해요

-- 검은돈으로 취급할 전체 아이템 목록 (소지액 합산 · 세탁 · 경찰 압수 시 모두 포함)
Config.DirtyItems = {
    { name = 'black_money', label = '검은돈',        unitValue = 1,     useWorth = false },
    { name = 'dirty_money', label = '미세탁 지폐',    unitValue = 1,     useWorth = false },
    { name = 'markedbills', label = '표식 지폐 다발', unitValue = 50000, useWorth = true },
}

--------------------------------------------------------------------------------
-- 2. 화면 HUD 및 개인 간 전달 설정
--------------------------------------------------------------------------------
Config.ShowHud = true                    -- 검은돈을 1원 이상 소지 중일 때 화면 우측 상단에 잔액 표시
Config.TransferMaxDistance = 4.0         -- /검은돈전달 명령어로 건네줄 수 있는 최대 거리 (m)
Config.TransferMinAmount = 1000          -- 한 번에 전달할 수 있는 최소 검은돈 (원)
Config.TransferMaxAmount = 100000000     -- 한 번에 전달할 수 있는 최대 검은돈 (원)

--------------------------------------------------------------------------------
-- 3. 경찰 검은돈 압수 설정 (/검은돈압수)
--------------------------------------------------------------------------------
Config.PoliceJobs = { 'police' }         -- 검은돈을 압수할 수 있는 경찰 직업 목록
Config.SeizeDistance = 4.0               -- 압수 가능한 최대 거리 (m)
Config.SeizeRequireRestrained = true     -- true 면 수갑이 채워졌거나 기절한 대상에게만 압수할 수 있어요
Config.SeizeOfficerBonusPercent = 10     -- 압수 금액 중 담당 경찰에게 지급할 포상금 비율 (%, 0이면 미지급)

--------------------------------------------------------------------------------
-- 4. 비밀 자금 세탁소 설정 (/dirtypoint launder <번호> 로 위치 이동 가능)
--------------------------------------------------------------------------------
Config.AllowPoliceLaunder = false        -- false 면 경찰 직업군은 자금 세탁기를 이용할 수 없어요
Config.LaunderMinAmount = 10000          -- 최소 세탁 가능 금액 (원)
Config.LaunderCooldown = 30              -- 개인별 세탁기 재사용 대기시간 (초)

-- 세탁 방식 2가지 (수수료 · 작업 시간 · 경찰 신고 확률)
Config.WashModes = {
    careful = {
        label = '저속 정밀 세탁',
        feePercent = 12,                 -- 수수료 12% (88%를 깨끗한 현금으로 수령)
        durationSec = 15,                -- 작업 시간 (초)
        alertChance = 15,                -- 기준 금액 초과 세탁 시 경찰 신고 확률 (%)
    },
    fast = {
        label = '고속 대량 세탁',
        feePercent = 20,                 -- 수수료 20% (80%를 깨끗한 현금으로 수령)
        durationSec = 7,                 -- 작업 시간 (초)
        alertChance = 45,                -- 기준 금액 초과 세탁 시 경찰 신고 확률 (%)
    },
}

Config.AlertThreshold = 300000           -- 이 금액(원) 이상 한 번에 세탁하면 경찰 신고 확률이 적용돼요
Config.PoliceTrackSeconds = 180          -- 신고 발동 시 경찰 지도에 용의자가 추적되는 시간 (초)

-- 검은돈 세탁은 언더그라운드(뒷골목 브로커) 옆 세탁기에서만 해요.
--   세탁기는 브로커를 따라 다녀요: 관리자가 /ugsetbroker 로 브로커를 옮기면 세탁기도 같이 옮겨져요.
--   세탁기 모양 · 브로커와의 거리는 bnd_underground/config.lua 의 Config.Washer 에서 바꿔요.
Config.UndergroundWasher = {
    Enabled = true,
    Name = '언더그라운드 세탁기',
}

-- 예전 비밀 세탁소 (코인빨래방 · 샌디 폐창고) 는 없앴어요. 다시 쓰려면 여기에 { name = , coord = vector4(...) } 를 넣으세요.
Config.LaunderSpots = {}
