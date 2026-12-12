선누도 bnd_property 1.1

핵심
- 1인 1채 (citizenid UNIQUE)
- 부동산 휴대폰 앱 → 대형 MDT 매물 화면
- MDT에서 집 구매/판매
- MDT에서 집 내부 사진 미리보기
- 미판매 주택은 MDT의 "실내 둘러보기"로 실제 쉘 미리보기 가능
- 집은 기본 사유지
- 집주인이 현관에서 문 잠금/해제를 할 수 있음
- 잠금이 풀려도 허용 목록(citizenid)에 있는 사람만 입장 가능
- 허용 목록에서 제거된 사람은 집 내부에 있어도 서버가 자동으로 밖으로 내보냄
- 가구 배치 저장/복원
- 기존 keyholders 컬럼은 호환용으로 남겨두고 기존 키가 있으면 허용 목록으로 마이그레이션

설치
1. 기존 bnd_property 폴더를 이 버전으로 교체해요.
2. oxmysql을 쓰고 있다면 qb_property.sql을 한 번 실행해도 되고, 서버 시작 시 테이블/새 컬럼을 자동 확인해요.
3. bnd_mdt와 bnd_phone도 함께 배포본에 들어 있어요. 세 리소스를 같이 교체해요.
4. bnd_mdt는 bnd_property에 의존하도록 바뀌었어요.

일반 사용
- 휴대폰 홈 → 부동산 → 대형 MDT가 열려요.
- 매물 선택 → 사진 확인 → 구매 / 실내 둘러보기
- 내 집 → 문 잠금/해제, 집 들어가기, 판매, 허용 인원 관리
- 집 현관에서 [E]
  · 미판매: 부동산 MDT 매물 화면
  · 집주인: 문 잠금/해제
  · 허용자 + 문 열림: 입장
  · 그 외: 사유지 안내

사진 등록
- 휴대폰 카메라로 실제 GTA 집/내부를 찍어서 갤러리에 저장해요.
- 관리자 상태에서 가장 최근 갤러리 사진을 매물 사진으로 등록할 수 있어요.
  /propertyphoto 집ID 1-3
- 등록된 사진은 MDT의 큰 미리보기와 매물 카드에 표시돼요.
- 삭제: /propertyphoto_clear 집ID 1-3

관리자 좌표
/propertypoint 집ID entrance
/propertypoint 집ID garage
/propertyenable 집ID on|off

집 꾸미기
/propertydecorate
- 집주인만 가능
- WASD 이동, Q/E 높이, Z/X 회전, SPACE 배치, BACKSPACE 취소

주의
- 현재 Config.Properties의 좌표는 샘플 매물이에요. 현재 서버에서 실제 미사용 건물인지 게임 안에서 확인하고 /propertypoint로 맞춰 주세요.
- 집 문은 현재 "사유지 잠금 상태"를 서버에서 판정하는 방식이에요. GTA 기본 도어의 실제 개폐 애니메이션은 건물마다 door model/hash가 달라 별도 매물 설정이 필요해요.
