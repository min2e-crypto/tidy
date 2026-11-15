# tidy

다운로드·바탕화면 폴더를 규칙대로 자동 정리하는 개인용 macOS 명령줄 도구.
[Forel](https://github.com/lab421/forel)을 분석해 얻은 아이디어(다운로드 중 파일 제외, 안정화 대기, 이름 충돌 번호 붙이기, 되돌리기)만 가져와 새로 작성했다. Forel 코드는 복사하지 않았다.

## 동작 방식

- 감시 폴더의 **맨 위에 있는 파일만** 정리한다. 하위 폴더와 폴더 자체는 건드리지 않는다.
- 규칙은 위에서부터 보고 **처음 맞는 규칙 하나만** 적용한다.
- 한 규칙 안의 조건(`ext`, `nameContains`, `nameRegex`, `olderThanDays`)은 모두 맞아야 한다. `ext`, `nameContains`는 목록 중 하나만 맞으면 된다.
- 건너뛰는 파일: 숨김 파일(`.DS_Store` 등), Office 잠금 파일(`~$문서.pptx`), 다운로드 중인 파일(`.crdownload`, `.download`, `.part`, `.opdownload`, `.aria2`), Finder가 복사 중으로 표시한 파일.
- `watch`는 폴더가 바뀌면 `settleSeconds`(기본 2초) 동안 크기·수정시각이 그대로인 파일만 옮긴다. 경과일 규칙을 위해 1시간마다 한 번 더 확인한다.
- 같은 이름이 있으면 `파일 (1).pdf`처럼 번호를 붙인다. 덮어쓰지 않는다.
- 삭제는 없고, `"action": "trash"`는 휴지통으로 보낸다.
- 모든 이동은 `~/.local/state/tidy/log.jsonl`에 기록되고 `tidy undo`로 마지막 묶음부터 되돌릴 수 있다.

## 설정 (`~/.config/tidy/rules.json`)

`tidy init`의 기본 규칙은 바탕화면·다운로드의 파일을 모두 `~/Downloads/스크린샷`, `이미지`, `문서`, `압축파일`, `설치파일` 폴더로 모은다. `설치파일` 폴더도 감시해서 그 안의 dmg·pkg는 들어온 지 7일이 지나면 휴지통으로 보낸다. 아래는 형식 예시다.

```json
{
  "folders": ["~/Downloads", "~/Desktop"],
  "settleSeconds": 2,
  "rules": [
    { "name": "스크린샷", "nameRegex": "^(Screenshot|스크린샷|화면 기록)", "moveTo": "~/Downloads/스크린샷" },
    { "name": "문서", "ext": ["pdf", "docx", "hwp"], "moveTo": "~/Downloads/문서/{year}" },
    { "name": "오래된 설치파일 버리기", "ext": ["dmg", "pkg"], "olderThanDays": 7, "action": "trash" },
    { "name": "설치파일", "ext": ["dmg", "pkg"], "moveTo": "~/Downloads/설치파일" }
  ]
}
```

`moveTo`에는 `{year}`, `{month}`, `{day}`를 쓸 수 있다. 날짜는 파일이 폴더에 들어온 날짜(없으면 생성일)다.

## 설정 앱

`install.sh`가 `~/Applications/Tidy.app`을 만든다. Spotlight에서 "Tidy"으로 연다.

- **규칙** 탭: 규칙 추가·삭제·순서 변경, 조건과 동작 편집. 쉼표로 여러 값을 적는다(`pdf, docx`).
- **감시 폴더** 탭: 감시할 폴더 추가·제거, 안정화 대기 시간.
- **미리보기** 탭: 저장하지 않은 설정 기준으로 지금 정리될 파일 목록. 파일은 옮기지 않는다.
- **저장**(⌘S): 설정 파일을 쓰고 백그라운드 감시를 다시 시작한다. 설정에 오류가 있으면 저장 버튼이 꺼지고 아래에 이유가 나온다.

미리보기를 처음 열면 macOS가 "Tidy"의 다운로드·바탕화면 접근 허용을 묻는다.

## 사용법

```bash
swift build -c release
.build/release/tidy init             # 예시 설정 생성
.build/release/tidy check            # 설정 검사 + 지금 정리될 파일 목록
.build/release/tidy run --dry-run    # 미리보기
.build/release/tidy run              # 한 번 정리
.build/release/tidy undo             # 마지막 정리 되돌리기
.build/release/tidy log              # 최근 기록
```

## 자동 실행 (로그인·재시작 시)

```bash
./install.sh            # ~/.local/bin/tidy 설치 + LaunchAgent(local.tidy) 등록
./install.sh uninstall  # 제거
```

LaunchAgent는 `RunAtLoad`라서 맥을 재시작하고 로그인하면 자동으로 켜지고, `KeepAlive`라서 꺼지면 다시 켜진다.

로그: `~/.local/state/tidy/tidy.out.log`, `tidy.err.log`

### 권한

macOS는 다운로드·바탕화면 폴더 접근을 앱별로 막는다. launchd로 실행한 `tidy`가 `Operation not permitted`를 남기면
**시스템 설정 → 개인정보 보호 및 보안 → 전체 디스크 접근 권한**에 `~/.local/bin/tidy`를 추가한 뒤
`launchctl kickstart -k gui/$(id -u)/local.tidy`로 다시 시작한다.

## 개발

```bash
swift test
```
