Config = {}

-- 단계 (` 키를 짧게 누를 때마다 다음 단계). 거리는 미터
Config.Presets = {
    { 2,  '속삭임' },
    { 8,  '보통' },
    { 15, '크게' },
    { 30, '외침' },
}
Config.Default = 8        -- 처음 들어왔을 때 범위
Config.Min = 1            -- 휠로 줄일 수 있는 최소
Config.Max = 40           -- 휠로 늘릴 수 있는 최대
Config.Step = 1           -- 휠 한 칸에 몇 m

Config.Key = 'GRAVE'      -- ` 키 (숫자 1 왼쪽). 누른 채 휠 = 세밀 조절
Config.ShowRing = true    -- 바꿀 때 발밑에 범위 원 보여 주기
Config.RingSeconds = 2.0  -- 바꾼 뒤 원이 보이는 시간

-- voice_useNativeAudio 가 켜져 있으면 게임 소리 거리가 실제보다 크게 잡혀서 줄여서 넘겨요
-- (pma-voice 기본값 기준 약 0.45). 실제로 들리는 거리가 원보다 넓거나 좁으면 이 숫자만 조절하세요
Config.NativeFactor = 0.45
