# TMB

Tesla 차량의 배터리·차량·공조 상태를 macOS 메뉴 막대에서 확인하고, 공조·시트·핸들 열선을 제어하는 앱입니다. 현재 버전은 **0.5.28 (55)**입니다.

- 차 이름의 크기를 조정하고 잠금 버튼을 가운데에 배치했습니다. 잠금 상태에 따라 버튼 색상이 달라지고, 오른쪽 시간과 월간 조회 횟수 사이의 간격이 줄었습니다.

- 명령 결과는 5초 뒤 사라집니다. 진행 중인 안내는 유지되며 새 결과가 오면 5초를 다시 셉니다.
- 잠금 버튼의 표시와 클릭 영역을 맞췄습니다. 버튼을 누르면 정기 갱신을 기다리지 않고 잠금 상태를 조회합니다.
- 직전 명령 후 2초 안에 잠금 해제를 누르면 상태만 확인합니다. 해제 명령을 예약하거나 나중에 보내지 않습니다. 이때도 잠금 요청은 가능합니다. 해제 요청 중에는 ‘확인하는 중…’으로 표시합니다.
- **대기 시간이 지나면 잠금 해제는 별도 확인 창 없이 한 번의 클릭으로 실행될 수 있습니다.** 진행 중인 명령과 중복 클릭은 계속 차단합니다.
- 배터리 잔량 표시 색상 범위가 조정되었습니다. 메인창 막대와 퍼센트, 메뉴 막대의 원형 표시 모두 **0~19% 빨강, 20~39% 오렌지, 40~80% 녹색, 81~100% 파랑**으로 표시됩니다.
- 메뉴 막대에서 읽지 않은 충격 알림이 있으면 배터리 색상보다 **빨강**을 우선 표시합니다.

Tesla, Inc.와 관련이 없는 비공식 프로젝트입니다. Tesla 명칭과 로고의 권리는 해당 권리자에게 있습니다.

> **먼저 알아두세요**
> - Tesla 계정으로 일반 로그인하는 것만으로는 동작하지 않습니다. 사용자 각자가 Tesla 개발자 등록을 해야 합니다.
> - 이 프로젝트는 공개 앱용 인증 서버를 제공하지 않습니다.
> - 앱에는 로그인 화면, 토큰 발급 기능, 가상 키 QR 표시 기능이 **없습니다**. 등록과 로그인은 함께 제공하는 `connect.py`로 앱 밖에서 합니다.

## 구현된 기능 (0.5.15)

0.3.11 이후 추가·변경된 내용입니다.

- **잠금 버튼**: 패널에서 클릭 한 번으로 차량을 잠그거나 잠금을 해제합니다. 확인 창이 없습니다. 잠금 상태가 확실하지 않거나 오래된 값이면 명령을 보내지 않고 상태만 다시 읽습니다. 이 명령은 `vehicle_cmds` 권한과 가상 키가 필요합니다.
- **프리셋 버튼 2개**: 공조 켜기·끄기, 온도, 핸들 열선, 좌석별 설정을 저장해 한 번에 실행합니다. 오른쪽 클릭 또는 Control-클릭으로 편집합니다. 설정은 이 Mac의 앱 설정에 저장됩니다. 실행 중인 프리셋은 취소할 수 있습니다.
- **차량 알림 내역**: 최근 7일의 충격 감지와 차량 알림을 목록으로 보여 주고, 읽지 않은 알림을 표시합니다. 영어 알림은 macOS의 Translation 기능으로 한국어로 옮기며, 언어 파일이 없으면 설치 안내가 나타납니다. 알림은 이미 하는 자동 조회 중에 Tesla `recent_alerts`를 확인하므로 요청이 더 쓰일 수 있습니다.
- 접근성: 잠금·프리셋·알림 접기·펼치기 버튼을 VoiceOver 등 보조 기술에서 쓸 수 있습니다.

기존 기능:

- 메뉴 막대 아이콘: 배터리 잔량 원호, 충전 목표 눈금, 충전 중 색 변화
- 패널의 충전 목표 눈금을 드래그해 50~100% 사이를 5% 단위로 조절하고, 손을 뗄 때 바뀐 값을 한 번 전송합니다. 단순 클릭으로는 전송하지 않습니다.
- 앱 아이콘은 빨간 Tesla T에 초록색 80% 충전 바와 빨간색 90% 목표선을 고정 표시합니다. 메뉴 막대는 실제 차량 상태를 표시합니다.
- 메뉴 막대 아이콘을 클릭하면 패널이 열리고 닫힙니다. 아래 모서리의 흰 여백을 제거했습니다.
- 첫 실행 시 로그인 자동 실행을 등록합니다. 오른쪽 클릭 또는 Control-클릭 메뉴에서 자동 실행을 켜거나 끄고 앱을 종료할 수 있습니다.
- 패널: 잠금 상태, 측정 시각, 이번 달 요청 횟수, 문·창문·프렁크·트렁크 열림, 실내외 온도, 충전 정보
- 공조 켜기·끄기, 희망 온도(16~28°C), 핸들 열선
- 좌석: 앞좌석은 자동·열선·통풍, 2·3열은 열선. 좌석·핸들을 켤 때 공조가 꺼져 있으면 먼저 켭니다.
- 겨울 준비: 공조 22°C, 1·2열 열선 2단, 핸들 열선
- refresh token 자동 갱신, 상황별 자동 조회와 중단, 월간 요청 제한, 3개월 활동 로그

## 주의

- 잠금 해제 버튼은 **한 번 클릭으로 바로 실행**되며 확인 창이 없습니다. 패널에서 의도치 않게 누르지 않도록 주의하세요.
- 0.5.15의 잠금·잠금 해제·프리셋 명령은 실제 차량에서 시험하지 않았습니다.

## 검증 범위

| 구분 | 내용 |
| --- | --- |
| 확인함 | 0.3.10 (22) 설치본 실행, 로그인 시 자동 실행 활성화, 패널 모서리 정상 표시 확인 (재부팅 후 확인 및 클린 빌드는 미실행) |
| 확인함 (0.5.25) | Mac에서 서명 검사 후 빌드 결과와 설치본이 일치하고 빌드 52가 실행 중임을 확인했습니다. 기존 설정과 인증 정보는 유지됐습니다. 실제 차량 명령은 시험하지 않았습니다. |
| 확인함 (0.5.21) | Mac 설치본과 빌드 결과 일치, 서명 검사와 재실행 확인. 네트워크를 차단한 표시 코드 시험에서 결과 문구가 4.9초까지 유지되고 5.02초에 화면 표시값과 저장값에서 모두 사라졌습니다. 실제 차량에 명령을 보내는 시험은 하지 않았습니다. |
| 확인함 (0.5.16) | 0.5.16 (43) 설치본이 0.5.15 (42)와 같은 실행 파일·helper를 쓰고 앱 정보 파일만 바꿔 임시 서명한 결과임을 확인, 서명 검증, 정상 종료 후 교체 설치·재실행, 실행 중인 번들이 0.5.16 (43)·`BuildStamp` `202612282238`로 일치, 설정 파일 3개의 해시가 설치 전후 같음(내용 미노출). 차량은 접속하지 않음 |
| 확인함 (0.5.15) | 0.5.15 (42) 설치본 빌드·서명 검증·재실행, 앱이 실행 중인 번들 일치, 접근성 버튼 표시, 설정 파일의 인증 정보 해시가 설치 전후 같음(내용 미노출) |
| 확인함 (0.3.11에서) | 0.3.11 (23) 설치본 재실행 및 차량 조회 HTTP 200 확인 |
| 확인함 (0.3.6에서) | 차량 정보 요청 HTTP 200과 성공 로그 |
| 확인함 | macOS 27.3 arm64에서 앱 빌드, 서명 검증 및 설치본과 빌드 결과 일치 |
| 확인하지 않음 | 재부팅 후 로그인 자동 실행, 클린 빌드, 실차 제어(공조·좌석·핸들·겨울 준비), 실차 잠금·잠금 해제, 실차 프리셋 실행·취소, 실차 충전 목표 변경, 차량 알림 실제 수신·번역, 로그인 재발급, 3개월 경과에 따른 로그 정리, 장시간 유휴·오프라인 뒤 재개 |

자동화 테스트는 없습니다.

## 이어서 개발할 곳

| 파일 | 내용 |
| --- | --- |
| `main.swift` | 토큰 갱신, 차량 조회, 자동 조회·중단, 요청 제한, 로그, 메뉴 막대 아이콘, 명령 실행, 프리셋, 알림 기록·번역 |
| `Dashboard.swift` | 패널 표시와 그리기, 클릭·드래그, 좌석 순환, 잠금·프리셋·알림 화면, 접근성 |
| `Climate.go` (`go.mod`, `go.sum`) | Tesla `vehicle-command` 라이브러리로 서명 명령을 보내는 helper |
| `connect.py` | 파트너 등록, 로그인, 조회 확인 |
| `Info.plist` | 버전, 번들 정보 |
| `YL.png` | 패널의 차량 그림(AI 생성 이미지, C2PA 출처 정보 포함) |
| `AppIcon.svg` | [Simple Icons](https://github.com/simple-icons/simple-icons/blob/develop/icons/tesla.svg) 기반 정적 빨간색 Tesla T 앱 아이콘 원본 SVG |

### 남은 미완성

- 위 표의 확인하지 않은 항목 실증
- 다른 지역 서버, 여러 차량, 다른 차종 화면 지원
- 앱 안의 로그인·등록 화면과 가상 키 QR
- 설치 스크립트, 배포용 서명·공증
- helper의 `userAgent` 문자열이 `TMB/0.3.0`으로 앱 버전과 다릅니다.

### 선택하지 않은 기능

- 공용 인증·중계 서버는 운영하지 않습니다. 사용자 각자의 개발자 등록과 키를 사용합니다.

## 새 Mac에서 복구하는 순서

이 저장소에는 소스와 빌드 방법만 있습니다. 다음 자료는 저장소에 없으므로 안전한 백업에서 복원하거나 다시 만듭니다.

| 자료 | 다시 만드는 방법 |
| --- | --- |
| `private.pem`과 게시한 공개 키 | [개발자 등록](#1-개발자-등록) |
| `client.json` | [client 설정](#2-client-설정) |
| `tokens.json` | [로그인](#4-로그인-토큰-발급) |
| 차량의 가상 키 | [가상 키 등록](#5-제어용-가상-키-등록-qr) |
| 앱 번들 | [로컬 빌드](#로컬-빌드) |
| 상태 파일, 활동 로그 | 앱이 새로 만듭니다(이전 기록은 복원되지 않음) |

1. Mac을 분실했다면 먼저 Tesla 계정 비밀번호를 바꾸고, 서드파티 앱 접근 권한을 해제하고, client secret을 재발급합니다(재발급이 안 되면 애플리케이션을 새로 만듭니다). 차량 화면의 잠금(Locks) 메뉴에서 잃어버린 Mac의 가상 키를 삭제하고, 개인 키는 새로 만들어 공개 키를 다시 게시합니다.
2. Xcode 또는 Command Line Tools와 Go를 설치합니다.
3. `git clone https://github.com/armsone/Tesla-MBMB.git`으로 내려받고 빌드합니다.
4. 아래 개발자 설정 1~5를 진행합니다. 새 애플리케이션·키·도메인이면 파트너 등록을 반드시 다시 합니다.
5. 앱을 실행해 상태 조회를 확인한 뒤 제어를 확인합니다.

## 요구사항

- macOS 14.0 이상(빌드 대상). 실제 확인한 환경은 [검증 범위](#검증-범위)를 보세요.
- Swift 컴파일러와 `python3`가 포함된 Xcode 또는 Command Line Tools
- Go 1.24 이상
- Fleet API를 사용할 수 있는 Tesla 계정과 차량

현재 코드의 제한:

- Fleet API 서버 주소가 북미·아시아태평양(중국 제외) 지역으로 고정되어 있습니다. 다른 지역은 `main.swift`와 `connect.py`의 주소를 바꿔야 합니다. 명령 helper의 지역 처리는 `vehicle-command` 라이브러리를 따릅니다.
- 계정의 차량 목록에서 첫 번째 차량만 사용합니다.
- 화면 구성과 그림은 6인승 Model Y L 기준입니다.

## 로컬 빌드

저장소 루트에서 실행합니다. Go 모듈을 처음 내려받을 때는 네트워크가 필요합니다.

```sh
APP=dist/TMB.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Helpers" "$APP/Contents/Resources"

# 1. 명령 전송 helper (Go)
go build -trimpath -o "$APP/Contents/Helpers/TMBClimate" .

# 2. 앱 본체 (Swift 두 파일)
swiftc -O -target "$(uname -m)-apple-macos14.0" \
  -o "$APP/Contents/MacOS/Tesla-MBMB" main.swift Dashboard.swift

# 3. 정보 파일과 리소스
cp Info.plist "$APP/Contents/Info.plist"
cp YL.png "$APP/Contents/Resources/YL.png"
mkdir -p build/AppIcon.iconset
sips -s format png AppIcon.svg --out build/AppIcon.png
sips -Z 16   build/AppIcon.png --out build/AppIcon.iconset/icon_16x16.png
sips -Z 32   build/AppIcon.png --out build/AppIcon.iconset/icon_16x16@2x.png
sips -Z 32   build/AppIcon.png --out build/AppIcon.iconset/icon_32x32.png
sips -Z 64   build/AppIcon.png --out build/AppIcon.iconset/icon_32x32@2x.png
sips -Z 128  build/AppIcon.png --out build/AppIcon.iconset/icon_128x128.png
sips -Z 256  build/AppIcon.png --out build/AppIcon.iconset/icon_128x128@2x.png
sips -Z 256  build/AppIcon.png --out build/AppIcon.iconset/icon_256x256.png
sips -Z 512  build/AppIcon.png --out build/AppIcon.iconset/icon_256x256@2x.png
sips -Z 512  build/AppIcon.png --out build/AppIcon.iconset/icon_512x512.png
sips -Z 1024 build/AppIcon.png --out build/AppIcon.iconset/icon_512x512@2x.png
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

# 4. 임시(ad-hoc) 로컬 서명: helper를 먼저, 앱 번들을 나중에
codesign --force --sign - "$APP/Contents/Helpers/TMBClimate"
codesign --force --sign - "$APP"
codesign --verify --deep --strict "$APP"
```

실행은 `open dist/TMB.app`입니다. 이미 실행 중인 TMB가 있으면 먼저 종료하세요(한 번에 하나만 실행됩니다). 설정 전에는 설정 없음 안내가 표시됩니다.

임시 서명은 직접 빌드해 자신의 Mac에서 실행하기 위한 것이며, 배포용 서명이나 공증이 아닙니다.

## Tesla 개발자 설정 (사용자별)

절차와 정책은 바뀔 수 있으므로 공식 문서를 기준으로 하세요.

- [Third-party tokens](https://developer.tesla.com/docs/fleet-api/authentication/third-party-tokens)
- [Virtual keys](https://developer.tesla.com/docs/fleet-api/virtual-keys/overview)

### 1. 개발자 등록

1. 본인의 Tesla 개발자 애플리케이션을 만듭니다.
   - Allowed Origin: `https://<본인 도메인>`
   - Redirect URI: `http://localhost:49273/tesla/callback` (정확히 일치해야 합니다)
   - 권한: 차량 정보 조회. 제어를 쓰려면 차량 명령 권한도 선택합니다.
2. 개인 키를 만들고 공개 키를 본인이 관리하는 도메인에 게시합니다.

개인 키는 다음과 같이 만들 수 있습니다. 이미 사용 중인 키가 있으면 덮어쓰지 마세요.

```sh
mkdir -p ~/.config/voltmenu && chmod 700 ~/.config/voltmenu
cd ~/.config/voltmenu
test -e private.pem || (umask 077 && openssl ecparam -name prime256v1 -genkey -noout -out private.pem)
openssl ec -in private.pem -pubout -out public.pem
cd -
```

`public.pem`은 `https://<본인 도메인>/.well-known/appspecific/com.tesla.3p.public-key.pem` 위치에 HTTPS로 게시하고 계속 유지합니다. 이 저장소는 웹 서버나 호스팅을 제공하지 않습니다. `private.pem`은 누구에게도 공유하지 마세요.

### 2. client 설정

`~/.config/voltmenu/client.json`을 편집기로 만듭니다. secret을 명령줄에 입력하면 셸 기록에 남으므로 피하세요.

```json
{
  "client_id": "<본인 client ID>",
  "client_secret": "<본인 client secret>"
}
```

```sh
chmod 700 ~/.config/voltmenu
chmod 600 ~/.config/voltmenu/client.json
```

### 3. 파트너 등록

공개 키를 게시한 뒤 저장소 루트에서 **본인 도메인**을 지정해 실행합니다. 기본값은 없으며, `https://`나 경로 없이 도메인 이름만 적습니다. 이 환경변수는 `register`에만 쓰입니다.

```sh
VOLTMENU_PARTNER_DOMAIN=<본인 도메인> python3 connect.py register
```

### 4. 로그인 (토큰 발급)

```sh
python3 connect.py login                      # 조회만
python3 connect.py login --with-vehicle-cmds  # 조회 + 제어
```

명령이 대기하는 동안 **같은 Mac의 다른 터미널**에서 인증 주소를 엽니다.

```sh
open "$(cat ~/.config/voltmenu/authorize.url)"
```

브라우저에서 로그인하고 동의하면 `http://localhost:49273/tesla/callback`으로 돌아옵니다. 콜백은 `127.0.0.1:49273`에서만 받으며 5분 뒤 만료됩니다. 성공하면 `tokens.json`이 권한 `0600`으로 저장됩니다. 연결 확인은 `python3 connect.py status`로 합니다(API 요청이 발생합니다).

| 권한(scope) | 용도 |
| --- | --- |
| `openid` | 로그인 |
| `offline_access` | refresh token 발급 |
| `vehicle_device_data` | 차량 상태 조회 |
| `vehicle_cmds` | 공조·시트·핸들·잠금 제어 (`--with-vehicle-cmds`를 지정한 경우) |

저장된 access token에 이미 `vehicle_cmds`가 있으면 옵션 없이 다시 로그인해도 함께 요청합니다. 권한을 줄이려면 Tesla 계정에서 앱 접근을 해제하고 `tokens.json`을 지운 뒤 다시 로그인합니다.

개인 로컬 도구(`~/.codex/skills/codex-pass`) 연동은 선택사항이며 설치할 필요가 없습니다. 설치되어 있지 않으면 이 단계 없이 동작합니다. 설치되어 있으면 `connect.py`가 발급 토큰을 그 도구에도 기록하며, 기록에 실패하면 명령이 실패합니다.

### 5. 제어용 가상 키 등록 (QR)

조회 동의와 가상 키 등록은 **별개의 절차**입니다. 동의만으로는 제어 명령이 동작하지 않습니다.

1. 본인 도메인의 가상 키 링크 `https://tesla.com/_ak/<본인 도메인>`을 QR 코드로 만듭니다. 앱은 이 QR을 만들거나 보여주지 않습니다.
2. Tesla 앱이 설치된 휴대전화로 QR을 스캔합니다.
3. Tesla 앱의 안내에 따라 차량에 키 추가를 승인합니다.

### 설정 파일

모두 `~/.config/voltmenu/`에 있으며 저장소에 올리지 마세요: `client.json`, `tokens.json`, `private.pem`(각각 권한 `0600`, 폴더는 `0700`).

앱은 만료가 가까워지면 refresh token으로 토큰을 갱신해 `tokens.json`에 다시 저장합니다. 갱신에 실패하면 `connect.py login`을 다시 실행합니다.

## 요청 과금

Fleet API 요청에는 요금이 부과될 수 있습니다. 요금과 한도는 본인의 Tesla 개발자 계정에서 확인하고, 결제 한도를 직접 설정하세요.

앱은 자체 요청 횟수를 월(UTC) 3,900회로 제한합니다. 이 값은 **요금 상한이 아니며**, 다른 도구나 기기에서 보낸 요청은 포함하지 않습니다.

## 자동 조회와 중단

자동 조회 간격은 기본 30분, 잠금 해제·문 열림 시 5분, 충전·공조 중 10분, 차량 절전 시 60분, 오류 뒤 30분이며, 남은 요청 횟수가 적으면 더 길어집니다. 다음 상황에서는 자동 조회를 중단하고, 해소되면 다시 시작합니다.

- Mac 잠자기 또는 화면 꺼짐
- 화면 잠금 또는 비활성 사용자 세션
- 5분 이상 키보드·마우스 입력 없음
- 네트워크 연결 없음

사용자가 직접 실행한 명령과 그 직후의 상태 확인은 이 중단 조건의 적용을 받지 않습니다.

## 로컬 기록

기록과 상태 파일은 이 Mac에만 있습니다. 새 Mac에서는 앱의 월간 요청 횟수도 처음부터 세므로, 실제 사용량은 Tesla 개발자 계정에서 확인하세요.

- 활동 로그 `~/.config/voltmenu/tmb-activity.log`: 시각, 이벤트 종류, 결과 코드 등을 기록합니다. 토큰, 차량 식별 번호, 위치, 응답 본문은 기록하지 않습니다.
- 로그는 **3개월** 보관합니다. 오래된 항목은 앱이 실행 중일 때 정리합니다.
- 상태 파일 `~/.config/voltmenu/tmb-state.json`: 차량 식별 번호(VIN), 마지막 조회 상태, 최근 7일의 차량 알림이 저장됩니다. 공유하지 마세요.

## 문제 해결

| 증상 | 확인할 것 |
| --- | --- |
| 클라이언트 설정 없음 / 인증 토큰 없음 | 설정 파일의 위치와 JSON 형식 |
| 조회는 되지만 제어가 안 됨 | `login --with-vehicle-cmds` 동의, 가상 키 등록, `private.pem` |
| 조회가 갱신되지 않음 | 자동 조회 중단 조건, 차량 절전 상태, 월간 요청 횟수 |
