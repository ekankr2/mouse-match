# mouse-match

맥에서 로지텍 G102를 윈도우와 같은 감도로 움직이게 하는 상주 프로그램.
윈도우 11 "포인터 정확도 향상" 커서 연산을 마우스 보고마다 그대로 계산해 커서를 옮김.

## 기준 설정

`mousematch.swift` 맨 위 상수.

- `pointerSpeed = 10` 윈도우 포인터 속도 10/20
- `displayDpi = 120` 윈도우 화면 배율 125% (100%=96, 150%=144)
- `vendorID`, `productID` G102. 다른 마우스는 `hidutil list`로 확인해 교체
- 마우스 DPI·폴링레이트는 양쪽 OS에서 같게 (1000 DPI / 1000Hz 기준으로 확인)

## 빌드·실행

```sh
swiftc -O mousematch.swift -o mousematch
swiftc -O measure.swift -o measure
./mousematch --test 20   # 20초만 걸고 원래대로
```

상주는 LaunchAgent(`~/Library/LaunchAgents/kr.eklab.mousematch.plist`, RunAtLoad)로 등록.
손쉬운 사용 + 입력 모니터링 권한 필요. 다시 빌드하면 두 권한을 지우고 다시 추가해야 함.

```sh
launchctl kickstart gui/$(id -u)/kr.eklab.mousematch      # 켜기
launchctl kill SIGTERM gui/$(id -u)/kr.eklab.mousematch   # 끄기 (macOS 기본 감도로 복귀)
./verify.sh   # 켜진 상태에서 진짜 커서 이동량 vs 엔진 예측 대조
```

## 왜 이렇게 만들었나

- macOS 가속은 `HIDMouseAcceleration = -65536`으로 끔. 이때 1카운트 = 1pt (실측 1.000). `HIDPointerAcceleration`은 마우스에 안 먹고, 시스템 설정의 "포인터 가속" 스위치는 속도에 따라 0.33~0.92배로 흔들리는 다른 모드.
- 입력은 CGEvent 델타가 아니라 원시 HID 보고. 이벤트 델타는 약 20%가 보고와 어긋나고 7%는 보고 두 개가 합쳐져서 옴. 윈도우 연산은 보고 단위라 합쳐지면 결과가 달라짐.
- `event.location`만 바꾸면 화면의 커서는 원시 이동량대로 따로 감. 그래서 매 이벤트 `CGWarpMouseCursorPosition`으로 실제 커서를 옮김.
- 움직이는 동안은 시스템이 이벤트에 적어 준 위치를 안 봄. 워프 전에 미리 계산된 이벤트가 줄 서 있어서 30%가 어긋남. 0.1초 쉬었다 움직일 때만 진짜 커서에서 다시 잡음.
- LaunchAgent plist에 `ProcessType = Interactive` 필수. 없으면 우선순위 20(유틸리티)으로 돌아 다른 앱이 바쁠 때 커서가 버벅임. 넣으면 31.
- 트랙패드는 G102가 0.1초 안에 보고했을 때만 변환하는 것으로 제외.

## 미해결: 가끔 버벅임

- 증상: G102는 1000Hz로 보고하는데 WindowServer가 커서 이벤트를 17~23ms 안 만듦. 움직인 시간 5초당 한 번꼴 (20분 감시 4건). 전달 지연 0ms, 탭 꺼짐 0회라 mousematch의 계산 지연은 아님.
- 프로그램을 끄면 23초 움직임에 0건. 이벤트마다 하는 워프 호출이 WindowServer를 바쁘게 한다는 쪽이 유력하나 미확정.
- plist `EnvironmentVariables`로 방식 전환 (다시 빌드 불필요): `MM_NOASSOC=1` 워프 뒤 `CGAssociateMouseAndMouseCursorPosition` 생략(현재 적용), `MM_WARPHZ=250` 워프 빈도 제한(미적용, 다음 후보).
- 측정: `./stutter [초]`를 평소 사용 중에 길게 돌려 "생성 간격" 건수를 움직인 시간 대비로 비교. `ab.sh`, `abc.sh`는 짧은 비교용.

## 검증

- 엔진: 원본 C++ 엔진과 무작위 보고 20만 건 출력 일치.
- 상주 실행: 진짜 커서 52,087pt vs 엔진 예측 52,128pt (0.1%).
- 윈도우 실물과 직접 대조한 적은 없음. 드래그·게임은 미확인.

## 출처

커서 연산은 [junaga/windows-pointer-linux](https://github.com/junaga/windows-pointer-linux)의 엔진(BSD-3-Clause)을 Swift로 옮긴 것. 라이선스 전문은 `LICENSE-windows-pointer-linux`.
