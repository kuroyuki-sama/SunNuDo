# SunNuDo
선누도 개발 프로젝트 (FiveM · QBCore)

## 받는 법
1. GitHub Desktop 으로 이 저장소를 Clone 해요.
2. `QBCoreFramework_18F228.base` 폴더가 서버 폴더예요. (txAdmin 에서 이 폴더를 서버 데이터로 지정)
3. 그 안의 `server.cfg.example` → `server.cfg` 로 복사해요.
4. `secret.cfg.example` → `secret.cfg` 로 복사하고 **자기** 라이선스 키와 DB 비밀번호를 넣어요.
5. 업데이트는 GitHub Desktop 의 **Fetch → Pull** 만 누르면 돼요.

## 규칙
- `server.cfg`, `secret.cfg`, 키 · 비밀번호 · 웹훅은 절대 올리지 않아요. (.gitignore 에 들어 있어요)
- 선누도 모드: `resources/[custom]/bnd_*` · 꺼 둔 QBCore 모드: `resources/[off]`
- 자세한 구조는 `선누도_공동개발_노트.md`

## VS Code 로 작업할 때
- 확장 2개 설치 (저장소를 열면 오른쪽 아래에 "추천 확장 설치" 가 떠요)
  - **Lua** (sumneko.lua)
  - **CfxLua IntelliSense (CommunityOx)** (communityox.cfxlua-vscode-cox) — FiveM 함수(CreateThread, GetEntityCoords …)를 알려 줘요
- 설치 뒤 `Ctrl+Shift+P` → **Developer: Reload Window**
- `Undefined global` 은 **편집기 경고**일 뿐, 게임 · 서버 오류가 아니에요
- `cache/`, `db/` 는 서버가 켜질 때 자동으로 다시 만들어요 (깃허브에 안 올려요)
