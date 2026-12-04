# 노노 위젯 v0.3.18.8 회귀 수정 검증

## 유지한 v0.3.18.7 기능

- 메인/플로팅/작업표시줄 공용 `Get-TickerHtml` HTML/JavaScript 엔진
- `requestAnimationFrame` 기반 이동
- 느림 12 / 보통 20 / 빠름 28px/s
- 공용 TickerItems/TickerIndex, 폰트, 굵기, 효과, 반복, 순차/랜덤
- 작업표시줄 `SetParent(..., Shell_TrayWnd)` 구조
- 4~7파트, U+25xx 기호, 브리핑/파트 제외

## 회귀 원인과 수정

### 모아보기

저장 데이터는 정상이며 `13개 정기브리핑/전체 17개` 집계도 정상이었다. 문제는 v0.3.18 계열에서 추가된 `Loading`, `Visible=false`, `DocumentCompleted`, 중첩 closure 상태가 기존의 단순한 DataGridView 선택/미리보기 순서를 바꾼 표시 계층 회귀였다.

- v0.3.17의 `Rows.Add → 첫 행 선택 → 즉시 Build-MainSummaryHtml` 흐름 복원
- DataGridView 바인딩을 `Fill-HistoryBoardGrid` 프로덕션 함수로 분리해 실제 Windows 행 생성 테스트에서 동일 코드 사용
- 검색, 선택 삭제, 브리핑 제외/포함, 파트 선택 유지
- 기존 history 파일을 삭제·변환하지 않음

### 플로팅 전광판

공용 WebBrowser가 폼 생성 직후 `DocumentText`를 받았지만 자식 HWND 준비 시점에 따라 빈 문서가 남을 수 있었다.

- 본문이 비었을 때만 450ms 간격, 최대 3회 문서 재결합
- 기존 왼쪽 이동 손잡이와 우하단 resize grip 유지
- HTML에도 이동/리사이즈 보조 hit area를 추가하고 부모 WinForms의 기존 `BeginMove/BeginResize` 호출
- `ResizeEnd`에서 위치/크기 즉시 저장
- 렌더링과 속도는 계속 공용 HTML 엔진 담당

### 알림 누락

기존 중복 판단은 마지막 본문 문자열이 사실상 유일한 식별자였고 MutationObserver가 SPA 전환/예외 뒤 멈췄을 때 보완 경로가 없었다.

- DOM의 `data-message-id`, 대화 경로, 메시지 시간 수집
- message ID 우선 이벤트 키로 중복 제거
- 동일 본문이라도 서로 다른 message ID면 새 메시지로 처리
- 최근 이벤트 키 200개만 보관
- 15초 watchdog으로 최신 메시지를 보완 확인
- 연속 실패 시 MutationObserver 재설치
- polling 중첩 방지 busy guard
- 새 history에는 선택적 `eventId/messageId/conversationId/messageTimestamp`만 추가하며 기존 포맷 호환

## 자동 검증 결과

- Python 계약 테스트: 19/19 통과
- 실제 프로덕션 HTML 엔진 5초 이동거리:
  - 느림: 메인 60px / 미니 60px / 차이 0.00%
  - 보통: 메인 100px / 미니 100px / 차이 0.00%
  - 빠름: 메인 140px / 미니 140px / 차이 0.00%
- WebView 추출/observer JavaScript `node --check`: 통과
- PowerShell 괄호/문자열/here-string 정적 균형 검사: 통과
- ZIP 무결성 검사: 패키징 후 수행

## Windows 설치 전 자가검증에 추가한 항목

- 실제 WinForms DataGridView 생성
- 17개 JSON 중 13개 정기브리핑 → 실제 `Rows.Count=13`
- 첫 행 선택 및 원본 본문 로드
- 검색 결과 1행
- 파트 제외 후 `부분` 상태 갱신
- 선택 파일 삭제 후 16개 저장/12행 갱신
- 7개 연속 메시지에서 정기브리핑 3개만 저장/알림/전광판 후보
- 동일 본문·서로 다른 message ID 허용
- 동일 message ID 중복 제거

## 현재 환경에서 실제 통과했다고 보고하지 않는 항목

현재 실행 환경은 Linux이며 Windows Explorer/WinForms 데스크톱이 없다. 다음은 설치기에 포함한 Windows PowerShell 자가검증 대상 또는 사용자 Windows 확인 대상으로 남는다.

- 실제 모아보기 창 픽셀 표시와 버튼 클릭
- 플로팅 580×34 → 700×45 마우스 조절/재시작 복원
- 실제 컬러 이모지 렌더링
- 작업표시줄 `^` 10회, 자동 숨김, 해상도 변경, Explorer 재시작
- 실제 새 ChatGPT/Work 응답 수신

따라서 위 Windows UI 항목은 통과했다고 주장하지 않는다.
