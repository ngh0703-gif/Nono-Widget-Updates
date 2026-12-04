# 노노 위젯 v0.3.18.3 검증 보고서

## 수정 원인

1. `Normalize-SummaryLines`가 한 문자열 안의 줄바꿈을 공백으로 바꿔 4개 요약을 한 파트로 저장할 수 있었습니다.
2. 구버전 보정 정규식에 Windows PowerShell/.NET 정규식에서 안전하지 않은 `\x{...}` 표현이 있어 분리 실패가 예외로 숨겨질 수 있었습니다.
3. `Get-BriefingTickerItems`의 unary-comma 반환이 호출 방식에 따라 전체 파트 배열을 중첩된 한 항목처럼 만들 여지가 있었습니다.
4. 메인과 네이티브 미니 전광판이 인덱스와 원본 경로를 각 코드 경로에서 따로 갱신했습니다.
5. 메인 WebBrowser의 `Navigating` 이벤트 안에서 모달 모아보기를 즉시 열어 재진입 시 클릭이 무시될 수 있었습니다.
6. 누락 복구가 메시지 수와 고정 스크롤 횟수에 크게 의존해, DOM이 가상화되거나 로드가 늦으면 `history-end-or-limit`로 조기 종료했습니다.

## 자동 검증 결과

| 항목 | 결과 | 검증 내용 |
|---|---:|---|
| A. 2개 브리핑 → 8파트 | 통과 | 배열형 4줄 + 구버전 평탄화 4줄 fixture |
| U+25xx 시작기호 | 통과 | ▶, ▸, ●, ■, ◆ 각각 평탄화 문자열을 4파트로 분리 |
| B. 순차 | 통과 | A1→A2→A3→A4→B1→B2→B3→B4→A1 |
| C. 랜덤 | 통과 | 2,000회 선택에서 직전 인덱스 즉시 반복 없음 |
| D/E. 공용 미니 데이터 | 통과(구조) | 메인/플로팅/작업표시줄이 `TickerItems`, `TickerCurrentItem`, `TickerIndex` 공유 |
| F. 클릭 → 모아보기 | 통과(구조) | 메인/네이티브 라벨 모두 `Open-TickerHistory` 사용, 절대경로로 행 선택 |
| G. 누락 복구 | 통과(로직) | 메시지 수 + 최상단 문구 + 실제 스크롤 변화가 모두 안정될 때만 종료 |
| Python 계약 테스트 | 8/8 통과 | `python3 -m unittest -v tests/test_ticker_contract.py` |
| JavaScript 구문 | 통과 | 복구 추출/스크롤 스크립트 `node --check` |
| PowerShell 구조 검사 | 통과 | 문자열/주석/here-string 제외 괄호 균형, NUL/인코딩 점검 |

## Windows 설치 시 자동 검증

`install.ps1`는 기존 설치를 종료하거나 덮어쓰기 전에 다음을 Windows PowerShell 5.1에서 자동 실행합니다.

1. 전체 PowerShell 소스 AST 구문 검사
2. `tests\TEST_TICKER_WINDOWS.ps1` 실행
3. 임시 history JSON 2개 생성
4. 실제 프로덕션 함수만 AST에서 로드
5. ▶, ▸, ●, ■, ◆ 각각 실제 프로덕션 함수로 4파트 확인
6. 8파트, 순차, 랜덤 1,000회 무연속 반복, HistoryPath/PartIndex 확인

실패하면 기존 설치는 덮어쓰지 않고 설치 오류 창과 `%LOCALAPPDATA%\NonoWidget\install.log`를 남깁니다.

## 검증 한계

제작 환경은 Linux 실행기이며 Windows 데스크톱/PowerShell/WinForms/WebView2를 직접 띄울 수 없습니다. 따라서 실제 Windows 화면에서 플로팅/작업표시줄 위치, 클릭 후 창 표시, 실제 ChatGPT 대화의 7회 복구까지 직접 눈으로 확인했다는 주장은 하지 않습니다. 대신 Windows 설치 단계에 실제 PowerShell 런타임 자가검사를 넣었고, UI 문제 발생 시 기존 설치가 먼저 손상되지 않도록 했습니다.

## 보존 항목

- `%LOCALAPPDATA%\NonoWidget\WebView2Profile`
- `%LOCALAPPDATA%\NonoWidget\settings.json`
- `%LOCALAPPDATA%\NonoWidget\history`
- WebView2 SDK 및 최신 답변 캐시

