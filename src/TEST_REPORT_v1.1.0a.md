# 노노 위젯 v1.1.0a 설치기 계약 핫픽스 검증

## 원인

배포 본체 `NonoWidget.ps1`은 `Trace 'START 1.1.0'`으로 정상 갱신되어 있었지만 Windows 설치 전 자가검증 `tests/TEST_TICKER_WINDOWS.ps1`만 `Trace 'START 1.0.0'`을 계속 요구해 설치가 중단됐다.

## 수정

- Windows 자가검증 런타임 trace 기대값을 `1.1.0`으로 갱신
- 본체 기능 코드와 v1.1.0 편의기능은 변경하지 않음
- v1.0.0 전광판 안정 엔진 유지

## 검증

- Python 계약 테스트 재실행
- Node 공용 HTML 엔진 테스트 재실행
- Windows 테스트의 구버전 `START 1.0.0` 강제 계약 잔존 여부 검색
- FULL/Source 핵심 파일 해시 비교
