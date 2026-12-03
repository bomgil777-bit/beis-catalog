# 연구장비 카탈로그 편집기

beis.or.kr(부산연구장비정보시스템)에 등록된 장비 정보로 기관별 4페이지 A4 카탈로그를 만들고 PDF로 저장하는 웹 편집기입니다.

## 사용 방법

### 웹에서 바로 쓰기 (GitHub Pages)
저장소의 Pages 주소를 열면 됩니다. 설치가 필요 없습니다.
- 「beis에서 가져오기」 → 기관명 검색 → 장비 선택 → 가져오기
- 왼쪽에서 내용 수정, 오른쪽에서 A4 미리보기
- 「PDF로 저장」 → 인쇄 창에서 대상을 **PDF로 저장**으로 선택

편집 내용은 **각자의 브라우저에만** 저장됩니다. 다른 PC로 옮기거나 공유하려면 「JSON 백업」 파일을 주고받으세요.

### PC에서 쓰기 (start.bat)
`start.bat`를 실행하면 `http://localhost:8787` 에서 편집기가 열립니다.
- 편집 내용이 같은 폴더의 `catalog-data.json` 파일에 자동 저장됩니다.
- 동기화 데이터에 아직 없는 장비도 beis에서 실시간으로 가져올 수 있습니다.

## beis 장비 데이터 자동 동기화
`.github/workflows/sync-beis.yml` 이 매일 03:00(한국시간)에 실행되어 `data/equipment.json` 을 갱신합니다.
- 새로 등록된 장비를 추가하고, 기존 장비는 조금씩 다시 읽어 수정 내용을 반영합니다.
- 매주 일요일에는 목록 전체를 확인해 beis에서 삭제된 장비를 정리합니다.
- 수동 실행: GitHub 저장소 → Actions → 「beis 장비 동기화」 → Run workflow

데이터 출처: beis.or.kr (원 출처: ZEUS 장비활용종합포털)

## 파일 구성
| 파일 | 내용 |
|---|---|
| `index.html` | 편집기 (화면, 4페이지 템플릿, PDF 출력) |
| `data/equipment.json` | beis 장비 동기화 데이터 (자동 생성) |
| `scripts/sync-beis.ps1` | 동기화 스크립트 |
| `server.ps1`, `start.bat` | PC용 로컬 서버 |
