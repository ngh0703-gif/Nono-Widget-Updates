# 노노 위젯 v0.3.18.11a 설치기 핫픽스 검증

## 수정 원인

- v0.3.18.11에서 새로 추가한 `Remove-NonoBriefingMarker` 함수가 `NonoWidget.ps1`에는 존재했으나, 설치 전 Windows 런타임 자가검증(`tests/TEST_TICKER_WINDOWS.ps1`)의 `$needed` 함수 추출 목록에 빠져 있었습니다.
- 그 결과 설치 전 자가검증이 `Remove-NonoBriefingMarker`를 호출하는 시점에 `CommandNotFoundException`으로 중단되었습니다.
- 설치기는 기존 설치본을 중지/덮어쓰기 전에 중단되므로 기존 설치본은 보존됩니다.

## 수정

- `tests/TEST_TICKER_WINDOWS.ps1`의 `$needed`에 `Remove-NonoBriefingMarker` 추가.
- Python 계약 테스트에 `test_windows_selftest_loads_marker_sanitizer_dependency` 추가.
- 이후 새 helper를 Windows 자가검증에서 호출하면서 로드 목록에 누락하면 자동 테스트에서 실패하도록 보강.
- 기능 코드(`NonoWidget.ps1`)의 전광판 속도/도킹/롤링/모아보기 동작은 변경하지 않음.

## 자동 검증

- Python 계약 테스트: 28/28 통과.
- FULL/Source 핵심 파일 동기화 후 패키징.
- 현재 Linux 환경에서는 Windows PowerShell 5.1 런타임 자체를 실행할 수 없어 실제 WinPS 5.1 자가검증 통과를 주장하지 않습니다. 다만 이번 오류를 발생시킨 누락 함수가 `$needed`에 포함되었음을 정적/계약 테스트로 검증했습니다.
