Config = {}

Config.Distance = 10.0         -- 이름표가 보이는 거리 (m)
Config.ShowKey = 'K'           -- 신분증 꺼내기 키 (게임 설정 > 키 설정 > FiveM 에서 바꿀 수 있어요)
Config.CloseKey = 'X'          -- 화면에 뜬 신분증 닫기 키
Config.ShowDistance = 3.0      -- 신분증을 꺼냈을 때 보이는 거리 (m) — 이 안에 있는 사람 모두에게 보여요
Config.CardSeconds = 10        -- 신분증이 머리 위에 떠 있는 시간 (초)
Config.CardDistance = 15.0     -- 머리 위 신분증이 보이는 최대 거리 (m)
Config.CardScale = 0.75        -- 머리 위 신분증 크기 (가까이 있을 때, 멀어지면 작아져요)
Config.CardTitle = 'SUNNUDO ID CARD'
Config.Mayor = '선누도 시장'
Config.BubbleDistance = 20.0   -- 채팅 말풍선(bnd_chat)이 보이는 거리 (m) · 이름표를 모르는 사람이어도 말풍선은 떠요
Config.BubbleSeconds = 7      -- 말풍선이 떠 있는 시간 (초)
Config.ShowSelf = true         -- 내 머리 위에도 내 이름표 보이기 (다른 사람 이름은 신분증을 서로 보여 준 뒤에만 보여요)
Config.ShowTalking = true      -- 말하는 사람 이름 옆에 스피커 표시
Config.AdminSeeIds = true      -- 관리자는 이름표 옆에 플레이어 번호가 같이 보여요
Config.CivilianLabel = '시민'  -- 직업이 없을 때 이름 위 배지

--------------------------------------------------------------------------------
-- 머리 위 이름표 배지 (직업별 색 · 글자)
--   boss   = 그 직업의 보스 등급(isboss)인 사람
--   member = 나머지 직원
--   dark   = true 면 배지 글자를 검게 (밝은 색 배지라 흰 글자가 안 보일 때)
-- 여기 없는 직업 · 무직은 "시민" (갱에 들어가 있으면 보라색)
--------------------------------------------------------------------------------
Config.Tags = {
    police    = { color = '#3d6fe0', border = '#8fb0ff', boss = '경찰 · 청장',        member = '경찰 · 순경' },
    ambulance = { color = '#e0453f', border = '#ff9c96', boss = 'EMS · 병원장',       member = 'EMS · 의사' },
    reporter  = { color = '#ffb36b', border = '#ffd9b0', boss = '방송국 · 편집국장',  member = '방송국 · 기자',      dark = true },
    traffic   = { color = '#ffe07a', border = '#fff2bf', boss = '교통정비공사 · 대표', member = '교통정비공사 · 기사', dark = true },
    cityhall  = { color = '#ffffff', border = '#d9dde3', boss = '시청 · 시장',        member = '시청 · 공무원',      dark = true },
}
Config.CivilianTag = { color = '#2ea862', border = '#86e0ab', text = '시민' }   -- 일반 시민
Config.GangTag     = { color = '#8a4fd6', border = '#c7a6ff', text = '갱단' }   -- 갱단원: 머리 위에 '갱단 이름 · 계급' (보라색)

-- 직업 · 갱으로 배지 정하기 (서버 · 게임 둘 다 써요)
function Config.TagFor(job, gang)
    job, gang = job or {}, gang or {}
    -- 갱단 소속이면 직업보다 먼저: '갱단 이름 · 계급' (보라색)
    if gang.name and gang.name ~= 'none' then
        local g = Config.GangTag
        local label = (gang.label and gang.label ~= gang.name) and gang.label or g.text
        local rank = type(gang.grade) == 'table' and gang.grade.name or ''
        return { t = (rank ~= '' and (label .. ' · ' .. rank) or label), c = g.color, b = g.border, dark = false }
    end
    local t = Config.Tags[job.name or '']
    -- 퇴근하면 이름표는 '시민' (직업은 그대로, 출근하면 다시 직업 배지)
    if t and job.onduty == false then t = nil end
    if t then
        local boss = job.isboss == true or (type(job.grade) == 'table' and job.grade.isboss == true)
        return { t = boss and t.boss or t.member, c = t.color, b = t.border, dark = t.dark == true }
    end
    local g = Config.CivilianTag
    return { t = g.text, c = g.color, b = g.border, dark = false }
end

-- 이름표 위치: 몸 중심에서 이만큼(m) 위 (머리 위에 고정, 흔들림 없이)
Config.TagHeight = 1.22        -- 걸을 때
Config.TagHeadCar = 0.42       -- 차 · 지하철 안 (앉은 사람 머리 위로 이만큼)
Config.TagSmooth = 0.35        -- 따라가는 부드러움 (0.1 = 아주 부드럽게 · 1.0 = 바로바로)
