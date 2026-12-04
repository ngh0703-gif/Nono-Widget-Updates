# 노노 위젯 v0.3.18.12 검증 보고서

## 변경 범위

- 초창기 새 답변 알림 경로 보존/상태 판정 정리
- 진짜 트레이 상태에서만 실제 알림 허용
- 플로팅 전광판 세로 중앙 정렬
- 플로팅 점 손잡이 더블클릭 기본 크기 620×38 복원
- 마우스 오버 시 전광판 일시정지 옵션

## 알림 확인 결과

기존 `Show-NewAnswerNotification`, `Show-DetailedPopup`, `Show-NativeToast`, `Play-NotificationSound` 경로는 소스에 남아 있었으며 제거되지 않았다.

v0.3.18.12에서는 `Test-NonoTrayOnlyNotificationState`를 추가해 아래 상태로 고정했다.

- 메인 상태판 표시: 실제 새 답변 알림 억제
- 플로팅/도킹 전광판 표시: 실제 새 답변 알림 억제
- 메인과 전광판 모두 숨김: 키워드/브리핑 조건 일치 시 알림 허용

`Hide-ToTray`는 이제 플로팅 전광판도 숨겨 실제 트레이-only 상태를 만든다. 전광판만 표시할 때는 기존 트레이 메뉴의 전광판 토글을 사용한다.

## 전광판 마감

- 플로팅 HTML은 높이와 관계없이 `align-items:center`로 세로 중앙 정렬한다.
- 리사이즈 시 HTML을 재생성하지 않으므로 스크롤 진행 위치를 초기화하지 않는다.
- 왼쪽 점 손잡이 더블클릭 또는 HTML 이동영역 더블클릭으로 620×38 복원.
- `TickerPauseOnHover` 기본값 true. 설정에서 ON/OFF 가능.
- hover 중 requestAnimationFrame 이동량을 누적하지 않고, hover 해제 후 같은 위치에서 계속한다.

## 자동 검증

- Python 계약 테스트: 30/30 통과
- 실제 `Get-TickerHtml` JavaScript 이동거리:
  - 12px/s: 메인 60.00px / 미니 60.00px / 0.00%
  - 20px/s: 메인 100.00px / 미니 100.00px / 0.00%
  - 28px/s: 메인 140.00px / 미니 140.00px / 0.00%
- Source/FULL 핵심 파일 동일성: 패키징 전 동기화
- ZIP 무결성: 패키징 후 검사

## Windows 실기 확인 필요

현재 빌드 환경은 Linux이므로 다음은 실제 Windows에서 통과했다고 주장하지 않는다.

- 트레이-only 상태에서 실제 새 노노 브리핑 수신 시 상세 팝업/알림음
- 메인 또는 플로팅 전광판 표시 중 실제 알림 억제
- 실제 WebBrowser hover 진입/이탈 시 일시정지 체감
- 더블클릭 620×38 복원
- 다양한 높이에서 픽셀 기준 세로 중앙 정렬
