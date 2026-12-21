# v1.0.2

### 한국어
- 전투 중 오라 글꼴 갱신 시 금지 객체(`GetFont`) 접근 오류를 수정했습니다.
- 공격대 전투 시작·전투 중 프레임 끊김 대폭 개선: 대기 중인 셀만 부분 갱신하고 숨김 셀·미존재 공대원 슬롯 순회를 생략하며 쿨다운 갱신을 병합했습니다.
- 공용 게임패드·데이터 공유 라이브러리를 최신화했습니다.

### English
- Fixed a forbidden-object `GetFont` error when styling aura text during combat.
- Reduced raid combat stutter by flushing only pending cells on combat entry, skipping hidden/empty slots, and coalescing cooldown updates.
- Updated shared gamepad and data-sync libraries.
