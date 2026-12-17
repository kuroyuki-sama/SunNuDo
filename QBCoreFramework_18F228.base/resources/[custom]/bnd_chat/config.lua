Config = {}

Config.Key = 'T'              -- 채팅 여는 키 (게임 설정 › 키 설정 › FiveM 에서 바꿀 수 있어요)
Config.Range = 20.0           -- 이 거리(m) 안에 있는 사람에게만 채팅이 보여요 (머리 위 말풍선 + 채팅 기록)
Config.MaxLength = 120        -- 한 번에 쓸 수 있는 글자 수
Config.Cooldown = 1.0         -- 채팅 간격 (초) · 도배 막기
Config.BubbleSeconds = 7      -- 머리 위 말풍선이 떠 있는 시간 (초) · bnd_identity 이름표 위에 떠요
Config.LogSeconds = 10        -- 새 채팅이 오면 왼쪽 채팅 기록이 이 시간 동안 보였다가 사라져요
Config.LogMax = 40            -- 채팅 기록 최대 줄 수
Config.BlockDefaultChat = true   -- 기본 채팅창(T) 입력 막기
