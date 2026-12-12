선누도 부동산 — 진짜 집처럼 (12-13)

| 종류 | 들어가는 법 | 잠금 |
| 스토리 집 6채 (프랭클린 · 마이클 · 트레버 트레일러 · 프랭클린 이모 · 플로이드 · 레스터) | 진짜 현관문으로 걸어서 ([E] 없음) | 현관문 (qb-doorlock 열쇠 = 집주인 + 허용 목록) |
| 아파트 · 펜트하우스 10곳 | 로비 [E] 엘리베이터 → 집 앞 복도 → 진짜 집 문 | 집 문 (qb-doorlock 열쇠) |
| 스틸트 하우스 8채 | 현관 [E] (현관이 가짜라서 순간이동) | [X] 또는 MDT |
- 잠금은 어디서든: 진짜 문 앞에서 qb-doorlock 키, 입구에서 [X], MDT '문 잠그기' (모두 같은 문을 잠가요)
- 허용 목록: /houseallow 서버ID · /housedeny 서버ID · /houselist → 진짜 문 열쇠도 같이 바뀌어요
- 스토리 집은 집 근처(25m)에 오면 가구가 보이고, 집 안에서 MDT '집 꾸미기'
가격은 원 단위.

쉬운 세팅: /housesetup (god) — 타자 없이 메뉴로
  집 고르기 → '입구를 지금 자리로' · '엘리베이터/집 안 도착 자리를 지금 자리로' · '이 집 안으로 이동'
  ✗ 문: 이름 → 문을 바라보고 좌클릭 (초록 테두리), 우클릭 취소. 잠김 켜짐 · 잠금 해제 불가 꺼짐 · 거리 2 로 자동
  ✓ 문 → 다시 고르기 / 지우기.  열쇠는 바로 집주인 · 허용 목록에게 가요

처음 세팅 (관리자, 명령어로 할 때)
1. PR 머지 → update.bat → 서버 재시작
2. 입구: 진짜 현관(아파트는 1층 건물 문) 앞에서  /propertypoint 매물이름 entrance
   같은 건물 집들은 같은 자리에서
3. 아파트 복도 엘리베이터 자리: /propertygo 매물이름 → 복도의 엘리베이터 앞에서  /propertyinside
   스토리 집 기준점(가구 기준)은 손대지 않아도 돼요
4. 진짜 문 등록 (god, /newdoor)
   설정 파일 이름: sunnudo_houses   잠김(locked) 켜기   잠금 해제 불가(cantunlock) 끄기   직업 · 갱 · 아이템 비우기
   총을 들고 오른쪽 클릭으로 문 조준(하얀 테두리) → 왼쪽 클릭
   Unique Identifier (이름 그대로):
     franklin_front · michael_front · michael_garden · trevor_trailer · aunt_front · floyd_front · lester_front
     eclipse_ph1_door · eclipse_ph2_door · eclipse_ph3_door · eclipse_apt3_door
     integrity_28_door · integrity_30_door · delperro_4_door · delperro_7_door · majestic_2_door · tinsel_42_door
   열쇠는 30초 안에 자동으로 집주인 · 허용 목록에게 가요 (안 팔린 집은 잠김)
   잘못 만든 문: /deldoor (가까운 문 이름) → /deldoor 이름
