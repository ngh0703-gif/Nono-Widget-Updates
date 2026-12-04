# 노노 위젯 v1.0.0 실사용 안정판 검증

## 버전 기준

v0.3.18.16을 마지막 RC로 보고 실사용 버전을 v1.0.0으로 재정리했다.
기존 메인/플로팅 공용 HTML 엔진, 12/20/28px/s 속도, 최근 N회 롤링, 모아보기, 중복 방지, 자동 도킹, 알림, 현재 일반 답변 숨김 기능은 유지한다.

## v1.0.0 핵심 수정 — 전광판 긴 공백/재시작처럼 보이는 현상

### 원인
v0.3.18.16은 겹침을 막기 위해 이동 중인 두 문구의 `getBoundingClientRect().left/right`를 8프레임마다 측정하고, 충돌로 판단될 때마다 `bx += deficit`으로 뒤 문구를 누적 이동했다.
레거시 WinForms WebBrowser에서 CSS transform 중 좌표가 순간적으로 흔들리면 이 보정이 반복 누적될 수 있고, 결과적으로 뒤 문구가 수백 px 이상 멀어져 긴 공백 뒤 다시 처음부터 시작하는 것처럼 보일 수 있었다.

### 수정
- 정상 간격 `18px` 유지.
- 프레임 루프에서 화면 X/Y 좌표를 반복 측정하는 `repairVisualOverlap()` 제거.
- `collisionFrame`, `bx += deficit` 누적 보정 제거.
- 새 follower 문구를 배치할 때만 `measuredItemWidth()`로 실제 렌더 폭을 측정.
- follower 위치는 항상 `leader x + measured width + 18px`의 절대값으로 계산.
- 이모지/폰트 fallback이 늦게 확정되는 경우 120ms/500ms에 절대 좌표로 재측정.
- 리사이즈 시에도 현재 leader 위치를 유지하고 follower만 다시 정렬.
- 보정값을 누적하지 않으므로 긴 공백이 점점 커질 수 없음.

## 버전 표기 정리
- 런타임 Trace: `START 1.0.0`
- 설치 완료 로그/메시지: `v1.0.0`
- README: v1.0.0 실사용 안정판으로 갱신
- 기존 single-instance mutex와 사용자 설정/히스토리 포맷은 유지해 업그레이드 호환성을 보존

## 자동 검증
- Python 계약 테스트: 35/35 통과
- 실제 프로덕션 `Get-TickerHtml` JavaScript 테스트:
  - 느림 12px/s: 메인 60.00px / 미니 60.00px / 차이 0.00%
  - 보통 20px/s: 메인 100.00px / 미니 100.00px / 차이 0.00%
  - 빠름 28px/s: 메인 140.00px / 미니 140.00px / 차이 0.00%
- 폭이 큰 이모지/폰트 fallback 모의 상태에서 follower 간격 18.00px 유지
- 10초 애니메이션 후에도 간격 18.00px 유지, 누적 드리프트 없음

## Windows 설치 전 자가검증 계약 추가
`TEST_TICKER_WINDOWS.ps1`에서 다음을 검사한다.
- v1.0.0 런타임 trace marker 존재
- `measuredItemWidth()` 존재
- 절대 follower 배치식 존재
- 구형 `repairVisualOverlap()` 부재
- `collisionFrame` 부재
- `bx += deficit` 누적 보정 부재

## 현재 환경에서 주장하지 않는 항목
현재 빌드 환경은 Windows Explorer/WinForms 실데스크톱이 아니므로 다음은 사용자 Windows에서 최종 확인 대상이다.
- 장시간 실제 WebBrowser 폰트/이모지 렌더링에서 공백 재발 여부
- 실제 플로팅 리사이즈/도킹 UI 체감
- 실제 새 ChatGPT/노노 알림 수신

자동 검증과 실기 검증은 구분한다.
