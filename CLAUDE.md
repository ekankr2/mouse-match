# MouseMatch

- 목표(유저 지시): 아무 마우스나, DPI·폴링률이 뭐든 윈도우와 똑같이. 비개발자가 받아 쓰는 앱.
- 서명 = 개인 팀 `9NKB59C8ZU`. 같은 로그인에 있는 DAON PARTNERS는 이음 고객사 팀이니 쓰지 말 것.
  `SIGN="Developer ID Application" ./build.sh` (키는 로그인 키체인에만 있음, 인증서 만료 2028-01-27)
- 공증 = `xcrun notarytool submit <zip> --keychain-profile eklab --wait` 뒤 `xcrun stapler staple`. API 키 원본은 `~/.appstoreconnect/private_keys/`(권한: 제품 개발).
- 기각: 맥 자체 가속에 윈도우 곡선 등록 — `HIDPointerAccelerationTable`, `HIDUserPointerAccelCurves` 둘 다 외부 앱의 쓰기를 거부(2026-12-28, macOS 27.2).
- 가끔 15ms 넘게 멈칫하는 원인은 못 찾음. 커서 갱신을 0/4/8ms 간격으로 바꿔도 같았고(각 25~30초 이동에 6~7번) 맥 기본 상태에서도 나왔다(5초에 4번, 표본 작음). 그래서 간격 조절은 뺐다.
- **감도가 바뀌는 시험은 유저에게 먼저 묻는다**(2026-12-28, 말없이 돌렸다가 지적받음).
- 페이지 = `site/`(Astro, bun) → `eklab.kr/software/mouse-match/`. 배포는 `cd site && bun run deploy`(자동 아님). 파일 크기·버전은 `site/src/text.ts`. 체험판 계산(`engine.ts`)은 `bun test`로 앱과 대조(먼저 `./build.sh`).
- 체험판의 "지금 맥"은 흉내가 아니라 방문자 맥의 실제 움직임이다. 애플 곡선을 추측해서 그리지 말 것.
- 한국어 문구는 slop-check-lang `lint.py`를 통과시킨다.
