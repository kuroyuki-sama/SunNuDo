선누도식 조직·직업 기본 세팅 (bnd_jobs) - QBCore용
====================================================

이 모드가 하는 일
- '선누도 시청' 직업을 새로 만들어요. (공무원 / 비서실장 / 부시장 / 시장)
- 시민 조직 3개를 만들어요. (흑수협 / 해영그룹 / 씨드머니)
- 시청 부시장 이상이 쓸 수 있는 공지 명령어(/notice)를 추가해요.
- 경찰, EMS, 방송국, 교통정비공사는 QBCore에 원래 있는 직업을 그대로 써요.
  (경찰 police / EMS ambulance / 방송국 reporter / 교통정비공사 mechanic)
- qb-core 파일은 건드리지 않아요. 폴더만 넣으면 돼요.


1. 설치
-------
1) 압축을 풀면 나오는 bnd_jobs 폴더를 서버의 resources\[custom] 폴더 안에 넣어요.
   (안쪽에 fxmanifest.lua 파일이 바로 보이는 폴더가 bnd_jobs예요)
2) server.cfg 맨 아래에 ensure [custom] 줄이 있는지 확인해요.
   없으면 맨 아래에 한 줄 추가해요.  ->  ensure [custom]
3) txAdmin에서 Restart를 눌러요.
4) txAdmin Live Console에 아래처럼 초록색 줄이 나오면 성공이에요.
   [bnd_jobs] 직업 등록 완료: 선누도 시청 (cityhall)
   [bnd_jobs] 조직 등록 완료: 흑수협 (heuksu)  ... 등


2. 사람 배정하기 (관리자가 게임 채팅창에 입력)
----------------------------------------------
[ID]는 txAdmin 플레이어 목록에 나오는 번호예요.

  시장           /setjob [ID] cityhall 3
  부시장         /setjob [ID] cityhall 2
  공무원         /setjob [ID] cityhall 0

  경찰청장       /setjob [ID] police 4
  경찰(순경)     /setjob [ID] police 0      (0~4, 숫자가 클수록 높은 계급)

  병원장         /setjob [ID] ambulance 4
  구급대원       /setjob [ID] ambulance 0   (0~4)

  기자           /setjob [ID] reporter 0
  교통정비공사   /setjob [ID] mechanic 0    (0~4, 4가 사장)

  흑수협 보스    /setgang [ID] heuksu 3
  흑수협 조직원  /setgang [ID] heuksu 0     (0~3)
  해영그룹       /setgang [ID] haeyoung 0~3
  씨드머니       /setgang [ID] seedmoney 0~3

  배정을 풀 때   /setjob [ID] unemployed 0   /   /setgang [ID] none 0

- 직업과 조직은 따로라서, 한 사람이 '기자'이면서 '흑수협 조직원'일 수도 있어요.
- 본인 직업과 조직은 /job, /gang 으로 확인할 수 있어요.


3. 20명판 추천 배정
-------------------
  시청      1~2명   (시장 cityhall 3, 필요하면 공무원 cityhall 0)
  경찰      3명     (police 4 / 1 / 0)
  EMS       2명     (ambulance 4 / 0)
  시민      13~14명 (흑수협 4, 해영그룹 4, 씨드머니 4, 나머지는 무소속)
  기자·교통정비공사는 시민 중에서 겸직으로 배정


4. 시청 공지
------------
시청 부시장(2) 이상이 게임 채팅창에  /notice 오늘 밤 9시 시장 선거 시작  처럼 치면
모든 사람의 채팅창과 알림에 [선누도 시청] 공지가 떠요.
공지를 쓸 수 있는 등급은 config.lua 의 Config.NoticeMinGrade 에서 바꿀 수 있어요.


5. 조직 이름 바꾸기 / 추가하기
------------------------------
config.lua 를 메모장으로 열어서 고치면 돼요. 고친 뒤에는 '다른 이름으로 저장'에서
인코딩이 UTF-8 인지 확인하고 저장한 다음, 서버를 Restart 하세요.
- 한글 이름(label, name)은 언제든 바꿔도 돼요.
- 영어 이름(heuksu 같은 것)은 사람을 배정한 뒤에는 바꾸지 마세요.
  바꾸면 그 조직에 있던 사람들이 무소속이 될 수 있어요.


6. (선택) 경찰·EMS·방송국·교통정비공사 이름을 한글로 바꾸기
------------------------------------------------------------
QBCore 기본 직업은 이름이 영어로 나와요. 한글로 바꾸고 싶을 때만 하세요.
qb-core 파일을 직접 고치는 거라 꼭 서버 폴더를 백업한 다음에 하세요.

1) resources\[qb]\qb-core\shared\jobs.lua 를 메모장으로 열어요.
2) Ctrl+F 로 직업 이름(police 등)을 찾아서, 그 직업 블록 안의
   '따옴표 안 글자만' 아래 표처럼 바꿔요. 따옴표, 쉼표, 괄호는 절대 지우지 마세요.
3) UTF-8 로 저장하고 서버를 Restart 해요.

  [police 블록]
    'Law Enforcement' -> '선누도 경찰청'
    'Recruit' -> '순경'   'Officer' -> '경장'   'Sergeant' -> '경사'
    'Lieutenant' -> '경위'   'Chief' -> '경찰청장'

  [ambulance 블록]
    'EMS' -> '선누도 병원'
    'Recruit' -> '수습 구급대원'   'Paramedic' -> '구급대원'   'Doctor' -> '의사'
    'Surgeon' -> '전문의'   'Chief' -> '병원장'

  [reporter 블록]
    'Reporter' -> '선누도방송국'
    'Journalist' -> '기자'

  [mechanic 블록]  (mechanic2, mechanic3 말고 그냥 mechanic)
    'LS Customs' -> '선누도 교통정비공사'
    'Recruit' -> '수습 기사'   'Novice' -> '기사'   'Experienced' -> '선임 기사'
    'Advanced' -> '정비반장'   'Manager' -> '사장'

  주의: 'Recruit', 'Chief' 같은 글자는 여러 직업에 똑같이 있어요.
        '모두 바꾸기'를 쓰지 말고, 해당 직업 블록 안에서만 하나씩 바꾸세요.


7. 문제가 생기면
----------------
- Live Console에 빨간 줄([bnd_jobs] ... 실패, SCRIPT ERROR 등)이 나오면
  그 줄을 통째로 복사해서 보내 주세요.
- /setjob 했는데 '직업이 없다'는 오류가 나면, Live Console 맨 위쪽에
  [bnd_jobs] 직업 등록 완료 줄이 있었는지 먼저 확인해 주세요.
