# tidy

다운로드·바탕화면에 쌓이는 파일을 규칙대로 자동 정리하는 macOS용 개인 도구입니다.
로그인하면 백그라운드에서 폴더를 감시하고, 스크린샷은 바로, 나머지 파일은 받은 지 하루가 지나면 `~/Downloads` 안의 분류 폴더로 옮깁니다. 받은 직후에는 제자리에 있어서 바로 열어볼 수 있습니다.

```
~/Downloads
├── 스크린샷/    ← 바탕화면·다운로드의 스크린샷, 화면 기록
├── 이미지/      ← png, jpg, heic, gif, webp … (하루 뒤)
├── 문서/        ← pdf, docx, xlsx, pptx, hwp, txt, md … (하루 뒤)
├── 압축파일/    ← zip, 7z, rar, tar, gz (하루 뒤)
└── 설치파일/    ← dmg, pkg (하루 뒤, 설치파일 폴더에 들어온 지 7일이 지나면 휴지통으로)
```

## 특징

- **안전하게 옮깁니다**: 삭제하지 않고 휴지통으로만 보냅니다. 같은 이름이 있으면 `파일 (1).pdf`처럼 번호를 붙이고 덮어쓰지 않습니다.
- **되돌릴 수 있습니다**: 모든 이동을 기록하고 `tidy undo`로 마지막 정리를 되돌립니다.
- **받는 중인 파일은 건드리지 않습니다**: `.crdownload`, `.download`, `.part` 같은 미완성 다운로드와 Finder·AirDrop이 복사 중인 파일은 건너뜁니다. 파일 크기와 수정 시각이 몇 초 동안 그대로일 때만 옮깁니다.
- **한글 파일명을 제대로 맞춥니다**: macOS가 자모를 분리해 저장한 파일명(NFD)도 규칙과 같게 비교합니다.
- **설정 앱이 있습니다**: 규칙과 감시 폴더를 GUI로 고치고, 저장하기 전에 정리될 파일을 미리 볼 수 있습니다.
- **로그인하면 자동으로 켜집니다**: launchd LaunchAgent로 실행하며, 꺼지면 다시 켜집니다.

## 요구 사항

- macOS 14 이상
- Swift 6 (Xcode 16 이상 또는 Command Line Tools)

## 설치

```bash
git clone https://github.com/min2e-crypto/tidy.git
cd tidy
./install.sh
```

`install.sh`가 하는 일:

1. `swift build -c release`로 빌드합니다.
2. 명령줄 도구를 `~/.local/bin/tidy`에 설치합니다.
3. 설정 앱을 `~/Applications/Tidy.app`으로 만듭니다(애드혹 서명).
4. 설정 파일이 없으면 기본 설정으로 `~/.config/tidy/rules.json`을 만듭니다.
5. LaunchAgent `local.tidy`를 등록해 바로 감시를 시작합니다.

제거하려면 아래를 실행합니다. 설정과 기록은 남습니다.

```bash
./install.sh uninstall
```

### 권한

macOS는 다운로드·바탕화면 폴더 접근을 앱마다 따로 허용합니다.
`~/.local/state/tidy/tidy.err.log`에 `Operation not permitted`가 남으면
**시스템 설정 → 개인정보 보호 및 보안 → 전체 디스크 접근 권한**에 `~/.local/bin/tidy`를 추가한 뒤 다시 시작합니다.

```bash
launchctl kickstart -k gui/$(id -u)/local.tidy
```

**시스템 설정 → 일반 → 로그인 항목**의 "백그라운드에서 허용"에서 tidy를 끄면 자동 실행이 멈춥니다.

## 설정 앱

Launchpad나 Spotlight에서 **Tidy**를 엽니다.

| 탭 | 하는 일 |
|---|---|
| 규칙 | 규칙 추가·삭제·순서 변경, 조건과 동작 편집. 여러 값은 쉼표로 적습니다(`pdf, docx`). |
| 감시 폴더 | 감시할 폴더 추가·제거, 안정화 대기 시간(1~30초). |
| 미리보기 | 저장하지 않은 설정 기준으로 지금 정리될 파일 목록. 파일은 옮기지 않습니다. |

**저장**(⌘S)을 누르면 설정 파일을 쓰고 백그라운드 감시를 다시 시작합니다. 설정에 오류가 있으면 저장 버튼이 꺼지고 아래에 이유가 나옵니다.

## 설정 파일

`~/.config/tidy/rules.json`을 직접 고쳐도 됩니다. 고친 뒤에는 `tidy check`로 확인하고 감시를 다시 시작합니다.

```json
{
  "folders": ["~/Downloads", "~/Desktop", "~/Downloads/설치파일"],
  "settleSeconds": 2,
  "rules": [
    { "name": "스크린샷", "nameRegex": "^(Screenshot|스크린샷|화면 기록)", "moveTo": "~/Downloads/스크린샷" },
    { "name": "문서", "ext": ["pdf", "docx", "hwp"], "olderThanDays": 1, "moveTo": "~/Downloads/문서/{year}" },
    { "name": "오래된 설치파일", "ext": ["dmg", "pkg"], "olderThanDays": 7, "action": "trash" },
    { "name": "설치파일", "ext": ["dmg", "pkg"], "olderThanDays": 1, "moveTo": "~/Downloads/설치파일" }
  ]
}
```

| 키 | 설명 |
|---|---|
| `folders` | 감시할 폴더. 각 폴더의 **맨 위에 있는 파일만** 정리하고 하위 폴더는 건드리지 않습니다. |
| `settleSeconds` | 파일 크기·수정 시각이 이 시간(초) 동안 그대로여야 옮깁니다. 기본 2. |
| `rules[].name` | 규칙 이름. 기록과 미리보기에 표시됩니다. |
| `rules[].ext` | 확장자 목록. 대소문자와 앞의 점은 무시합니다. 하나만 맞으면 됩니다. |
| `rules[].nameContains` | 파일명에 들어갈 글자 목록. 대소문자를 무시하고, 하나만 맞으면 됩니다. |
| `rules[].nameRegex` | 파일명 정규식. |
| `rules[].olderThanDays` | 폴더에 들어온 지 며칠이 지난 파일만 해당합니다. 감시는 1시간마다 폴더를 다시 훑으므로 기한이 지난 뒤 1시간 안에 처리됩니다. |
| `rules[].action` | `move`(기본) 또는 `trash`(휴지통). |
| `rules[].moveTo` | 옮길 폴더. `{year}`, `{month}`, `{day}`는 파일이 폴더에 들어온 날짜로 바뀝니다. 없는 폴더는 만듭니다. |

규칙은 이렇게 적용됩니다.

- 규칙은 위에서부터 보고 **처음 맞는 규칙 하나만** 적용합니다.
- 한 규칙 안에 적은 조건은 **모두** 맞아야 합니다.
- 옮길 폴더가 파일이 지금 있는 폴더와 같으면 건너뜁니다. 그래서 `설치파일` 폴더를 감시해도 그 안의 파일은 그대로 있다가, 7일이 지나면 그 위에 있는 휴지통 규칙에 걸립니다.
- 숨김 파일(`.DS_Store` 등)과 Office 잠금 파일(`~$문서.pptx`)은 항상 건너뜁니다.

## 명령줄

```bash
tidy init             # 기본 설정 파일 만들기
tidy check            # 설정 검사 + 지금 정리될 파일 목록 (옮기지 않음)
tidy run --dry-run    # 미리보기
tidy run              # 지금 한 번 정리
tidy watch            # 폴더 감시 (LaunchAgent가 실행)
tidy undo             # 마지막 정리 묶음 되돌리기
tidy log              # 최근 기록 20개
```

모든 명령에 `--config <경로>`로 다른 설정 파일을 지정할 수 있습니다.

| 파일 | 위치 |
|---|---|
| 설정 | `~/.config/tidy/rules.json` |
| 이동 기록 | `~/.local/state/tidy/log.jsonl` |
| 감시 로그 | `~/.local/state/tidy/tidy.out.log`, `tidy.err.log` |
| LaunchAgent | `~/Library/LaunchAgents/local.tidy.plist` |

## 동작 방식

1. `watch`는 FSEvents로 감시 폴더의 변화를 받습니다. 변화가 몰려도 0.5초 모아서 한 번만 처리합니다.
2. 정리할 파일 목록을 만들고 `settleSeconds`만큼 기다린 뒤, 그동안 크기·수정 시각이 바뀐 파일은 다음 차례로 미룹니다.
3. 남은 파일을 옮기고 한 묶음으로 기록합니다.
4. 경과일 규칙을 위해 1시간마다 한 번 더 확인합니다.

## 프로젝트 구조

```
Sources/
├── TidyCore/          규칙·설정·정리·기록 로직 (테스트 대상)
│   ├── Config.swift         규칙과 설정 형식, 검사
│   ├── DefaultConfig.swift  기본 설정
│   ├── FileFilter.swift     건너뛸 파일 판별
│   ├── Organizer.swift      정리 계획과 실행
│   ├── MoveLog.swift        이동 기록과 되돌리기
│   └── PathTemplate.swift   ~, {year} 같은 경로 펼치기
├── tidy/              명령줄 도구와 폴더 감시
└── TidySettings/      SwiftUI 설정 앱
Tests/TidyCoreTests/   Swift Testing 테스트
install.sh             설치·제거 스크립트
```

## 개발

```bash
swift test                     # 테스트
swift run tidy check           # 명령줄 도구 실행
swift run TidySettings         # 설정 앱 실행
```

## 참고

[Forel](https://github.com/lab421/forel)(Hazel의 오픈소스 대안)을 분석해 얻은 아이디어를 참고했습니다.
참고한 아이디어는 미완성 다운로드 제외, 안정화 대기, 이름 충돌 시 번호 붙이기, 되돌리기입니다. Forel의 코드는 가져오지 않았습니다.

## 라이선스

[MIT](LICENSE)
