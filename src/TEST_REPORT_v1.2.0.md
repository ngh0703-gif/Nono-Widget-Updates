# Nono Widget v1.2.0 검증 보고서

- Python 계약 테스트: 40/40 통과
- 프로덕션 HTML 엔진 이동거리: 12px/s 60/60, 20px/s 100/100, 28px/s 140/140, 차이 0.00%
- placement-only 간격: 18px 유지
- 개인 상태판 mainExcluded와 tickerExcluded/tickerExcludedParts 독립 계약 추가
- 상태판 숨김/표시, 현재 기록 삭제 시 이전 활성 브리핑 fallback 계약 추가
- 후보 관리 DataGridView 체크박스 및 whole/part 제외 적용 계약 추가
- 자동업데이트 manifest/version/SHA-256/backup/updater 계약 추가
- Windows PowerShell 실제 UI/자가검증은 설치 시 수행되며, 현재 Linux 환경에서는 WinForms 실제 클릭은 통과했다고 주장하지 않음
