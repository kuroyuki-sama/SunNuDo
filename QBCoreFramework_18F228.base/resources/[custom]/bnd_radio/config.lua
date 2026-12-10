Config = {}

-- 채널 이름 (없는 채널은 "무전 CH 번호" 로 보여요)
Config.ChannelNames = {
    [1] = '경찰 무전',
    [2] = 'EMS 무전',
    [3] = '경찰 · EMS 합동',
}

Config.Squelch = true          -- 무전 말하기 시작 · 끝날 때 "지직" 소리
Config.SquelchOthers = true    -- 다른 사람이 무전으로 말할 때도 지직 소리
Config.ShowList = true         -- 오른쪽 위 무전 참여자 목록
Config.MaxNames = 12           -- 목록에 보여 줄 최대 인원
