선누도 카지노 (bnd_casino) — 다이아몬드 카지노 안 (bob74_ipl 실내, 맵 파일 없음)

할 수 있는 것
· 카지노 바: NPC 바텐더에게 [E] → 주문하기 → 편의점과 같은 주문 화면 (여러 개 골라서 현금 / 카드 결제, 메뉴 · 가격은 Config.Bar.Menu)
· 칩 교환소: 현금 ↔ 카지노 칩 (아이템 casinochips, 칩 1개 = 1원). 칩은 1만 개 단위로만 사고팔아요.
  사고팔 때 수수료 5% → 카지노 금고 → 카지노를 가진 갱단 보스가 칩 교환소에서 [금고 수익 받기] (통장으로)

갱단 카지노
· 관리자가 주인 갱단을 정해요:  /casinoowner 갱단이름 (한글 이름 그대로, 키도 돼요 · 목록은 /casinoowner 목록)   · 주인 없애기 /casinoowner none · 지금 주인 보기 /casinoowner
· 주인 갱단이 얻는 것
  - 칩 수수료 5% (금고에 모여서 보스가 받아 가요, 보스가 접속해 있지 않아도 쌓여요)
  - 카지노 펜트하우스 (카지노 정문 옆 [E] 펜트하우스 · bnd_portal 1번): 주인 갱단 조직원 모두 들어가요 (등급은 Config.Owner.PenthouseGrade)
  - 카지노 바 매상: NPC 바텐더가 파는 술 · 음식 값이 카지노 금고로 가요 (Config.Bar.ToSafe)
  - 관리자는 어디든 들어가요
· 블랙잭 (딜러와, 최대 4명): 걸기 → 히트 / 스탠드 / 더블다운. 블랙잭 3:2, 딜러는 소프트 17 에서 멈춰요. 스플릿은 없어요.
· 슬롯머신 (한 대에 한 명): 릴 3개, 같은 그림 3개 · 체리 2개면 당첨. 기본 배당은 오래 돌리면 약 95.6% 를 돌려줘요.
· 텍사스 홀덤 (플레이어끼리, 최대 4명, 노리밋): 바이인으로 앉고, 일어나면 남은 칩을 돌려받아요.
  두 명 이상 앉으면 시작. 차례 시간을 2번 연속 넘기면 자리에서 일어나요. 카지노 수수료는 기본 0%.
· 카드와 돈 계산은 모두 서버가 해요. 접속이 끊겨서 못 받은 칩은 다음 접속 때 드려요.

카지노 들어가기
· 카지노 정문 [E] 카지노 안 (bnd_portal 3번) ↔ 안쪽 [E] 카지노 밖

처음 세팅 (관리자)
1. 카지노 안으로 들어가요.
2. 칩 교환소: 창구 앞에 서서 창구를 바라보고                 /casinocashier
   카지노 바: 바 카운터 손님 자리에 서서 바텐더 쪽을 바라보고   /casinobar  (바텐더는 카운터 건너편 1.3m)
3. 테이블 놓기: 테이블을 놓고 싶은 곳에서, 손님이 설 자리에 서서 테이블 쪽을 바라보고
     /casinotable add blackjack
     /casinotable add holdem
     /casinotable add slots      (슬롯머신은 내 앞 0.9m, 번호마다 모양이 달라요 · 의자는 기계 모델에 붙어 있어요)
   → 내 앞 1.3m 에 테이블과 딜러가 깔려요.
   앉기를 누르면 내 자리 의자에 앉아요 (테이블 모델의 의자 위치를 써요).
   공중에 뜨거나 파묻히면 config.lua 의 Config.Sit 높이를 조절해 주세요 (F9 › 설정 탭).
   슬롯머신 의자는 Config.Sit.SlotSeat (Forward 앞뒤 · Side 옆 · Height 높이) 로 맞춰요.
   카지노에 원래 있는 테이블을 쓰려면 그 테이블 앞에서   /casinotable add 게임 noprop  (근처 3m 의 원래 테이블 의자에 앉아요)
4. 잘못 놓았으면 그 테이블 옆에서 /casinotable del  ·  목록 /casinotable list
   자리는 bnd_casino/tables.json 에 저장돼요.

설정: config.lua (최소/최대 베팅 · 시간 · 블라인드 · 바이인 · 수수료 · 딜러/직원 모델) — F9 › 설정 탭에서도 바꿀 수 있어요.

소리 파일 (html/sounds)
· slotmachine.mp3 : 슬롯 릴 도는 소리
· chips.mp3       : 포커 칩 소리 — "Poker Chips" by Daniel Simon, SoundBible.com, CC BY 3.0 (출처 표시 필요)
· shuffle.mp3     : 카드 섞는 소리 (블랙잭 · 홀덤 판이 끝날 때)
· card.mp3        : 카드 소리 (나눠 주기 · 히트 · 플랍 · 공개 · 폴드)
· 볼륨: config.lua Config.Sound (Slot · Card · Table)
