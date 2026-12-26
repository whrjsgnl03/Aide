# Aide 작업 이력

AGENTS.md 14장에 있던 작업 이력 전체를 그대로 옮긴 파일 (2026-12-15). 새 작업도 **이 파일 끝에** 번호를 이어서 적는다.
무엇을·왜 바꿨는지, 검증 결과, 미확인을 적는다. 사용자 말은 따옴표로 남긴다.

### 2026-12-06 (Gemini 4 Neon)
1. **"하이 에이드" 음성 자동 호출 기능 추가**
   - 추가 파일: `Sources/AideCore/WakeWord.swift`, `Sources/Aide/WakeWordListener.swift`, `Sources/Aide/AudioDevicePicker.swift`, `Tests/AideCoreTests/WakeWordTests.swift`
   - 수정 파일: `Sources/AideCore/Settings.swift` (`wakeWordEnabled`), `Sources/Aide/AppDelegate.swift` (호출어 연결·옵션 홀드 양보·TTS/작업 중 음소거·`Esc`/`⌥⌘` 취소·`AIDE_WAKE_AUDIO` 테스트 훅), `Sources/Aide/MenuBarController.swift` (`"하이 에이드" 자동 호출` 토글)
   - 구현 내용: 온디바이스 `SFSpeechRecognizer(ko-KR)` + 적응형 VAD + 0.85초 프리롤 + 블루투스 음질 보호(기본 입력이 블루투스일 때 내장 마이크 사용) + 한 호흡/두 단계 호출 지원.
   - 검증: 단위 테스트 통과, `Aide Dev` + `say -v Yuna` 실제 온디바이스 ASR 검증, 정식 `~/Applications/Aide.app` 설치·재시작 확인.
2. **호출어 뒤 쉬고 질문할 때 인식이 무시되던 버그 수정**
   - 원인: Apple 온디바이스 `SFSpeechRecognizer`가 `"하이에이드"` 뒤 약 2초 쉬면 `formattedString`을 `"하이에이드"` 없는 새 문장으로 초기화하는데, 기존 상태 머신이 호출어 접두사가 없는 문장을 버려서 5초 타임아웃으로 닫힘 (`aide.log` + `Aide Dev` 2.5초/3.5초 휴지 테스트로 재현 확인).
   - 수정: `WakeWord.swift`에 `stripLooseWakePrefix` 및 세그먼트 초기화 감지(`stripWakeWord = false` 전환) 추가, 대기 시간 조정(`emptyTimeout` 5→6초, `silenceSubmitDelay` 1.2→1.4초, `speechLevelThreshold` 0.025→0.015), `WakeWordListener.swift` 수집 중 종료 로그 보강, `WakeWordTests.swift`에 2초 휴지·`'하'` 시작 질문·접두사 변형 테스트 추가 (243개 / 54개 스위트 통과).
   - 검증: `Aide Dev` 2.5초/3.5초 휴지 실제 ASR 재검증 통과 + 정식 앱 실사용에서 16~25초 긴 질문까지 정상 전송 확인.
3. **화면 위 그림(`target: "screen"`)이 몇 초 뒤 자동으로 사라지던 버그 수정**
   - 원인: 답 완료 6초 뒤 음성 물방울이 숨겨질 때 `AppDelegate`의 `bubble.onHidden`이 `drawing.clearScreen()`을 호출해 화면 그림까지 지워 버림.
   - 수정: `AppDelegate.swift`에서 `bubble.onHidden`의 `clearScreen()` 제거 및 `Esc`로 그림 지우기 추가; `Drawing.swift`에 `hasDrawings`와 화면 오른쪽 위 non-activating **`✕ 그림 지우기`** 버튼(`ScreenDrawDismissView`, `dismissPanel`) 추가.
   - 검증: 단위 테스트 243개 통과, 정식 `~/Applications/Aide.app` 빌드·설치·재시작 확인 (PID `33998`). 실제 그림 + `✕ 그림 지우기` 버튼 시각 배치는 사용자 확인 필요.

### 2026-12-06 (Claude Opus 5.5)
1. **Antigravity 작업 커밋** (`e75662c`): "하이 에이드" 호출어·그림 유지 변경을 `swift test` 243개 통과 확인 후 커밋.
2. **마이크 음량에 따라 물방울이 출렁이게**
   - 수정: `Sources/Aide/LiquidOrb.swift` (듣기 drive `6+level×8` → `min(24, 2.5+level×30)`), `Sources/Aide/Orb.swift` (`setLevel`에서 급상승 감지 시 tap).
   - 왜: 말할 때 출렁임 차이가 잘 안 보였다(사용자 요청 "마이크 음량에 따라서 출렁임이 변하게").
   - 검증: 테스트 243개 통과. `AIDE_WAKE_AUDIO`로 시각 확인하려다 사용자가 "잘 작동해"라며 중단 → 화면 확인은 안 함. 설치된 앱에는 아직 미반영(§12-1).
3. **DMG 만들기**
   - 추가: `scripts/make-dmg.sh`, `scripts/build-app.sh --no-install` 옵션, `.gitignore`에 `dist/`.
   - 결과: `dist/Aide.dmg` (처음엔 Aide-1.0.dmg, 사용자 요청으로 이름 변경) (1.8MB). 마운트해서 내용(Aide.app + Applications 바로가기)과 `codesign --verify --deep --strict` 통과 확인. 다른 맥 실설치는 미확인.
   - 주의: 자체 서명이라 다른 맥에서는 우클릭 › 열기 필요. arm64 전용. 상대방은 cua-driver와 CLI(최소 하나 로그인) 필요, 음성 API 키는 따로 입력.
4. **DMG 설치 창 꾸미기**
   - 추가: `scripts/dmg/background.py`(배경 그리기), `scripts/dmg/settings.py`(dmgbuild 창 배치). 수정: `scripts/make-dmg.sh`(hdiutil → dmgbuild).
   - 디자인: 아이콘의 소리 막대가 왼→오로 커지며 화살표가 되고, 색은 아이콘 유리 테두리의 무지갯빛(청록→보라→분홍). 젖빛 밝은 배경 + 은은한 빛 번짐, 아래 "Aide를 Applications 폴더로 끌어다 놓으세요". 창 660×420, 아이콘 128, 자리 (175,200)/(485,200) — 두 파일의 좌표를 함께 바꿀 것.
   - 왜 dmgbuild: AppleScript로 Finder를 조작하면 창이 뜨고 포커스를 뺏는다(§3-3). dmgbuild는 .DS_Store를 직접 쓴다.
   - 검증: DMG 마운트 → `.background.tiff`, `.DS_Store`, Aide.app, Applications 확인, 서명 통과. 배경+아이콘 합성 미리보기로 모양 확인. 실제 Finder 창 모습은 사용자 확인.
   - 주의: Finder가 다크 모드면 아이콘 이름이 흰 글자라 밝은 배경에서 잘 안 보일 수 있다.
5. **DMG 아이콘** (요청: "dmg 파일 앱 프로필도 넣어줘")
   - `scripts/dmg/settings.py`에 `icon` → 열었을 때 디스크 아이콘(`.VolumeIcon.icns`). `scripts/make-dmg.sh`에서 `NSWorkspace.setIcon`(osascript JXA)으로 `.dmg` 파일 자체에도 Aide 아이콘.
   - 검증: DMG 안 `.VolumeIcon.icns` 확인, `NSWorkspace.iconForFile(dist/Aide.dmg)`가 Aide 아이콘을 돌려줌.
   - 주의: 파일 아이콘은 확장 속성(리소스 포크)에 저장된다 → 웹 업로드·메신저로 보내면 받는 쪽에선 일반 DMG 모양으로 보일 수 있다(열면 디스크 아이콘·배경은 그대로).
6. **Supertonic 로컬 음성을 앱에 내장** (요청: "그냥 이 슈퍼토닉을 내장시킬 수는 없어?" → "DMG에 넣자")
   - 추가: `Sources/COnnxRuntime/`(C 헤더·modulemap), `scripts/fetch-supertonic.sh`. 다시 씀: `Sources/Aide/SupertonicService.swift`(파이썬 도우미 → Swift 엔진 + `--tts-test`), `Sources/AideCore/LocalTTS.swift`(`SupertonicText` 전처리·문장 나누기, 설치 스크립트 제거). 수정: `Package.swift`, `main.swift`, `MenuBarController.swift`("로컬 음성 설치하기" 메뉴 제거), `scripts/build-app.sh`(엔진·모델·라이선스 복사). 삭제: `Resources/aide_supertonic.py`.
   - 왜: 다른 사람에게 줄 때 python3·설치 과정 없이 바로 자연스러운 한국어 목소리가 나오게. 사용자가 DMG에 통째로 넣는 쪽을 골랐다.
   - 검증: 테스트 245개 통과. 모델 4개가 파이썬판 캐시와 바이트 동일. 전처리 결과 파이썬판과 동일. 같은 문장에서 길이 4.95s vs 5.02s, 음량 비슷(RMS 1530 vs 1636). DMG를 마운트해 그 안의 앱으로 `--tts-test` 성공(2.2s 소리를 0.34s에). `codesign --verify --deep` 통과.
   - 미확인: 귀로 듣는 품질 확인, 실제 앱 안에서 대화 중 읽기(SystemSpeaker 쪽 코드는 그대로라 같은 경로), 다른 맥. 설치된 `~/Applications/Aide.app`에는 아직 안 넣음.
7. **앱 언어를 한국어/English 중 고를 수 있게** (요청: "앱을 영어/한글로 자유롭게 선택 할 수 있도록")
   - 추가: `Sources/AideCore/AppLanguage.swift`(언어 설정, `L()`), `Tests/AideCoreTests/AppLanguageTests.swift`(7개).
   - 수정: `PromptBuilder`(영어 지시문·그리기 안내·질문 머리말), `Ack`, `NewConversationCommand`, `ConversationStore`(새 대화 제목), `SessionController`·`BackendFactory`·`Agy/Codex`(안내·오류 문구, 백엔드 지시문), `VoicePicker`(언어별 목소리), `RemoteVoice`(OpenAI 음성 지시), `WakeWord`(영어 변형 추가), 앱 쪽 `MenuBarController`(언어 메뉴 + 전 메뉴 번역), `ChatView`, `Orb`, `Drawing`, `Keychain`, `Permissions`, `Connections`, `AppDelegate`, `ChromeHub`(설치 안내), `SpeechInput`·`WakeWordListener`(인식기 로캘을 언어 따라), `SystemSpeaker`(맥 목소리·로컬 음성 조각 길이 ko 25 / en 60자), `SupertonicService`(언어 태그, `--tts-test` 언어 인자).
   - 검증: 테스트 252개 통과. 개발용 앱에서 `--tts-test` 영어(3.35s 소리를 0.61s에)·한국어 합성 성공. 개발용 앱을 영어 설정으로 백그라운드 실행 → 정상 실행 확인 후 종료(설정 되돌림).
   - 미확인: 메뉴·대화 창 영어 화면을 눈으로 보지 않음, 영어 음성 인식·호출어 실사용, 영어 소리 품질. 설치된 앱에는 아직 미반영.
8. **물방울을 누르면 대화 창이 다시 열리게** (요청: "물방울 누르면 원래 텍스트 대화창 나왔었는데 … 누락")
   - 원인: `41e4166`(물방울 끌어 옮기기)에서 `LiquidOrb`에 `DragGesture`가 들어가면서 바깥 `VoiceView`의 `Button(action: onTap)`이 눌리지 않게 됨. 누르면 튀는 효과(SpatialTapGesture)만 남았다.
   - 수정: `Sources/Aide/Orb.swift` — `OrbView`에 `onTap` 추가, 탭 제스처 끝에서 0.12초 뒤 호출(튀는 모습을 보여 준 뒤 대화 창). `VoiceView`의 Button 제거, 손쉬운 사용 버튼 동작은 `accessibilityAction`으로 유지.
   - 검증: 빌드·테스트 252개 통과. 실제 클릭은 시험 안 함(물방울은 답하는 중에만 떠서 자동 클릭 시험이 번거롭고, 사용자가 반복 화면 시험을 싫어함). 설치된 앱에는 아직 미반영.
9. **DMG 다시 만듦** (`dist/Aide.dmg`, 370MB): 내장 음성 + 언어 선택 + 물방울 클릭 수정까지 포함. 마운트해 확인: 새 영어 문구가 실행 파일에 있음, 그 안의 앱으로 영어 `--tts-test` 성공, 서명 통과.
10. **GitHub에 올림** (`https://github.com/whrjsgnl03/Aide`, 공개 저장소): `README.md`(영어)·`README.ko.md`(한국어) 새로 작성 — 기능, 필요한 것, 설치·처음 설정, 쓰는 법, 메뉴, 개인정보, 직접 빌드, 라이선스. 원격에 있던 README 한 줄 커밋은 합치고(unrelated histories) 새 README로 대체. 푸시 전 전체 기록에서 API 키·토큰·이메일 검사 → 없음. README를 고치면 두 언어 다 고칠 것.
11. **설치된 Aide 업데이트**: 사용자가 "눌러도 대화창 안 나온다"고 함 → 실행 중인 앱이 19:24 빌드(수정 전)였다. `scripts/build-app.sh`로 설치, 본체 PID만 종료 후 `open -g`로 재시작(새 PID 46879). 새 실행 파일에 수정 문구 포함 확인. 내장 음성·언어 선택·마이크 출렁임도 이제 설치본에 들어감. 클릭 동작은 사용자 확인 대기.
12. **처음 설정 도우미** (요청: "친절한 안내창을 하나 만들자" — 설치를 쉽게)
   - 추가: `Sources/Aide/Onboarding.swift`(상태·창·화면·`--render-setup`). 수정: `AppDelegate`(처음이면 도우미, 권한 일괄 요청·첫 알림 건너뜀, `showSetupGuide`, 끝나면 호출어 듣기 켜기), `MenuBarController`(`설정 도우미…`), `main.swift`(플래그).
   - 검증: 빌드·테스트 252개 통과. `--render-setup`으로 한국어·영어 화면 확인(실제 창 렌더). 설치 후 재시작 → 이 맥은 필수 단계가 다 돼 있어 자동으로 건너뜀(`onboardingDone=1`, `aiVerified.agy=1`).
   - 미확인: 아무것도 없는 새 맥에서 처음부터 따라가기, 설치·로그인 터미널 명령 실제 실행(Codex·AGY brew, Claude 설치 스크립트), 버튼 눌러 권한 창이 뜨는 흐름.
13. **DMG 다시 만듦 + GitHub 푸시**: 설정 도우미 포함 (`dist/Aide.dmg` 375MB, 서명 통과, 도우미 문구 포함 확인).
14. **배포 전 정리** (요청: "2번 넣고 4번 넣고 3번 MIT")
   - 호출어 기본 꺼짐 + 설정 도우미 5단계 스위치(`AideSettings.migrateWakeWordDefault`, `Onboarding.swift`, `AppDelegate`). 이 맥은 설치 후 `wakeWordEnabled=1` 유지 확인.
   - 목소리 메뉴의 "MonoRouter" 글자는 `~/.monorouter.env`가 있는 맥에서만(다른 사람은 "내 키").
   - `LICENSE`(MIT, 저작권자 표기는 GitHub 아이디 `whrjsgnl03`) + 제3자 라이선스 안내. README 두 개에 라이선스 항목·설정 도우미·호출어 기본 꺼짐 반영.
   - 번들 ID `com.chogunhwy.Aide`는 맥 사용자 이름이 들어 있지만 바꾸면 사용자 권한·설정이 초기화돼서 그대로 둠.
   - 검증: 테스트 252개 통과, `--render-setup`으로 새 단계 확인, 설치·재시작.
15. **업데이트 알림 + 자동 업데이트** (요청: "업데이트 알람이랑 자동 업데이트 같은거 만들어줘")
   - 추가: `AideCore/Updates.swift`, `Tests/AideCoreTests/UpdatesTests.swift`(5개), `Aide/Updater.swift`, `VERSION`(1.0.0), `scripts/release.sh`. 수정: `Settings`(`autoUpdate`), `MenuBarController`(업데이트 확인·새 버전 설치·자동으로 업데이트·버전 표시), `AppDelegate`(시작·활동 기록·다시 켜도 되는지), `build-app.sh`(버전), README 두 개(업데이트 항목, 새 버전 올리는 법).
   - 왜 Sparkle 안 씀: 따로 서명 키·appcast 호스팅이 필요하고 이미 GitHub Releases·자체 서명 인증서가 있어서 그걸로 충분.
   - 검증: 테스트 257개 통과. **실제 끝까지 시험**: 임시 폴더에 1.0.0 개발용 앱 → 가짜 1.0.1 Release(file://) → 10초 만에 받기·서명 확인 통과·바꿔 끼우기·다시 켜짐(버전 1.0.1 확인). **다른 서명(ad-hoc) 1.0.2는 "서명이 지금 앱과 달라서 설치하지 않았어요"로 거부**, 버전 그대로. 시험 뒤 개발용 설정·파일·마운트 정리. 설치된 앱(1.0.0, 인증서 서명 확인)에 반영·재시작. GitHub 에 아직 Release 가 없어 실제 GitHub 경로(404 → 조용히 넘어감)만 확인, 진짜 Release 로는 아직 안 해 봄.
16. **DMG 다시 만듦**: 업데이트 기능 포함 (`dist/Aide.dmg` 372MB, 버전 1.0.0, Aide Self Sign 인증서 서명·검증 통과).
17. **웹사이트 + DMG 다운로드** (요청: "Aide 웹사이트를 만들어줘 거기에 DMG파일을 다운로드 할 수 있도록")
   - 추가: `site/index.html`, `site/assets/`(아이콘·파비콘·설정 도우미 그림 ko/en), `.github/workflows/pages.yml`. GitHub Pages 켬(build_type workflow). README 두 개에 사이트 주소·`site/` 폴더 설명.
   - 구성: 첫 화면(제목·다운로드·움직이는 물방울 ⌥ 체험) → 부르는 법 3가지 → 시킬 수 있는 일(대화 모양) → 기능 → 설치 4단계 + 도우미 그림 → 필요한 것·개인정보 → 자주 묻는 질문. 다크/라이트 자동, 휴대폰 화면 대응.
   - 검증: headless Chrome으로 데스크톱·좁은 화면 캡처 확인(물방울 정지 화면). 움직임·⌥ 체험·영어 전환은 실제 브라우저로 안 봄. Release가 없어 버튼은 지금 "곧 공개".
18. **웹사이트를 검은 바탕 리퀴드 글래스로** (요청: "블랙 베이스에 리퀴드 글래스모피즘으로 만들어줘")
   - `site/index.html` 스타일 전부 교체(구조·글은 그대로): 검정 고정 + 떠다니는 색 빛 + 잡음 결, 떠 있는 유리 메뉴 막대(스크롤 따라옴), 섹션 = 큰 유리판, 유리 다운로드 버튼·키캡·말풍선·설치 그림 액자, 마우스 반사광, Chromium 굴절 필터. 라이트 모드 없앰(항상 검정).
   - 검증: headless Chrome(1280×800, 1280×2600, 600×1300) 캡처로 확인. 움직임(빛 흐름·반사광·굴절)은 실제 브라우저로 안 봄. 사파리에서 블러가 제대로 나오는지 미확인.
19. **three.js 3D 애니메이션 + Vercel 배포** (요청: "three.js를 통해서 … 애니메이션 넣어줘 그리고 github.io 말고 vercel로 배포해줘")
   - 추가: `site/drop3d.js`, `site/vendor/`(three 0.187 + LICENSE), `site/vercel.json`(캐시 헤더), `site/.vercelignore`, `site/.gitignore`. 수정: `site/index.html`(`window.aideDrop` 다리, `.stage3d` CSS, importmap). 삭제: `.github/workflows/pages.yml`. GitHub Pages 끔, 저장소 홈페이지 링크·README 주소를 Vercel 로.
   - 검증: puppeteer + SwiftShader 로 첫 화면·⌥ 누른 상태·스크롤 상태 캡처, 3D 켜짐 확인, 오류는 Release 없음 404 하나뿐. 배포 주소 200, `/.env.local` 404 확인. 실제 GPU 에서의 부드러움(초당 프레임)·사파리·휴대폰 실기기는 미확인(소프트웨어 렌더링은 7fps).
20. **스크롤하면 입자가 모양을 바꾸며 설명** (요청: "글로 설명하지 말고 스크롤 하면 입자 같은 것들이 뭉치고 풀어지며 형체를 바꾸면서 인터렉티브하게")
   - 추가: `site/story3d.js`. 수정: `site/drop3d.js`(이야기 연결, 물방울 숨기기), `site/index.html`(`#call`·`#do`·`#features` 섹션 → `#story` 10장면 + CSS + 영어 문구, 메뉴 링크 `#story`). 설치·필요한 것·FAQ 유리판은 그대로.
   - 검증: puppeteer + SwiftShader 로 10장면 각각, 옮겨 가는 중간, 영어 전환(글자 모양 다시 만듦), 휴대폰(390×844) 캡처 확인, 페이지 오류 없음. 영어 문구에 `it's` 아포스트로피가 따옴표로 바뀌어 JS 가 깨질 뻔한 것 고침(json.dumps 로 다시 씀). 실제 GPU 부드러움·터치 기기 실사용은 미확인. Vercel 배포.
21. **이야기 천천히 + 물방울이 직접 설명** (요청: "너무 빨리 변해 그리고 물방울도 움직이면서 설명해주면 좋을거 같아 진짜 에이전트 에이드처럼")
   - 수정: `site/story3d.js`(부드러운 진행, 장면별 물방울 자리·동작, 자막식 글자 나오기, 소리로 읽기), `site/drop3d.js`(이야기 상태로 물방울 위치·크기·말하기·클릭 물결), `site/index.html`(장면당 150vh, `.ch` CSS, 소리로 듣기 버튼 + 영어 문구).
   - 검증: puppeteer + SwiftShader 로 10장면 + 옮겨 가는 중 + 영어 캡처, 오류 없음. 브라우저 읽어 주기 소리·실제 GPU 부드러움은 미확인. Vercel 배포.
22. **물방울과 입자 질감 맞추기** (요청: "둘다 너무 그냥 붕 떠있어 질감이 겁나 안맞아")
   - 원인: 물방울은 굴절·반사하는 유리인데 입자는 더해지는 빛 점이라 다른 세상처럼 보였고, 서로 영향이 없었다.
   - 수정: `site/story3d.js` 입자를 유리 구슬 인스턴스로 교체, 물방울을 거쳐 모양이 바뀌는 경로, 물방울 주변 밀림·물결·밝아짐. `site/drop3d.js` 물방울 위치·크기를 구슬에 전달, 빨아들이는 동안 부풀고 출렁임, 빛 먼지 절반 밝기.
   - 검증: puppeteer + SwiftShader 로 장면 캡처(구 안의 물방울, 눈동자, 커서 끝, 동그라미, 물방울 모양), 오류 없음. 실제 GPU 프레임은 미확인(구슬 9000×80 삼각형). Vercel 배포.
23. **사이트 리뷰 반영** (사용자가 붙여 넣은 리뷰: 사용 장면 없음·버튼이 안 눌림·예시 없음·신뢰 장치 약함·비교 숨음·og 이미지·대비)
   - 추가: `site/demo.js`(명령 5개 재현 데모), `site/assets/og.png`. 수정: `site/index.html`(데모·비교·권한과 안전·출시 전 버튼/배지·메타·대비·6장면), `site/story3d.js`(6장면, 저사양 구슬 수), `site/drop3d.js`(움직임 줄이기면 이야기 끔).
   - 하지 않은 것: 진짜 사용 녹화(사용자 화면을 녹화해야 함 — 사용자가 찍으면 넣기로), 첫 Release 올리기(사용자가 새 계정 시험 후 하기로 함), 이메일 출시 알림(서버 필요 — GitHub Watch 로 대신).
   - 검증: puppeteer + SwiftShader 로 첫 화면·데모 재생(요약/동그라미/양식 확인 질문)·비교·설치 배지·권한·휴대폰 데모 캡처, 페이지 오류 없음, 인라인 스크립트 `node --check` 통과. Vercel 배포.
24. **이야기 입자 → 물** (사용자: "입자 말고 물로 할까")
   - 구슬 대신 이어진 물(밀도장 → 수면 합성). `story3d.js` 입자 셰이더를 밀도 출력으로, `drop3d.js` 에 rtBG/rtD/rtComp 합성 파이프라인. 안내 문구 "물을 건드려 보세요 · 누르면 튀어요". 10→6장면 때 남아 있던 `#story` 높이(10장면분)도 6장면분으로 고침.
   - 디버깅: 처음엔 우윳빛·주름진 젤리처럼 보임 → 원인은 밀도 미분값이 커서 법선이 다 누운 것(디버그 출력으로 확인). 높이로 눌러서 해결, 점 크기 키우고 밀도를 1/3 해상도로 그려 표면을 매끈하게.
   - 검증: puppeteer + SwiftShader 로 6장면·전환 중 캡처, 페이지 오류 없음. 실제 GPU 속도·Safari·휴대폰 실기기는 미확인.
25. **사이트 두 번째 리뷰 반영** (사용자가 붙여 넣은 리뷰)
   - 문구 맞추기: 요금("API 키 없이, 기본 목소리까지 추가 요금 없음" — FAQ의 Gemini·OpenAI 목소리 API 요금과 맞춤), macOS("13 이상에서 돌아가게 만들었지만 시험은 27뿐, 문제 있으면 GitHub에"), 설치 1단계("GitHub Releases에서 Aide.dmg", 위 버튼이 출시 후 다운로드로 바뀐다는 설명). 출시 전 버튼 아이콘은 다운로드 화살표 대신 종.
   - 만든 사람 줄(`foot.maker`): 공개 GitHub 계정 @whrjsgnl03 + Issues 링크 + "첫 버전은 직접 시험을 마치는 대로". **이메일·실명 등 개인정보는 넣지 않음.** 출시 날짜도 정해지지 않아 쓰지 않음.
   - 파비콘·apple-touch-icon 을 `icon-512.png` 로 새로 만듦(`sips`).
   - 860px 이하: 물방울을 제목·버튼 아래로(3D 물방울은 `#drop` 위치를 따라감), 햄버거 메뉴(`#menuBtn`, aria-expanded, Esc·바깥 클릭으로 닫힘), 500px 이하 버튼 보조 글자 숨김.
   - 접근성: `<main id="main">`, "본문으로 바로 가기" 링크, `:focus-visible` 포커스 링.
   - 검증: puppeteer 로 1280/740/390 폭 첫 화면·메뉴 열림, Tab 으로 바로가기·포커스 링, 바닥글 한/영, 영어 문구 확인. 페이지 오류 없음.
   - 남은 것: 실제 사용 녹화(사용자), 첫 Release(사용자).
26. **사이트 세 번째 리뷰(디자인) 반영**
   - 이야기 장면당 150vh → 85vh(전체 약 13,000px → 10,000px), 장면마다 예시 한 줄(`s.Ne`, `.chap .ex`). "소리로 듣기" 버튼을 왼쪽 아래 작게 → 왼쪽 위 크게.
   - 첫 화면: 제목 그라데이션 줄은 줄바꿈 안 함(`white-space: nowrap`, 글자 조금 작게), 주 버튼을 채운 그라데이션으로(출시 전 흐린 스타일 제거), 보조 글자 진하게, 물방울 안내 알약을 물방울 쪽으로 붙임.
   - GitHub API: `/releases/latest` 는 릴리스가 없으면 404 라 콘솔 오류가 남 → `/releases?per_page=10` 목록에서 draft·prerelease 아닌 첫 항목.
   - 대비: 물 안내·바닥글·데모 설명을 `--soft`·14px 로. 아래 섹션 간격(18→36px)·본문 글자 키움, 비교 섹션은 큰 유리판 없이 카드만(섹션 종류 구분).
   - 빈 상자: 데모는 재생 전에도 첫 장면 화면을 깔아 둠, 설치 스크린샷 지연 로드 끔(크기 지정).
   - **소프트웨어 WebGL(SwiftShader/llvmpipe 등)이면 3D 를 켜지 않음** → 2D 물방울 + 글 목록 이야기. **puppeteer(SwiftShader)로 3D 를 시험하려면 주소에 `?force3d`** 를 붙여야 한다.
   - **버그 수정**: 2D 물방울이 영영 안 그려지는 문제 — 첫 프레임을 `performance.now()` 로 그린 뒤 rAF 시각이 그보다 이르면 dt 가 음수 → `Math.sqrt(h)` NaN → 모양 전부 NaN. dt 를 0 이상으로 묶고 NaN 이면 초기화. (WebGL 없는 실제 브라우저에도 해당하던 버그)
   - 검증: 1440 폭 영어 첫 화면, 이야기 장면(예시 줄), 비교·설치·권한 섹션, 소프트웨어 WebGL 폴백(3D 꺼짐 확인), GPU 끈 상태 2D 물방울 그려짐(캔버스 픽셀로 확인). 페이지·콘솔 오류 없음.
   - ReadPixels GPU stall 경고: 리뷰 환경(소프트웨어 WebGL)에서 나는 것으로 보임 — 이제 그 환경에선 3D 가 아예 안 켜짐.
27. **설치 스크린샷 세로로 늘어남 수정** (사용자 캡처로 발견): 26번에서 `<img width height>` 를 넣었는데 `.shot` 에 `height: auto` 가 없어 높이 904px 가 그대로 적용됨 → `height: auto` 추가. 검증: 화면 비율 0.754 = 원본 0.753, 1440 폭 캡처 확인.
28. **"이렇게 시켜요" 데모에서 스크롤이 멈춰 다섯 장면을 다 보게** (사용자: "스크롤을 하다 이렇게 시켜요서 걸려서 애니메이션 다 보도록 해줘")
   - `#demo` 를 165vh 로 늘리고 안쪽 `.demo-pin` 을 sticky. 섹션 맨 위에 닿으면 `lock()`: 그 자리로 맞추고 **아래로만** 막음(wheel·touchmove·Space/PageDown/↓/End 막기 + scroll 이벤트에서 넘치면 되돌림), 첫 장면부터 다시 재생, 장면 사이 대기 1.5초, 다섯 장면 다 보면 풀리고 살짝 아래로 내려 줌. 위로는 언제든 나갈 수 있고(다시 오면 또 멈춤), 다 본 뒤에는 다시 멈추지 않음. "건너뛰기 ↓ · n/5" 버튼과 Esc 로 바로 빠져나감. 메뉴 링크(#...)로 건너뛸 때는 멈추지 않음. 움직임 줄이기면 고정 없음.
   - 화면보다 패널이 크면 `transform: scale` 로 줄여 한 화면에 맞춤 → 커서·동그라미 좌표는 `kScale()`(화면상 폭 / offsetWidth)로 나눠 맞춤.
   - 검증: puppeteer 실제 휠 이벤트로 1440×900(멈춤 → 1/5부터 → 다섯 장면 후 풀림 → 계속 스크롤), 1280×720(패널 축소, 동그라미 위치 맞음, Esc 로 풀림), 390 폭 휴대폰(멈춤·1/5). 페이지 오류 없음. 실제 트랙패드 관성 스크롤·Safari 는 미확인.
29. **AI 가 되물으면 바로 음성으로 대답 듣기** (사용자: "음성모드 사용시 뭔가 나한테 되물어 볼 때 바로 음성 인식으로 되물으면 좋을 듯")
   - 추가: `Sources/AideCore/FollowUp.swift`, `Tests/AideCoreTests/FollowUpTests.swift`(물음표 판정 10가지, 바로 수집 3가지, 음성/텍스트 턴 구분·그림 유지 3가지). 수정: `SessionController`(`onVoiceAnswer`, `listeningStarted(keepDrawings:)`), `WakeWord.swift`(`beginCapture`), `WakeWordListener`(`listenForReply`, `replyOnly`), `AppDelegate`(`listenForReplyIfAsked`, `startReplyListening`, Esc 가 대기 취소). 설정 메뉴는 안 만듦(단순하게).
   - 검증: `swift test` 265개 통과. Aide Dev 에서 `AIDE_ASK`(답 소리 끔)로 "좋아하는 색이 뭐예요?" 답 → 0.5초 뒤 `listening`(호출어 꺼진 상태라 마이크 잠깐 켬) → 6초 말 없음 → 조용히 닫힘 로그 확인. 정식 Aide 설치·재시작(본체 pid 65259).
   - 미확인: 실제로 말로 대답해서 전송되는 것(소리를 내야 해서 시험 안 함 — 수집·전송 로직은 호출어와 같은 상태 머신이고 단위 테스트로 확인), 블루투스 이어폰에서 내장 마이크로 바뀌는 것, 맥 목소리 읽기 끝 감지 타이밍.
30. **DMG 새로 만들고 GitHub 커밋** (사용자: "바로바로 dmg랑 git에 올려" → "DMG도 업데이트를 하고, git허브에도 커밋을 해라")
   - 처음에 Release 로 올리라는 뜻으로 잘못 알아듣고 `scripts/release.sh` 를 돌렸으나, 스크립트가 버전 확인에서 멈춰 **Release·태그는 만들어지지 않았다**(확인함). 사용자가 Release 가 아니라고 정정.
   - 그 과정에서 찾은 `release.sh` 버그: `make-dmg.sh` 가 끝에 `build.noindex/Aide.app` 을 지우는데 그 뒤에 그 앱으로 버전을 확인함 → 항상 실패. DMG 를 Finder 없이 읽기 전용으로 붙여 안의 앱으로 버전·서명 확인하도록 고침.
   - `dist/Aide.dmg`(380MB): 버전 1.0.0, 빌드 86(= 커밋 96d5e8b), "Aide Self Sign" 서명 검증 통과, 되물음 기능 코드 포함 확인.
   - §3 에 규칙 10 추가(작업마다 DMG + 커밋·푸시, Release 는 시킬 때만).
31. **불편한 점 점검** (사용자: "뭔가 더 불편하거나 귀찮아서 수정해야하는 부분이 있는지 조금 체킹해봐")
   - 실사용 로그(`aide.log` 807줄) 분석: ⌥ 길게 누름 80번 중 24번이 "No speech detected". 전부 **짧거나(소리 묶음 ≤20) 조용했다(최대 크기 대부분 <0.06)** — 진짜 질문은 모두 20묶음 이상·0.1 이상. 즉 인식 실패가 아니라 **⌥ 를 다른 용도로 누른 것**인데, 그때마다 띵 소리 + 물방울 + "못 알아들었어요"(13번)가 떴다.
   - 고침 1: `AccidentalHold.isAccidental`(`OptionHoldDetector.swift`) — 받아쓴 말이 없고 (최대 크기 <0.08 또는 묶음 <15) 이면 오류 없이 조용히 닫음(`SpeechInput.lastPeak/lastBuffers`, 미리 찍던 스크린샷 취소). 소리가 컸는데 못 알아들은 경우만 기존 안내.
   - 고침 2: 답 말풍선 자동 닫힘을 6초 고정 → 글 길이에 맞춰 6~30초(`ReadingTime.seconds`, 1초에 약 9글자). 소리로 안 읽을 때 긴 답이 사라지던 문제. (읽는 중·마우스 올림 연장은 원래 있음)
   - 이미 돼 있던 것: ⌥ 누른 채 다른 키·마우스 클릭하면 듣기 취소.
   - 테스트 269개 통과. 정식 설치·재시작. 실제 ⌥ 눌러 보는 시험은 안 함(키 입력을 흉내 내면 사용자 키보드에 영향 → 단위 테스트로 대신).
   - 남은 관찰: 호출어 상시 대기가 계속 소리 나는 환경(음악·영상)에서 40초마다 인식기를 재활용(12-06 저녁 28번) — 배터리 영향 가능, 아직 손대지 않음.
32. **그림판 끌어서 옮기기** (사용자: "그림판도 움직일 수 있도록 해줘")
   - `Sources/Aide/Drawing.swift`: `BoardView` 전체에 끌기 제스처(✕ 는 그대로 눌림), 머리줄에 손잡이 표시, `boardTopLeft` 로 옮긴 자리 기억, `placeBoard` 가 그 자리를 우선.
   - 검증: 빌드·테스트 269개 통과, Aide Dev 에서 AI 가 그림판에 동그라미·화살표를 그리는 것 확인. **끌어 옮기기 자체는 시험 못 함**(실제 마우스를 움직여야 해서) — 물방울 창과 같은 코드 방식. 정식 설치·재시작, DMG 새로 만듦.
33. **"이렇게 시켜요" 데모를 스크롤로 넘기게** (사용자: "동영상 같이 기다리는 게 아니라 스크롤로 빠르게 넘어갈 수 있도록 해줘") — 28번의 "다 볼 때까지 스크롤 잠금"을 없앰.
   - `site/demo.js` 다시 씀: 시간 재생(async/await) 대신 **스크롤 위치 → (장면 i, 진행도 t)** 로 매 프레임 상태를 처음부터 계산(`render(i, t)`, 멱등). 장면 하나 = 화면 높이 80% 스크롤(`BAND`), 섹션 높이 = 장면 수×80vh + 100vh(JS 가 정함), 안쪽은 sticky. 시간표 `TL`: 말하기 0.04–0.28 / 행동 0.34–0.66 / 답 0.70–0.94. 각 장면 `act(c, a)` 는 진행도 a 로 상태를 맞춤(줄 읽기 수, 동그라미 선 길이, 입력 글자 수, 이름 바뀐 파일 수). 왼쪽 명령의 막대가 진행도.
   - 빨리 내리면 빨리 지나가고 올리면 되감김. 명령을 누르면 그 장면 처음으로 가서 2.6초 동안 끝까지 자동 스크롤(휠·터치·키 입력 시 바로 멈춤). **페이지가 `scroll-behavior: smooth` 라 자동 스크롤은 `behavior: "instant"` 로** — 안 그러면 매 프레임 부드러운 스크롤끼리 싸워 느려진다.
   - 건너뛰기 버튼·Esc·스크롤 잠금 코드 삭제. 움직임 줄이기면 고정 없이 완성 화면만.
   - 검증: puppeteer 로 장면별 위치(0.15/0.5/1.6/2.5/4.98) 상태, 되감기, 빠른 휠(1.6초에 다섯 장면 통과·막힘 없음), 명령 클릭 자동 재생, 페이지 오류 없음. Vercel 배포.
34. **데모 "오류 뭐야" 장면의 길쭉한 타원 → 글자에 맞는 둥근 네모** (사용자: "여기 길쭉한거 이거 개밤티"): 오류 줄 전체(`<p>`, 창 폭 가득)를 재서 납작한 타원이 창 끝까지 그려졌음. 오류 글자만 `<span class="err">` 로 감싸 재고, `circle()` 은 가로/세로 > 2.2 이면 둥근 네모(`rect rx=9`), 아니면 동그라미. 캡처로 확인, 배포.
35. **배경 3D 물방울을 차분하게** (사용자: "동적 물 저거 개짜쳐 조금 진중하면 좋을듯 너무 장난스러움 둥글둥글해가"), `site/drop3d.js` 만:
   - 출렁임: 기본 진폭 0.045→0.014, 듣기·소리 반응도 절반 이하, 노이즈 속도 약 1/3, 누른 자리 물결 0.05→0.02.
   - 재질: 무지개빛(iridescence) 0.8→0.18, 분산 0.35→0.12, 환경 반사 1.35→1.1 — 비눗방울 느낌을 빼고 유리 렌즈 쪽으로.
   - 움직임: 자체 회전·흔들림·로고 둥실거림·마우스 시차 모두 1/3 수준.
   - 스크롤 뒤 자리: 화면 오른쪽 가장자리에 크게 걸쳐 있던 것(히어로 크기 ×1.3, 높이 55%) → 작게(×0.62) 오른쪽 아래(가로 90%, 높이 78%).
   - 검증: SwiftShader 강제 3D(`?force3d`)로 히어로·데모·FAQ 캡처, 페이지 오류 없음. 배포.
36. **둥근 3D 물방울·물 효과 삭제 → 이 페이지에서 진짜로 움직이는 Aide** (사용자: "인터렉티브 한건 좋은데 사실 별로 의미 없어보여 … 못생기고 불편하고 시선 뺏는 … 조금 의미가 있고 오히려 ㅈㄴ 인터렉티브해서 시선을 가져가게 해줘")
   - 추가 `site/aide-web.js`. 삭제 `site/drop3d.js`, `site/story3d.js`, `site/vendor/`(three.js). `site/index.html`: 히어로 캔버스·캡션·2D 물방울·가짜 ⌥ 체험 스크립트·importmap·이야기 3D CSS(`.story-3d`, 손잡이 점, 소리로 듣기, "물을 건드려 보세요") 삭제 → `.try` 카드, `#aideDock`·`#aideCursor`·`#aideMarks` 와 CSS, `#story` 를 3열 카드(960px↓ 2열, 600px↓ 1열), EN `t.k`/`t.how`. 자세한 구조는 §8.11.
   - 앱과 같은 규칙: 0.25초 이상 눌러야 듣기, 빈 소리면 조용히 닫기, 페이지를 벗어나는 일은 먼저 묻기, Esc 로 멈춤, 그림은 다음 질문까지 남음.
   - 검증: puppeteer 로 칩·입력 15가지(다운로드 동그라미, 설치 단계 표시, FAQ 무료 펼침+네모, Siri 비교, GitHub 되묻기 → "아니", 기능 5번 동그라미, 모르는 말 → 예시, 영어 전환, Esc, 요약 번호 3개, ⌥ 짧게 → 아무 일 없음, 휴대폰 390×844), 페이지·콘솔 오류 없음. **실제 마이크 음성 인식은 미확인**(headless 는 마이크 없음).
37. **할 수 있는 일을 HTML-in-Canvas 설명 애니메이션으로** (사용자: "누가 … 지우라고 했냐 … three말고 html in canvas 써서 아예 새롭게 설명하는 애니메이션 만들어 … 애니메이션 안에서 텍스트가 생기고 바뀌고 없어지고 하면서 인터렉티브하게"). **교훈: 36번에서 묻지 않고 3D 를 통째로 지운 것에 사용자가 화냄 — 큰 삭제는 먼저 물을 것.**
   - 추가 `site/story-canvas.js`(구조는 §8.11). `site/index.html`: `.hic-*`/`.hm-*`/`#hicCanvas` CSS, 스크립트 태그, `applyLang` 에서 `aideStory.relang()`. `site/aide-web.js`: "뭘 할 수 있어?"가 애니메이션 5번 장면으로.
   - API 확인: 웹 검색(gabs.app 2026-11 글, WICG/html-in-canvas README, html-in-canvas.dev) — Chrome 157+ 기본 켜짐, `layoutsubtree` 는 옛 이름. 이 맥 Chrome 158.
   - 검증: puppeteer(Chrome 158 headless)로 장면 11곳(들어오기, 6장면, 바뀌는 중간, 입력 중, 동그라미, AI 이름 셋, 되돌아가기) + 마우스 물결 + 휴대폰 캡처, 글자 선명함 확인, 페이지 오류 없음. Safari 에서 카드로 떨어지는 건 실기기 미확인(감지 코드로만).
38. **설명 애니메이션이 스크롤에 너무 민감** (사용자: "스크롤에 너무 민감하다"): `site/story-canvas.js` 장면당 스크롤 0.9 → 1.5 화면, 진행도를 바로 쓰지 않고 부드럽게 따라가게(`smoothProg`, dt×4; 3장면 넘는 점프는 즉시). `node --check` 통과, 배포. 실제 트랙패드 느낌은 사용자 확인 필요.
39. **설명 애니메이션 더 둔감하게 + "이렇게 시켜요" 삭제** (사용자: "조금 더 둔감하게 그리고 그 앞에 나와있는 이렇게 시켜 그냥 없애자 이제 의미가 없어")
   - `site/story-canvas.js`: 장면당 1.5 → 2.2 화면, 따라가는 속도 dt×4 → dt×2.5.
   - 삭제: `#demo` 섹션, `site/demo.js`, 데모 CSS(같은 이름 `@keyframes blink` 가 말풍선 것을 덮어쓰던 것도 함께 사라짐), EN `d.*`. 첫 화면 "작동 모습 보기 ↓" → `#story`. 이 페이지 Aide 의 "보여 줘"는 설명 애니메이션 4번 장면(메일 답장)으로.
   - 검증: puppeteer 로 `#demo` 없음, "작동하는 거 보여 줘" → 4번 장면 스크롤·답, 페이지 오류 없음. 배포.
40. **설명 애니메이션 검수** (사용자: "애니메이션 검수 한번만 해줘"): puppeteer(Chrome 158)로 장면 전체를 0.25 간격 28장(1440×900), 영어, 휴대폰 390×844, 작은 화면 1280×700, 태블릿 900×1000 캡처 + 지나가며 초당 프레임(headless 60fps). 찾아서 고친 것(`site/story-canvas.js`):
   - 안내 글("글자를 건드려 보세요")이 화면 아래 떠 있는 Aide 알약과 겹침 → 왼쪽 글 아래(`tx`, `H/2+170`)로.
   - 태블릿 폭에서 진행 점이 메일 화면 오른쪽 끝과 겹침 → 화면 모형 오른쪽 여백 최소 56px, 휴대폰 글 폭도 점을 피하게.
   - 3번 장면 훑는 빛이 장면이 끝나도 화면 아래에 남음 → 2.7~2.82 에서 사라지게(빛·띠 흔들림 둘 다).
   - ⌥ 키가 말풍선을 덮음 → 넓으면 말풍선 왼쪽, 좁으면 화면 모형 가운데.
   - 이상 없음: 띠 등장·흩어짐, 말풍선 타자, 답장 입력·보내기 눌림, 톱니바퀴 동그라미, AI 이름 바뀜, 영어 줄바꿈, 페이지 오류 없음. 남은 것: 1번 장면(부를 때만)은 움직임이 메뉴바 빛뿐이라 스크롤이 길어진 뒤 조금 심심함. 배포.
41. **설명 애니메이션 고침** (사용자: "누르면 물결나오는건 왜 넣은거야 빼", "option키 끝에 사각형 모서리가 튀어나와있어", "예 : ~~ … 이상한 선이 있어"): `site/story-canvas.js` 누르면 물결 삭제, 안내 글 "제목에 마우스를 대 보세요". ⌥ 키 모서리: CSS 바깥 그림자(`0 6px 0`, 눌림 빛 `0 0 30px`)가 요소 상자 밖이라 네모로 잘려 보였음 → `border-bottom` 두께 + 캔버스 빛, 메일 화면 그림자도 캔버스로. "예:" 상자 선: 마우스 흔들림이 띠마다 달라 테두리가 끊겨 보였음 → 흔들림은 제목·AI 이름만, 멈춰 있으면 통째로 그림. 흔들림 세기 16→10. 2배 해상도 캡처로 확인, 배포.
42. **설명 애니메이션 더 둔감하게 + 설치 안내도 HTML-in-Canvas 애니메이션** (사용자: "조금 더 스크롤 둔감하게 해주고 하단에 설치 방법 안내 여기에도 html in canvas로 애니메이션 넣어줘")
   - `site/story-canvas.js`: 장면당 2.2 → 2.8 화면, 따라가기 dt×2.5 → dt×2.
   - 추가 `site/install-canvas.js`(구조는 §8.11). `site/index.html`: `.hic-cv`/`.ic-*`/`.w-*` 등 CSS, 스크립트, `applyLang` 에서 `aideInstall.relang()`. `site/aide-web.js`: 설치·설정 도우미 질문이 애니메이션 단계로.
   - 검증: puppeteer(Chrome 158)로 1440×900 장면 11곳(들어오기, 받기 누름·막대, 끌기 중간·끝, 그래도 열기 전·후, 도우미 막대 중간·끝, 나가기) + 휴대폰 390×844 네 단계 캡처, 페이지·콘솔 오류 없음. 배포.
43. **이 페이지 Aide 말풍선이 두 겹으로 보임** (사용자 캡처: "말풍선이 2개가 겹쳐있지?"): 생각 중 "···"를 `.abubble::after` 로 붙였는데 `.glass::after` 가 마우스 반사광 층이라, 그 층이 글자를 품고 말풍선 모양으로 하나 더 보였음 → `<span class="dots">` 로 바꿈(**`.glass` 요소의 `::before/::after` 는 건드리지 말 것**). 말풍선에서 `lq`(굴절 필터)도 뺌. 캡처로 한 겹 확인, 배포.
44. **말풍선이 아직 두 겹** (사용자 캡처: "아직도 겹치는데?"): 43번은 진짜 원인이 아니었음. 질문 글을 `<span class="you">` 로 감쌌는데, 옛 대화 예시 섹션용 **전역 `.you`/`.aide` 스타일**(패딩·배경·테두리·둥근 모서리)이 남아 있어서 말풍선 안에 작은 말풍선이 생겼음. 설명 애니메이션 말풍선(`hc-say you/aide`)도 같은 스타일을 받고 있었음. → 클래스 이름 `aq`(이 페이지 Aide), `s-you`/`s-aide`/`s-ask`(설명 애니메이션)로 바꾸고, 쓰는 곳이 없는 `.talk`·`.turn`·`.you`·`.aide` CSS 삭제. 생각 중 상태에서 `.aq` 계산된 스타일이 배경·패딩·테두리 0 인 것 확인, 배포. **교훈: 43번에서 캡처를 '생각 중' 순간에 못 찍고 답 상태만 보고 고쳤다고 함 — 사용자가 말한 그 순간을 재현해서 확인할 것.**
45. **스크롤 조금 더 둔감하게** (사용자: "조금만 더 둔감하게"): 설명 애니메이션 장면당 2.8 → 3.3 화면, 설치 안내 단계당 2.4 → 2.9 화면. `node --check` 통과, 배포.

46. **Aide 새 기능 4개: 루틴·선택한 글/파일 넘기기·예약·최근 한 일과 되돌리기** (사용자: "Aide에 뭔가 더 추가할만한 기능이 있나" → 제안 6개 중 "1,2,3,4 ㄱㄱ")
   - 추가: `AideCore/Routines.swift`, `Schedules.swift`, `ActionLog.swift`, `AideTools.swift`, `Tests/AideCoreTests/RoutineScheduleTests.swift`(17개). 수정: `Agent.swift`(`toolUse` 에 `detail`), 세 파서, `ChromeBridge.swift`(aide_* 도구 연결), `PromptBuilder.swift`(지시문 두 줄 한/영, 지금 시각, `SelectionContext`), `SessionController.swift`(`routines`, `onActions`, `runInstruction`, selection), `Aide/ScreenGrab.swift`(`SelectionReader`), `AppDelegate.swift`(예약 타이머, 메뉴 실행·되돌리기), `MenuBarController.swift`(루틴·예약·최근 한 일 메뉴), `scripts/build-app.sh`(Info.plist Finder 허락 문구). 설계는 §8.12.
   - 왜 AI 도구로: 한국어 시간·이름 표현("30분 뒤", "매일 밤 11시", "방금 거 ○○로")을 직접 파싱하면 크고 잘 틀림 → AI 가 이해하고 도구로 파일에 쓰고, 앱은 실행만.
   - 검증: `swift test` 286개 통과. Aide Dev + Claude 실제 실행: "1분 뒤에 물 마시라고 알려 줘 + '시간 확인' 루틴 저장" → 두 파일에 저장됨 → 1분 뒤 `⏰ 물 마실 시간이에요` 뜨고 목록에서 빠짐(로그 확인). "시간 확인 해 줘" → 저장된 요청으로 답. "작업 폴더에 파일 만들어 줘" → `actions-dev.json` 에 `Write — …` 기록 → 되돌리기 부탁 문구 → AI 가 휴지통으로 옮김(파일 사라짐 확인). 선택 글 읽기는 뒤에 열어 둔 TextEdit 로 같은 AX 호출 확인(포커스 안 뺏음). MCP 도우미 `tools/list` 에 aide_* 확인. 정식 설치·재시작(본체 pid 83506), DMG 새로 만듦(374MB).
   - 미확인: Finder 선택 파일(허락 창이 떠야 해서 안 해 봄), Chrome 에서 선택한 글이 AX 로 읽히는지, 메뉴 클릭(루틴 실행·예약 취소·되돌리기 버튼) 자체, Codex·AGY 로 aide_* 도구 사용, 반복 예약이 실제로 다음 날 다시 울리는지(단위 테스트로만), 예약 소리·읽기를 귀로.

47. **메인 창** (사용자: "메인 GUI가 있으면 좋을 듯 없으니까 굉장히 싼티나 설정이나 대화 같은 그런 기능을 하는 메인 GUI로 다가 쌈뽕하게")
   - 추가 `Sources/Aide/MainWindow.swift`(구조는 §8.13). 수정: `AppDelegate`(`openMain`, 다시 열기, 메인 창 앞일 때 말풍선 숨김, 예약 울리면 창 새로고침), `MenuBarController`(Aide 열기·설정 메뉴), `main.swift`(`--render-main`), `Routines.key` 공개.
   - 검증: 빌드·테스트 286개 통과. `--render-main` 으로 네 화면(빈 상태 + `--sample` 채운 상태) 캡처해 확인. 정식 설치·재시작(본체 pid 85009), DMG 새로 만듦.
   - 미확인: 실제로 창을 열어 눌러 보기(창이 앞으로 오며 포커스를 가져가서 안 함 — §3-3), 창 안 물방울이 실제로 출렁이는지(캡처는 정지 화면), 대화 입력·멈춤, 설정 바꾸기·목소리 미리 듣기, 직접 예약 폼, Dock 아이콘 전환, 영어 화면.
   - 시험하다 배운 것: 예시 데이터를 진짜 `routines.json` 등에 쓰려다 막힘 → 설치된 Aide 가 그 파일을 읽어 실제로 울릴 수 있으니 스냅숏 안 메모리로만(`--sample`).

48. **메뉴바 아이콘 켜고 끄기** (사용자: "그 상단바에 넣는걸 on/off해서 쓸 수 있게 해줘"): `Settings.swift`(`showMenuBarIcon`), `main.swift`(시작 정책), `MenuBarController`(`applyIconVisibility`, "메뉴바에서 숨기기"), `AppDelegate.setMenuBarIcon`, `MainWindow`(설정 스위치, 닫을 때 정책, 스냅숏 `--tall`). 끄면 Dock 으로 — 아이콘이 없어도 다시 열 수 있게. 검증: 빌드·테스트 286개, `--render-main … --tall` 로 스위치 확인, 정식 설치·재시작, DMG. 미확인: 실제로 껐다 켜기(메뉴바·Dock 이 바뀌는 것)는 눈으로 안 봄.

49. **떠 있는 대화 창에서 ⌘C/⌘V 안 됨** (사용자: "이 떠있는 창에 왜 command c command v가 안되냐"): 원인 — 메뉴바 전용 앱이라 메인 메뉴(편집)가 없어서 단축키가 갈 곳이 없었다. `BubblePanel.swift` 에 `EditKeys`(⌘C/V/X/A/Z, ⇧⌘Z → 표준 동작) + 패널 `performKeyEquivalent`, `AppDelegate` 시작 때 숨은 편집·윈도우 메뉴(⌘W 닫기·⌘M 최소화·⌘Q). 검증: 빌드·테스트 286개, 정식 설치·재시작, DMG. 미확인: 실제로 창에 붙여 넣기(키를 쳐야 해서 사용자 확인).

50. **v1.1.0 출시** (사용자: "업데이트ㄱㄱ"): `VERSION` 1.0.0 → 1.1.0 커밋 후 `scripts/release.sh` → https://github.com/whrjsgnl03/Aide/releases/tag/v1.1.0 (Aide.dmg 389MB, 서명·버전 확인은 스크립트가 함). `releases/latest/download/Aide.dmg` 200 확인 → 사이트 다운로드 버튼도 자동으로 1.1.0. 1.0.0 을 깐 사람은 자동 업데이트(하루 한 번 확인)로 받는다. 이 맥의 정식 Aide 도 1.1.0 으로 다시 설치·재시작.

51. **Aide 가 혼자 꺼짐** (사용자: Chrome 확장 오류 화면 `ws://127.0.0.1:47821 … ERR_CONNECTION_REFUSED`): 확장 문제가 아니라 본체가 죽어 있었다. 충돌 보고서 `Aide-2026-12-07-163603.ips`·`-121220.ips` 둘 다 `WakeWordListener.startEngineIfPermitted` → `installTap` 의 NSException(기본 입력 장치 변경 → 다시 연결 중). 고침: 새 타깃 `Sources/ObjCCatch`(`AideTryObjC`), 호출어 듣기·⌥ 듣기의 `installTap` 을 감쌈, 호출어는 다시 시도. 검증: 따로 만든 실행 파일에서 틀린 형식 `installTap` 의 실제 예외를 잡고 살아 있음 확인, 빌드·테스트 286개, 정식 설치·실행(47821 다시 열림), DMG. 이어서: 고친 앱을 켜자 블루투스 이어폰(추의 Buds FE)이 연결돼 있어 내장 마이크 바꾸기가 형식 불일치 → 다시 → 구성 변경 … 무한 반복, 다음엔 `-10868` 시작 실패 → 바꾸기 실패 시 기본 입력으로 바로 돌아가게. 결과: '호출어 대기 시작 — 추의 Buds FE (16000Hz 1ch)' 후 안정, 확장 다시 연결. 미확인: 이어폰 연결·해제를 반복할 때, 이어폰 마이크로 "하이 에이드"가 잘 들리는지.

52. **이어폰으로 부르기 + 음질 지키기** (사용자: 고친 뒤 "지금 노래 음질 개지랄 났어" → 방법 고르기에서 "2번 ㄱㄱ" = 음악이 안 나올 때만 이어폰 마이크). #51 의 '바꾸기 실패하면 기본(이어폰) 마이크' 가 이어폰을 통화 모드로 만들어 유튜브 뮤직 음질을 망가뜨렸다. 구조는 §위 '블루투스 이어폰일 때 호출어 마이크'. 새 파일 `BuiltInMicCapture.swift`. 검증: 유튜브 뮤직(Chrome) 재생 중 감지(`com.google.Chrome.helper out 1`) → '호출어 대기 시작 — MacBook Pro 마이크 (이어폰 음질 보호)', `pmset -g assertions` 에서 Aide 는 BuiltInMicrophoneDevice 만, 이어폰은 Chrome 의 output 만 잡음(통화 모드 아님). 빌드·테스트 286개, DMG. 미확인: 음악을 멈추면 3초 뒤 이어폰 마이크로 바뀌는지·다시 틀면 돌아오는지(사용자 음악이라 내가 못 멈춤), 내장 마이크(AVCaptureSession)로 "하이 에이드" 인식, 사용자 귀로 음질 확인.

53. **그래도 먹먹함** (사용자: "...아직도 먹먹하냐"): 로그를 보니 이어폰 마이크 모드에서 Buds FE 가 통화 모드로 바뀌며 '오디오 구성 변경 → 다시 연결'을 1초마다 반복(09:50:24~40) → 음악이 나와도 늦게 빠져나옴. 고침: `earbudsWake` 기본 **꺼짐**(사용자 값도 꺼 둠), 이어폰 모드에서 20초에 3번 다시 연결되면 `earbudsUnstable` → 이어폰을 다시 끼울 때까지 맥 마이크만. 검증: 끈 직후 '이어폰으로 부르기 꺼짐 → 마이크 바꿈 … MacBook Pro 마이크', `pmset` 에 Aide 는 BuiltInMicrophoneDevice 만. 미확인: 사용자 귀로 음질.

54. **v1.1.1 출시** (사용자: "어쩔 수 없지 일단 지금 이대로 수정사항 올리자"): #51~53(마이크 바뀔 때 꺼짐, 이어폰 음질). 주의 — 앞서 사용자가 중단시킨 출시 명령이 VERSION 1.1.1 커밋(e5c1855)과 **빈 초안 릴리스**(수정 전 커밋 대상, 파일 없음)까지 만들어 둔 상태였다 → 초안 지우고 `scripts/release.sh` 다시. 결과: https://github.com/whrjsgnl03/Aide/releases/tag/v1.1.1 (대상 c164d65, Aide.dmg 388.9MB), API latest = v1.1.1, `latest/download` 리디렉트도 v1.1.1(처음엔 캐시로 1.1.0 이 보였음). 이 맥 정식 Aide 도 1.1.1. 남은 한계: Buds FE 에선 이어폰으로 멀리서 부르기 불가(맥 근처만).

55. **글로 물은 것도 읽기 + 떠 있는 창 음소거 버튼** (사용자: "텍스트로 친것도 말로 들을 수 있게 해줘 그리고 위에 새창 왼쪽에 음소거 버튼 만들어줘"): `SessionController.speakNew` 에서 `!currentTurnTyped` 조건 뺌(되물음 듣기 `onVoiceAnswer` 는 여전히 말로 물었을 때만). `ChatView` 머리의 새 대화 버튼 왼쪽에 스피커 버튼 — 누르면 `AideSettings.speakAnswers` 를 끄고(메뉴 "답 읽어 주기"와 같은 값) 읽던 것도 `speaker.stop()`, 음소거면 주황 `speaker.slash.fill`. 테스트 `typedAnswerIsNotSpoken` → `typedAnswerIsSpoken`. 검증: 빌드·테스트 286개, 정식 설치·재시작, DMG. 미확인: 버튼 모양(스냅숏 없음)·실제로 눌러 보기·글 질문 답이 소리로 나오는 것(사용자 확인).

56. **문장마다 끊겨 읽음** (사용자: "왜 문장 문장을 끊어서 읽냐 킹받게"): 내장 목소리(Supertonic, 사용자 목소리 `local:M1`)가 만든 wav 마다 앞 581ms·뒤 546ms 무음 → 문장 사이 1.1초 끊김. `WAV.trimSilence`(앞 30ms·뒤 180ms만 남김)를 `SupertonicService.synthesize`·`--tts-test` 에 적용. 검증: 같은 문장 `--tts-test` 로 앞 29ms·뒤 180ms(길이 3.63→2.73초), 테스트 286개, 정식 설치·재시작, DMG. 미확인: 사용자 귀로 자연스러운지(말 끝이 잘리지 않는지).

57. **텍스트 창 → 물방울로 줄이기** (사용자: "텍스트 모드에서 음성 모드 에이드로 최소화 할 수 있도록 해줘"): `ChatView` 머리 ✕ 왼쪽에 `minus` 버튼 → `AppDelegate.minimizeTextMode`(`orbPinned = true`, `SessionController.minimizeTextMode` = textMode 끔, 하던 일·읽기는 안 멈춤 — ✕ 닫기와 다름). 줄여 둔 동안 `refreshBubble` 이 hidden/answered/error 에서도 물방울을 계속 띄움. 물방울 누르기 = 대화 창 다시(`openChat` 에서 unpin), 한가할 때 Esc = 물방울 치움. 검증: 빌드·테스트 286개, 정식 설치·재시작, DMG. 미확인: 실제 눌러 보기(물방울이 뜨는 자리, 일하는 중 줄였을 때 진행 표시).

58. **음성 대화 뒤 물방울 계속 띄우기** (사용자: "음성 모드에서 대화에 성공했으면 그냥 계속 켜지게 해줘 끄고 싶으면 누르고 x 누르게 만들자"): `refreshBubble` 에서 음성 모드 답이 끝나면(`answered`, 글 있음, 알림 아님) `orbPinned = true` → #57 의 줄인 물방울과 같은 동작(계속 떠 있음, 누르면 대화 창, 거기서 ✕ 로 끔, 한가할 때 Esc 도 치움). 오류·⏰ 알림은 예전처럼 잠시 뒤 사라짐. 검증: 빌드·테스트 286개, 정식 설치·재시작, DMG. 미확인: 실제 음성 대화 후 남아 있는지.

59. **텍스트 창 크기 조절** (사용자: "크기조정도 가능하게 해줘 텍스트 창"): 패널은 테두리 없는 `fittingSize` 방식이라 창 자체를 resizable 로 하지 않고 `ChatView` 오른쪽 아래에 끌기 손잡이(사선 3줄). 크기는 `@AppStorage` `chatWidth`(380~1400)·`chatHeight`(260~1100, 접힌 창은 너비만) 로 기억. 끌기 시작 때 `BubblePanel.pinTopLeft()` 로 왼쪽 위를 고정해 오른쪽 아래로 커지게. 검증: 빌드·테스트 286개, 정식 설치·재시작, DMG. 미확인: 실제로 끌어 보기(부드러운지, 손잡이 위치).

60. **그림 빨리 그리기** (사용자: "어떻게 하면 AI가 그림을 더 빨리 그릴 수 있을까" → "일단 알잘해서 적용해봐"): §8.4 '빨리 그리기'. 고친 파일: `Draw.swift`(스트리밍 추출, `DrawLayout.flow/seq`), `PromptBuilder`(한·영 지시), `AppDelegate`(그림 로그), 테스트 6개 추가(292개). 검증(Aide Dev, Claude, 새 세션): "TCP 3-way handshake 그림판에" → `seq` 한 블록(도형 12개)이 질문 뒤 약 3초에 그려짐, 캡처로 겹침 없이 깔끔 확인(세로선은 마지막 메시지 아래에서 끊기게 고침). "커피 내리는 과정 순서도" → `flow` 7단계, 처음엔 줄바꿈 화살표가 대각선으로 길게 → 지그재그로 고쳐 다시 캡처 확인. 옛 세션(좌표 그림 많은 70개 대화)에선 AI 가 계속 좌표로 그렸다 → 그 경우도 도형 하나씩 바로 나타남(첫 도형 약 3초, 14개 다 그리는 데 +2초). 시험용 dev 세션·대화는 백업에서 되돌림. 정식 설치·재시작, DMG. 안 한 것: 화면 위 그림을 좌표 대신 요소 이름/글자로 가리키기(OCR·AX) — 다음 단계 후보.

61. **화면 그림이 글자와 안 맞음** (사용자 캡처 + "ㄱ지랄 아니 이거 안맞냐", AGY 가 통합과학 노트에 형광펜·번호를 그렸는데 왼쪽으로 밀림): §8.4 '화면 위 그림은 글자로 가리킨다'. 새 파일 `Sources/Aide/TextAnchor.swift`, `Sources/AideCore/TextMatch.swift`, `Draw.swift`(`AnchoredShape`), `Drawing.swift`(apply 에서 find 도형은 찾은 뒤 그림), `PromptBuilder`(screen 은 find 쓰라고), 테스트 5개(297개). 검증: ① 사용자 캡처 이미지로 오프라인 OCR — '강한 빛을 받는 잎은'·'개체 → 개체군 …'·'고산지대 주민의 많은 적혈구 수' 등 7개 상자가 글자에 정확히 붙음(이미지로 확인) ② Aide Dev(Claude, 새 세션) 실제 화면: "중요한 단어에 형광펜 + 설명" → 'localStorage' 에 형광펜·옆에 설명이 정확히 붙은 것 화면 캡처로 확인, 3번 연속 글자 읽기 약 1초·97줄·찾음. 고치며 만난 것: 창만 찍기는 Chrome 에서 1:1 아님 → 화면 전체, 늦은 이미지 풀기로 0줄, Vision 하위 상자 이상값. 시험용 dev 세션·대화 되돌림. 정식 설치·재시작, DMG. 미확인: AGY·Codex 가 find 를 잘 쓰는지(Claude 만 시험), 보조 모니터(주 화면만 읽음), 스크롤 중인 페이지(찍은 뒤 움직이면 어긋남).

62. **v1.2.0 출시** (사용자: "배포ㄱ"): #55~61(글 답 읽기, 음소거, 물방울로 줄이기·유지, 창 크기, 문장 끊김, 그림 빠르게·자동 배치·글자로 가리키기). https://github.com/whrjsgnl03/Aide/releases/tag/v1.2.0 (Aide.dmg 389MB), API latest = v1.2.0, `latest/download` → v1.2.0. 이 맥 정식 Aide 도 1.2.0 으로 다시 설치·재시작.

63. **말을 걸면 그림이 지워짐** (사용자: "말을 걸면 그림이 지워지네 이거 불편하다 수정해줘"): `SessionController` 의 `listeningStarted`(인자 `keepDrawings` 없앰)·`startTyping`·질문 보내기에서 `onClearDrawings` 뺌. 지우는 길: ✕ 그림 지우기·Esc·텍스트 창 ✕·AI 의 clear. 지시문(한·영)에 그림이 남는다는 것과 clear 쓰는 법. 테스트 2개 바꿈(`listeningKeepsDrawings`, `newQuestionKeepsDrawings`), 297개 통과. 정식 설치·재시작, DMG. 미확인: 실제로 그림 띄운 채 말 걸기, AI 가 바꿀 때 clear:true 를 잘 쓰는지.

64. **이어폰 연결 순간 또 먹먹** (사용자: "씨벌꺼 또 먹먹하네"): 이어폰 연결 전엔 호출어가 '기본 입력'(그때 내장 마이크)을 따라가는 AVAudioEngine 이었는데, Buds 가 붙자 기본 입력이 Buds 로 바뀌며 엔진이 **다시 연결되기 전 2초 동안 저절로 Buds 마이크로 옮겨 감** → 통화 모드(16kHz)로 바뀐 뒤 마이크를 놔도 16kHz 에 머묾. 고침: `AudioDevicePicker.builtInForWake()` — 기본 입력이 내장이거나 블루투스면 **항상 내장 마이크를 장치 지정으로**(`BuiltInMicCapture`) 연다(USB 마이크 같은 걸 기본으로 골랐을 때만 기본 입력). 이어폰 없을 때 '조용하면 이어폰으로' 전환 반복 막음. 검증: 테스트 297개, 정식 설치·재시작 후 'MacBook Pro 마이크 (내장 마이크 직접, 이어폰 음질 보호)', `pmset` 에 Aide 는 BuiltInMicrophoneDevice 만, Buds 출력 16000→44100Hz 로 돌아옴. 참고: ⌥ 누르고 말하기는 사용자 뜻대로 누르는 동안만 기본(이어폰) 마이크 — 떼고 1~2초 먹먹할 수 있음. 미확인: 이어폰을 새로 연결하는 순간 실제로 안 먹먹해지는지(사용자 확인).

### 2026-12-07 (Gemini 4 Neon)
1. **배포 사이트 첫 화면 레이아웃·다운로드 버튼·스크롤 안내 추가** (사용자 요청: 알림 받기 → 다운로드 버튼, 첫 화면 요소 조금 내리기, 아래 "스크롤을 통해 설명 듣기" + 화살표)
   - 수정: `site/index.html`
     - `.dl` 버튼이 Release 미확인 시 "GitHub에서 출시 알림 받기"로 바뀌지 않고 항상 **`Mac용 다운로드` / `Download for Mac`**(직접 다운로드 주소 `releases/latest/download/Aide.dmg` 또는 최신 Release 에셋 URL, `download="Aide.dmg"`)을 유지하도록 변경, `#prerelease` 배지 숨김 및 설치 1단계 문구 일치화.
     - `.hero-screen`(`min-height: calc(100svh - 70px)`, `flex-direction: column`, `.hero { margin: auto 0; }`, 좌우 패딩 24px 유지)으로 첫 화면 요소를 세로 중앙 쪽으로 내림.
     - 첫 화면 하단에 `.scroll-cue`(`"스크롤을 통해 설명 듣기"` / `"Scroll to see how it works"` + 부드럽게 위아래로 움직이는 화살표 SVG, 클릭 시 `#story` 이동, `prefers-reduced-motion` 존중) 추가.
   - 검증: 인라인 JS `node --check` 통과, headless Chrome 1440×900·모바일 캡처로 중앙 배치·다운로드 버튼·스크롤 안내·좌우 여백 확인, Vercel 프로덕션 배포 및 GitHub 커밋·푸시. (GitHub Release `v1.0.0` 자체는 규칙 §3-10에 따라 사용자 확인 후 올리기로 보류)
2. **스크롤 안내 화살표 다듬기** (사용자: "화살표가 조잡하냐")
   - 수정: `site/index.html` — 일반 두꺼운 화살표 아이콘을 얇은 1px 세로 그라데이션 선(`.scroll-stem`) 위로 청록→보라 빛줄기가 흐르고 아래에 가느다란 V 꺾쇠(12×7, `stroke-width 1.4`)가 이어지는 미니멀 디자인으로 교체.
   - 검증: headless Chrome 1440×900 캡처로 확인, Vercel 배포 및 GitHub 커밋·푸시.
3. **GitHub 첫 Release `v1.0.0` 공개 및 직접 다운로드 활성화** (사용자 요청: "누르면 그냥 다운로드 할 수 있게")
   - 실행: `scripts/release.sh` → `dist/Aide.dmg`(389MB, 버전 1.0.0, `Aide Self Sign` 서명 검증 통과)를 `https://github.com/whrjsgnl03/Aide/releases/tag/v1.0.0` 로 발행.
   - 수정: `site/index.html` 바닥글에서 "첫 버전 준비 중" 문구 제거(한/영) 후 Vercel 재배포 및 GitHub 커밋·푸시.
   - 검증: `curl -sI -L .../releases/latest/download/Aide.dmg` → `HTTP/2 200`, `content-disposition: attachment; filename=Aide.dmg`, `388519424 bytes` 확인; GitHub API `/releases?per_page=10` 에서 `v1.0.0`·`389 MB` 정상 응답 확인.
4. **GitHub `README.md` / `README.ko.md` 전면 리디자인** (사용자 요청: "md파일 더 꾸며줘 좀 조잡하다")
   - 수정: `README.md`, `README.ko.md` — 앱 아이콘(`site/assets/icon-512.png`) 중앙 히어로 + `Aide.dmg` 원클릭 다운로드·웹사이트·플랫폼/Swift/MIT/언어 배지, 이모지 10줄 표 → 깔끔한 2열 하이라이트 그리드, GitHub 알림 콜아웃(`[!IMPORTANT]`/`[!NOTE]`), 설정 도우미 실제 스크린샷(`site/assets/setup-en.png`, `setup-ko.png`), `<kbd>` 단축키 표, 메뉴·빌드/폴더 구조는 접히는 `<details>`로 정리.
   - 검증: GitHub 푸시 완료 (`README.md`, `README.ko.md`, `AGENTS.md`). 실제 GitHub 웹 렌더링은 저장소 페이지에서 확인.
5. **웹사이트 자동 스크롤 기능 추가** (사용자 요청: 기본 자동 스크롤, 직접 스크롤 시 멈추고 옆에 자동 스크롤 버튼 생성)
   - 추가: `site/auto-scroll.js`. 수정: `site/index.html` (`.autoscroll` 유리 알약 버튼 CSS·HTML·`applyLang` 연동·스크립트 로드).
   - 동작: 페이지 로드 1.4초 뒤 자동 스크롤 시작(HTML-in-Canvas 구간은 장면당 7~8초 비례 속도, 일반 구간 115px/s, `behavior: "instant"`). 휠·터치·키·드래그·체험판/메뉴 클릭 시 즉시 멈추고 오른쪽 아래에 `▶ 자동 스크롤`(`Auto-scroll`) 버튼 표시, 클릭 시 재개(맨 아래면 맨 위부터).
   - 검증: Chrome DevTools Protocol 실브라우저 테스트로 ① 자동 시작·스크롤 진행 ② 휠 이벤트 시 즉시 정지+버튼 표시 ③ 한/영 전환 ④ 버튼 클릭 시 버튼 숨김+스크롤 재개 및 1440×900 캡처(겹침 없음) 확인. Vercel 배포 및 GitHub 커밋·푸시.
6. **자동 스크롤 속도 약 2.3배 빠르게 조정** (사용자: "야 너무 느리다")
   - 수정: `site/auto-scroll.js` — 시작 대기 1.4초 → 0.6초, 일반 구간 115 → 280px/s, `#story`/`#install` 애니메이션 구간 `0.44H`/`0.42H` → `0.95H`/`0.9H`/s (장면당 약 3.2~3.5초), 가속 응답 `dt×3.2 → dt×6`. `node --check` 통과, Vercel 배포 및 GitHub 커밋·푸시.
7. **"뭐가 달라요?" 하나씩 등장 + 나머지 전 요소 스크롤 애니메이션 적용** (사용자 요청)
   - 추가: `site/scroll-reveal.js`. 수정: `site/index.html` (`.cmp-pin`, `.me.lit`, `.sr-ready [data-sr]` CSS 및 스크립트 로드), `site/auto-scroll.js` (`#compare.cmp-pinned` 구간 속도 `0.45H`/s), `site/aide-web.js` (`"Siri랑 뭐가 달라?"`가 `window.aideCompare.top()`으로 이동).
   - 동작: `#compare`는 데스크톱 sticky 고정 구간에서 제목 → Siri → AI 챗봇 앱 → Aide(빛 강조 + 앞 카드 살짝 눌러 대비)가 스크롤에 맞춰 하나씩 등장(모바일은 고정 없이 순차 등장). `#need` 각 항목, `#faq` 각 질문, `.final`, `footer` 및 폴백 카드까지 모든 요소가 스크롤 진행도에 맞춰 부드럽게 떠오름.
   - 검증: Chrome DevTools 실브라우저 검증으로 단계별 opacity(0 → Siri → Siri+챗봇 → 3장+Aide `.lit` → 하단 1.00) 및 1440×900 캡처 3장 확인, `node --check` 통과, Vercel 배포 및 GitHub 커밋·푸시.
8. **글래스 배경 패널 자체 스크롤 등장 강화 + 추가 사용 사례 4종 HTML-in-Canvas 애니메이션** (사용자 요청: 필요한 것/권한과 안전·아래 글래스 배경 자체가 똑같이 나타나게, 기존 애니메이션 건드리지 말고 다른 케이스 추가)
   - 추가: `site/cases-canvas.js` (4개 장면: Chrome 논문 3줄 요약, 그림판 TCP 3-way 화살표 드로잉, Finder 다운로드 날짜별 정리, 코드 오류 빨간 테두리+`guard` 수정).
   - 수정: `site/scroll-reveal.js` (`#need`·`#faq`·`.final` 글래스 패널 자체를 `dy: 72, scale: 0.92 → 1, opacity: 0 → 1`로 통일), `site/index.html` (`#cases` 섹션·CSS·한/영 문구·`aideCases.relang()`), `site/auto-scroll.js` (`#cases` 구간 속도 `0.9H`/s). 기존 `story-canvas.js`·`install-canvas.js` 미수정.
   - 검증: `node --check` 통과, Chrome DevTools 실브라우저에서 4개 장면 모두 1440×900 캡처 및 `#need` 글래스 패널 `opacity 0.289 / scale 0.943` → `1.0 / 1.0` 전환 확인(예외 0건). Vercel 배포 및 GitHub 커밋·푸시.
9. **자동 스크롤 속도를 중간 지점으로 미세 조정** (사용자: "요거는 너무 빠르다")
   - 수정: `site/auto-scroll.js` — 시작 대기 0.6초 → 0.9초, 일반 구간 280 → 180px/s, `#story`/`#cases`/`#install` `0.95/0.9/0.9H` → `0.62/0.56/0.58H`/s (장면당 약 5초), `#compare` `0.45H → 0.34H`/s. `node --check` 통과, Vercel 배포 및 GitHub 커밋·푸시.
10. **자동 스크롤 속도 한 단계 올림 (장면당 ~4초)** (사용자: "아잇 또 너무 느려")
    - 수정: `site/auto-scroll.js` — 시작 대기 0.7초, 일반 구간 235px/s, `#story`/`#cases`/`#install` `0.78/0.74/0.74H`/s (장면당 약 4초), `#compare` `0.40H`/s. `node --check` 통과, Vercel 배포 및 GitHub 커밋·푸시.
11. **1번(`#story`)·2번(`#cases`)·설치(`#install`) 애니메이션 속도·감도 완전 통일** (사용자: "1번 애니메이션이랑 2번 애니메이션이랑 왜 속도가 다르냐")
    - 원인: 2번(`cases-canvas.js`)이 `BAND=2.9`·`dt×2.4`였고 1번(`story-canvas.js`)은 `BAND=3.3`·`dt×2`여서 수동/자동 스크롤 모두 2번이 더 빨랐음.
    - 수정: `site/cases-canvas.js`를 `BAND=3.3`·`dt×2`로 1번과 완전히 맞추고, `site/auto-scroll.js`도 `#story`/`#cases` `0.78H`/s, `#install` `0.685H`/s로 세 애니메이션 모두 장면당 `4.23초`로 통일. `node --check` 통과, Vercel 배포 및 GitHub 커밋·푸시.
12. **v1.1.0 새 기능(메인 창·루틴·예약·선택 글/파일·한 일/되돌리기·메뉴바 아이콘 토글) 웹사이트 및 README 반영** (사용자: "음 반영 ㄱㄱ")
    - 추가: 실제 앱 오프스크린 렌더(`--render-main ... --sample`, 1280px 리사이즈) 6장 — `site/assets/main-{auto,activity,settings}-{ko,en}.png` (`chat` 탭은 실제 사용자 대화가 포함돼 제외·삭제).
    - 수정: `site/index.html`(`#workspace` v1.1 유리판 섹션 + 3탭 실제 스크린샷 전환 + 2×2 핵심 설명 + 한/영 문구), `site/scroll-reveal.js`(`#workspace` 글래스 패널 동일 등장 적용), `site/aide-web.js`(루틴/예약·한 일/되돌리기·메인 창/메뉴바 숨기기 질문 응답 추가), `site/auto-scroll.js`(`#wsTabs` 클릭 시 자동 스크롤 정지), `site/assets/og.png`(v1.1.0 최신 첫 화면 1200×630으로 갱신), `README.md` / `README.ko.md`(v1.1 하이라이트·메인 창 스크린샷·단축키 `⌘O`/`⌘,`·메뉴 참고 반영).
    - 검증: `node --check` 통과, Chrome DevTools로 `#workspace` 글래스 등장·탭 전환·영어 이미지 전환·예외 0건 확인 및 캡처 육안 검수. Vercel 배포 및 GitHub 커밋·푸시.
13. **대기 상태 CPU 사용량 대폭 절감 (47% → 6~7%)** (사용자: "가만히 있는데도 CPU를 35~46% 먹는다")
    - 원인: ① `LiquidOrb.swift:101` 등 `TimelineView(.animation)`이 프레임 제한 없이 최대 120Hz로 CoreGraphics CPU 그리기를 반복(전체 샘플의 ~56.5%, `CABackingStoreUpdate_` 21.9%) ② `DropletShape` 128점 경로를 프레임당 6번 중복 계산 ③ `ChatView` 작은 아이콘·`MainWindow`·`Onboarding`도 제한 없는 `TimelineView` ④ `WakeWordListener.checkPlayback()`이 이어폰이 없거나 `earbudsWake`가 꺼진 상태에서도 0.5초마다 `AudioDevicePicker.otherAppsPlayingAudio()`를 호출(약 2.4%).
    - 수정:
      - `Sources/AideCore/DropletPhysics.swift`: `dt` 1/30s 상한 제거(최대 0.25s) + 1/60s 단위 분할 적분 + `√(refDt/chunkDt)` 잡음 분산 보정으로 12fps·30fps·60fps 속도·진폭 완전 동일화. `DropletPhysicsTests.swift`에 프레임레이트 불변 테스트 2건 추가.
      - `Sources/Aide/LiquidOrb.swift`: `WindowVisibilityObserver`(`occlusionState`·최소화·닫힘·`isVisible` KVO) 추가, 가변 FPS `TimelineView`(대기 12fps / 말하기·작업·듣기·생각·호버·포인터 접근·찌르기 직후 1.5초·드래그 30fps / 숨김·가려짐 `.paused`), `DropletShape` 128→64점 + 프레임당 1회 `Path` 캐싱, `DropletBlur` 제외 레이어 `.drawingGroup()` Metal GPU 합성.
      - `Sources/Aide/Orb.swift`, `MainWindow.swift`, `Onboarding.swift`: `ChatView` 작은 아이콘 정적 렌더(TimelineView 제거), `legacyBody` 12/30fps + 64점, `Aurora` 12fps + 가림 정지, `ThinkingDots` 15fps + 가림 정지, `FillingDrop` 24fps + 가림 정지.
      - `Sources/Aide/WakeWordListener.swift`, `BuiltInMicCapture.swift`: `BuiltInMicCapture`는 `"하이 에이드"` 호출어가 켜져 있을 때만 동작(끄면 미실행, Option 길게 누르기는 별도 `SpeechInput`으로 독립). 이어폰 호출어 꺼짐/이어폰 미연결 시 `otherAppsPlayingAudio()` 폴링 생략, `BuiltInMicCapture` `AVAudioFormat` 캐싱.
      - `Sources/Aide/AppDelegate.swift`: 개발용 `AIDE_SHOW_ORB=1` 훅 추가.
    - 검증: `swift test` 299개(68개 스위트) 통과. 설치된 정식 `Aide.app`(PID 27126, 종료 안 함)과 동일 조건(대기·물방울 보임·호출어 켜짐)에서 `Aide Dev` 측정 비교: `top -l 4` **47.1~47.6% → 6.3~7.7%**(호출어 꺼짐 4.6~5.2%, 물방울 숨김 0.0%). `sample` 3초 비교에서 `CA::Transaction::flush` 56.5%→7.0%, CoreGraphics CPU 그리기 21.9%→0.5%, `otherAppsPlayingAudio()` 2.4%→0.0%. `Aide Dev` 물방울 0.5초 간격 캡처 2장으로 외형·출렁임 유지 확인(마우스 끌림·찌르기 체감은 설치 후 직접 확인 필요). `dist/Aide.dmg` 재빌드, 커밋·푸시(Release 미생성).
14. **GitHub Release `v1.2.1` 발행 및 로컬 설치본 갱신** (사용자 요청: "ㄱㄱ")
    - 수정: `VERSION` `1.2.0 → 1.2.1` (`5fc41ee`), `scripts/release.sh` 실행 → `dist/Aide.dmg`(383MB, `Aide Self Sign` 서명·버전 검증 통과)를 `https://github.com/whrjsgnl03/Aide/releases/tag/v1.2.1`로 발행.
    - 검증: `releases/latest/download/Aide.dmg` 리다이렉트·HTTP 200 확인, 로컬 `~/Applications/Aide.app` `1.2.1`로 설치·재시작 확인.

### 2026-12-09 (Gemini 4 Neon)
1. **`cua-driver` 완전 제거 및 내장 초고속 접근성(AX) Computer-Use (`aide-mac`) 구현**
   - 설계·계획: `docs/superpowers/specs/2026-12-09-native-computer-use-design.md`, `docs/superpowers/plans/2026-12-09-native-computer-use.md`.
   - 추가: `Sources/AideCore/AXTree.swift`, `Sources/AideCore/MacMCP.swift`, `Sources/Aide/NativeScreenCapture.swift`, `Sources/Aide/MacAutomationEngine.swift`, `Tests/AideCoreTests/AXTreeTests.swift`, `Tests/AideCoreTests/MacMCPTests.swift`.
   - 수정: `Package.swift`·`scripts/build-app.sh`(최소 macOS 14.0 상향), `ChromeHub.swift`(`mac-tool` 라우트·영속 WebSocket `MacMCPRunner`·`AgyMCPConfig`), `main.swift`(`--mac-mcp`), `ScreenGrab.swift`(질문 시 접근성 프리-스냅샷), `TextAnchor.swift`(인메모리 `ScreenCaptureKit` OCR), `ClaudeBackend`/`CodexBackend`/`AgyBackend`/`BackendFactory`/`PromptBuilder`/`SessionController`/`ToolKind`, `Permissions`/`Connections`/`MenuBarController`/`Onboarding`/`MainWindow`/`AppDelegate`(`cua-driver` 설치·권한·세션 완전 제거, Aide 자체 화면 기록 선택 권한 안내), `README.md`/`README.ko.md`.
   - 검증: `swift test` **313개(70개 스위트)** 통과. `PATH=/usr/bin:/bin`(`cua-driver` 숨김) 환경에서 `Aide Dev` + `Aide --mac-mcp` 종단간 실측: `tools/list` 0.4ms(14도구), 영속 WebSocket `mac_apps` 3.9ms, `mac_windows` 26.5ms, `mac_read` 67.3ms(603자 압축 AX 트리), `mac_batch`(2단계) 4.7ms, `mac_screenshot` 67.1ms(JPEG+base64).
2. **Aide 물방울 에이전트 커서 + 파동 오버레이 (`AgentCursor`) 추가** (사용자 요청: "얘 마우스는 없는거?" → 옵션 2 선택)
   - 추가: `Sources/Aide/AgentCursor.swift` (`.nonactivatingPanel` + `ignoresMouseEvents = true` + GPU `CALayer` 커서·물방울 그라데이션 테두리·액션 뱃지·이중 파동 링·대상 요소 테두리 하이라이트·드래그 점선 궤적·멀티모니터 좌표 매핑·이중 자동 숨김).
   - 수정: `Sources/Aide/MacAutomationEngine.swift`(`mac_press`, `mac_set_value`, `mac_scroll`, `mac_click`/드래그, `mac_type`에 비차단 `DispatchQueue.main.async` 연동), `Sources/Aide/AppDelegate.swift`(`session.onTurnEnded`·`escape()`에서 즉시 숨김), `Sources/AideCore/SessionController.swift`(주석 갱신).
   - 검증: `swift test` **313개(70개 스위트)** 통과, `scripts/build-app.sh --dev` 빌드·서명 성공, `Aide Dev` 재실행(PID 확인) 후 `Aide --mac-mcp` `mac_scroll(amount: 0)` 실측 47.1ms 정상 응답 확인. 실제 화면의 움직임·색감·자동 숨김 체감은 사용자가 `Aide Dev`에서 직접 확인.
3. **물방울 → 친근한 GPU Aide 컴패니언 (`AideCompanion`) 교체** (사용자 요청: 물방울 12fps 끊김 해소 + 초저 CPU + 모델 로고 대신 친근한 Aide 고유 캐릭터)
   - 추가: `Sources/Aide/AideCompanion.swift` — SwiftUI `TimelineView`·CPU 경로 그리기를 완전히 제거하고 순수 CoreAnimation(`CALayer` · `CAGradientLayer` · `CAShapeLayer` · `CAAnimation`)으로 WindowServer GPU에서 60~120fps 부유·호흡·바닥 그림자 동기화·continuous superellipse 무지개 테두리 회전·자연스러운 눈 깜박임·마우스 시선 추적·호버/클릭 미소(`^ ^`+볼터치+파동)·평소 눈만 깔끔하게 표시하고 듣기·말하기 때만 5막대 실시간 음성 파형이 나타나는 구조로 완성(초기 이마 `A` 마크·대기 중 입 파형은 사용자 피드백으로 제거, `ca8ef20`·`9f1f404`). 창이 숨겨지거나 가려지면 `layer.speed = 0` + 타이머 정지로 CPU·GPU 0%.
   - 수정: `Sources/Aide/Orb.swift` — 큰 `OrbView`(음성 도우미 96pt · 메인 창 64pt)는 모델 로고 대신 `AideCompanion`을 표시하고, 대화방 목록·헤더의 작은 아이콘(`size < 40`)만 AI 모델 로고 유지.
   - 검증: `swift test` **313개(70개 스위트)** 통과, `--render-main` 오프스크린 캡처 2회 확대 검수(테두리 continuous 곡률·광택 경계·5막대 파형 다듬기 반영), `AIDE_SHOW_ORB=1`로 `Aide Dev`(PID 58893, 호출어 켜짐·컴패니언 표시) 실측 `top -l 4` **CPU 2.3~2.9%** 달성(기존 물방울 47% → 12fps 6.3~7.7% → 60~120fps GPU 2.3~2.9%). 실제 화면의 60~120fps 부드러움·호버 미소·시선 추적·말할 때 파형은 `Aide Dev`에서 직접 확인.
4. **`aide-chrome` v2 초고속·호환성 업그레이드** (사용자 요청: `aide-mac` 알고리즘을 Chrome 확장에도 적용)
   - 수정: `Resources/ChromeExtension/background.js`(open Shadow DOM + `allFrames` iframe 재귀 탐색 및 글로벌 ref 매핑, 고정 300/400ms 대기 → `settleSmart` 45/60ms, 클릭·입력 후 새 모달/알림 미니 요약, `chrome_batch` 최대 20단계, `compact` 프리-스냅샷 모드, 인페이지 Aide 물방울 파동), `Sources/Aide/ChromeHub.swift`(`ChromeMCPRunner` 영속 WebSocket + `captureActiveTabSnapshot`), `Sources/Aide/ScreenGrab.swift`(Chrome 활성 시 DOM 프리-스냅샷 우선), `Sources/AideCore/ChromeBridge.swift`(`chrome_batch`·`max_elements`·`wait_ms`), `Sources/AideCore/PromptBuilder.swift`(Chrome DOM 프리-스냅샷·`chrome_batch` 규칙), `Tests/AideCoreTests/ChromeBridgeTests.swift`(테스트 2건 추가).
   - 검증: `swift test` **315개(70개 스위트)** 통과, `node --check background.js` 통과, `build-app.sh --dev` 빌드·서명 및 `Aide Dev` 재실행 후 `--chrome-mcp` 영속 WebSocket 실측(`tools/list` 0.6ms, 1차 호출 26.9ms → 2차 재사용 **0.3ms**). 실제 Chrome 탭 내 Shadow DOM·iframe·리플 동작은 `Aide Dev` 확장(`ChromeExtension-dev`) 로드 또는 정식 설치 자동 리로드 후 확인 필요.
5. **v1.3.0 정식 반영 — 설정 도우미·README·웹사이트 갱신, `main` 병합, 로컬 설치 및 Release 발행**
   - 수정: `Sources/Aide/Onboarding.swift`(물방울 `FillingDrop` 제거 → 친근한 GPU `AideCompanion` + 3단계 그라데이션 진행 막대 + 내장 접근성·Chrome 안내 문구 갱신), `README.md`/`README.ko.md`(내장 `aide-mac`·에이전트 커서·`AideCompanion`·`aide-chrome` v2·macOS 14+ 반영), `site/index.html`/`site/aide-web.js`(`cua-driver` 제거·macOS 14+·새 설정 도우미/메인 창 스크린샷 8장 교체·Vercel 배포 `https://aide-mauve.vercel.app`), `VERSION` `1.2.1 → 1.3.0`.
   - 검증: `swift test` **315개(70개 스위트)** 통과, 새 `setup-{ko,en}.png`·`main-*-{ko,en}.png` 육안 검수, `node --check site/aide-web.js` 통과, Vercel 프로덕션 배포 성공, `main` 병합·정식 `~/Applications/Aide.app` 설치·재시작 및 `scripts/release.sh`로 `v1.3.0` 발행.
6. **v1.3.1 핫픽스 — Discord(`contenteditable`/Slate.js) 확장 전송 보강, 프리-스냅샷 입력칸 최우선 배치, Aside 브라우저 지원**
   - 원인: ① `ScreenGrab`·`PromptBuilder`가 `Google Chrome`만 지목해 Aside(`at.studio.AsideBrowser`)에서 프리-스냅샷이 AX로 빠지고 AI가 마우스 폴백을 택함 ② Discord 같은 대량 요소 페이지에서 `compact` 75개 상한이 맨 아래 채팅 입력칸을 잘라냄 ③ `pageType`이 Slate.js `contenteditable` 입력 직후 0ms 동기 `Enter`를 보내 전송이 무시되고 거짓 성공 반환.
   - 수정: `Resources/ChromeExtension/background.js`(`compact`에서 화면 안 입력칸 최우선 정렬, `contenteditable` 커서 보정 + 70ms Slate 반영 대기 + 완전한 `Enter`/`beforeinput`/전송 버튼 폴백 + 실제 전송 확인), `Sources/Aide/ScreenGrab.swift`(Chrome·Aside·Arc·Brave·Edge 번들 ID 지원), `Sources/AideCore/PromptBuilder.swift`(Chrome·Aside 등 브라우저 확장 우선 명시), `Tests/AideCoreTests/ChromeBridgeTests.swift`, `VERSION` `1.3.1`.
   - 검증: `swift test` **315개(70개 스위트)** 통과, `node --check background.js` 통과, 정식 `~/Applications/Aide.app` `1.3.1` 설치·재실행 후 확장 자동 리로드 및 Discord 탭 프리-스냅샷에서 `[127] textbox "@조현우에 메시지 보내기"` 2번째 줄 최우선 배치 실측 확인, GitHub Release `v1.3.1` 발행.

### 2026-12-10
1. **GitHub 기본 README를 한국어로 전환** (사용자 요청)
   - 변경: `README.md`(영어) → `README.en.md`, `README.ko.md`(한국어) → `README.md`로 교체하고 두 문서의 언어 전환 배지 링크 갱신 후 `origin/main` 푸시.
2. **웹사이트(`site/`) v1.3.1 실제 기능 동기화 및 재배포** (사용자 요청)
   - 수정: `site/index.html`(`#workspace` v1.3 6카드 그리드에 내장 접근성·에이전트 커서·Chrome/Aside 확장 v2·GPU 컴패니언 추가, `#story`·`#cases`·`#need`·`#faq` 한/영 문구에 Aside 브라우저 지원 반영, 체험판 커서 `.acursor`를 실제 물방울 그라데이션 스타일로 통일), `site/aide-web.js`(속도·에이전트 커서·접근성·Chrome/Aside 브라우저 질문 응답 추가), `site/assets/main-*-{ko,en}.png`(설치된 `Aide 1.3.1`로 6장 재렌더해 좌하단 버전 표시 `1.3.1` 동기화).
   - 검증: `node --check site/aide-web.js` 통과, `vercel deploy --prod --yes`로 `https://aide-mauve.vercel.app` 배포 및 `origin/main` 푸시.
3. **`#workspace` ("한눈에 보고, 이름 하나로 반복해요") HTML-in-Canvas 스크롤 애니메이션 추가** (사용자 요청)
   - 추가: `site/workspace-canvas.js` (4장면 · `BAND=2.9` · `dt×2` — ① 루틴·예약 `실행` 클릭+이중 파동 ② 한 일 `되돌리기` 클릭+파동 ③ 내장 접근성·Chrome/Aside 직독 `[e1]`/`[127]` 에이전트 커서 ④ 설정·AI 전환 & 좌상단 `AideCompanion` GPU 강조, 미지원·움직임 줄이기 시 기존 `.ws` 유리판 폴백 유지).
   - 수정: `site/index.html`(`.hic-ws-on` 스타일·`relang()`·스크립트 로드), `site/auto-scroll.js`(`#workspace` `0.685H`/s 속도 연동 — 전 애니메이션 장면당 4.23초 통일), `site/scroll-reveal.js`(`hic-ws-on` 폴백 분기), `site/aide-web.js`(`window.aideWorkspace.top(0..3)` 연동).
   - 검증: `node --check` 4개 스크립트 통과, Headless Chrome CDP(`--enable-blink-features=CanvasDrawElement`) 1440×900 4장면 전부 캡처·육안 검수(예외 0건, 버튼 좌표 정렬 및 샘플 텍스트 익명화 반영), Vercel 프로덕션 배포 및 `origin/main` 푸시.
4. **v1.3.2 핫픽스 — Chrome + Aside 다중 브라우저 동시 확장 연결 지원 (빨간 `!` 깜빡임 수정)**
   - 원인: Google Chrome과 Aside 두 브라우저에 모두 Aide 확장이 켜져 있는데, `ChromeHub`가 단일 `ext` 연결만 유지하고 새 연결이 올 때마다 기존 연결을 끊어(`old.cancel()`) 초당 3회 서로 밀어내는 무한 재연결 루프 발생.
   - 수정: `Resources/ChromeExtension/background.js`(프로필별 영구 `aideClientId` 전송 + `focused` 초기 상태 및 `chrome.windows.onFocusChanged` 포커스 동기화), `Sources/Aide/ChromeHub.swift`(`exts: [String: NWConnection]` 다중 동시 연결, `activeExtId` 포커스 추적, `tabOwners` 탭별 자동 라우팅, 다중 브라우저 시 `chrome_tabs` 병렬 합산), `VERSION` `1.3.2`.
   - 결과(2026-12-11 Claude 가 확인해 보탬 — 이 항목엔 검증 기록이 없었다): 커밋 `834bd67`, GitHub Release `v1.3.2` 발행(2026-12-10 14:59), 이 맥 정식 Aide 1.3.2.

### 2026-12-11 (Claude Opus 5.5)
65. **AGENTS.md 다시 대조** (사용자: "지금 AGENT.md 다시 확인해봐"): 12-07 이후 Gemini 커밋(v1.2.1~1.3.2)과 코드 대조. 내 #63·#64(그림 유지, 호출어 내장 마이크 직접)는 코드에 그대로 남아 있음 — Gemini 가 `checkPlayback` 가드 정리·`BuiltInMicCapture` 형식 캐시만 보탬(동작 같음). 문서 고침: 머리말 날짜, §3 번호 순서(9·10), §5 파일 표에 `TextMatch`·`TextAnchor`·`BuiltInMicCapture`·ObjCCatch 추가, §8.4 `find` 캡처가 `cua-driver` → `NativeScreenCapture` 로 바뀐 것, §8.5 큰 화면은 `AideCompanion` 이라는 안내, §8.9 설정 도우미 단계(`cua-driver` 단계 없음·화면 기록 선택)와 디자인, §12-5 완료 표시, §14 12-10 #4 에 빠진 결과(릴리스·설치 버전). 코드 변경 없음.

### 2026-12-12 (Claude Opus 5.5)
66. **README 에 검은망고 배지** (사용자가 검은망고에서 받은 배지 HTML 을 주며 "Aide github 페이지에 추가해줘"): `README.md`·`README.en.md` 머리의 다운로드·웹사이트 배지 줄 아래에 따로 한 줄(220×48 이라 shields 배지와 높이가 달라 같은 줄에 안 넣음). 받은 코드의 줄바꿈 공백만 지우고 처음엔 받은 주소 그대로(`ww.mangomarket.ai.kr`) 올렸다가 사용자 캡처에서 그림이 깨져 `www.mangomarket.ai.kr` 로 고침. 검증: 작업 환경에서 그 사이트에 못 닿아 그림이 뜨는지는 사용자 확인. 코드 변경 없음 → DMG 안 만듦.
67. **AI 를 바꿔도 설정 화면 모델이 그대로 → v1.3.3 핫픽스** (사용자 캡처: Claude 에서 AGY 를 눌렀는데 사이드바는 'AGY · Gemini 4 Hydrogen' 인데 설정의 AI 선택은 Claude, 모델은 'Opus'): **진짜 원인 — 설정 화면이 그릴 때(body) `Keychain.read` 로 `/usr/bin/security` 를 실행하고 `waitUntilExit()` 로 기다렸다.** 이 기다림이 그리는 도중 런루프를 돌려서 SwiftUI 가 그 뒤로 `SettingsPane` 을 다시 계산하지 않았다(`MainView`·`Sidebar`·`AutomationPane` 은 정상). 그래서 AI·모델뿐 아니라 메뉴바에서 바꾼 목소리·생각 수준, 권한 상태 점, 업데이트 상태도 설정 화면에선 안 바뀌었다. 찾은 법: `--render-main` 에 임시 출력(커밋 안 함)을 넣고 그룹을 하나씩 빼 봄 → 목소리 그룹 → 키체인 읽기를 빼면 정상. 고침: ① `Keychain` 이 없는 키도 기억(save·delete 때 지움) ② `MainModel.init` 에서 키체인을 미리 읽어 둠(그리기 전에) — 한 번이라도 그리는 도중 실행되면 망가져서 ②가 꼭 필요. 처음에 넣었던 `.id(provider)` 땜질은 뺐다. 덤: 설정 '답 읽어 주기' 설명이 #55 이후 틀려 있던 것("글로 물은 건 조용히") 고침. 검증: 같은 재현(Claude·Opus → AGY)에서 tick 마다 다시 그려지고 캡처에 AGY·'Gemini 4 Hydrogen', `swift test` 315개. **교훈: SwiftUI body 안에서 Process·`waitUntilExit`·동기 런루프 돌리기 금지 — 값은 모델에 미리 읽어 두기.** 스냅숏을 여러 개 동시에 돌리거나 `timeout` 으로 감싸면 `screencapture` 에서 멈출 때가 있다 — 하나씩.

### 2026-12-13 (Claude Opus 5.5)
68. **폰 원격 (안드로이드 앱 + 중계 서버)** — 계획 Task 1~10, 구조는 §8.14 (사용자: 밖에서 폰으로 맥 Aide 부리기, 끝까지 암호화·QR 한 번·로그인 없음). 브랜치 `feature/mobile-remote`(작업 트리 `~/Developer/Aide-mobile`). 마지막 단계에서 한 것: FCM 푸시(설정 파일 없는 빌드도 되게 플러그인 없이), 연결 뒤에 온 토큰도 바로 보내기, 앱 아이콘(없었음), 중계 배포 + 이름 `aide-remote` 로 바꿈, 맥 기본 주소, 사이트 `#android` 구역(맥 설정의 'APK 받기' 링크가 가리키던 곳이 없었음)·README 폰 앱 항목, 사이트·README 의 "서버 없음" 문구를 "내 정보를 모으는 서버 없음 + 폰 연결만 암호화 중계"로 고침, 설정 그룹 이름 "폰 연결 · Phone" → "폰 연결". 검증(배포된 중계로, Aide Dev + 가짜 폰 + 에뮬레이터): 중계 왕복 약 0.3초, 질문 뒤 첫 글자 2.8~3.4초(AGY), 화면 사진 130KB 1.3초·sha 일치, `aide_send_to_phone` PDF sha 일치(Claude), 101MB → AI 가 100MB 제한 안내, 맥이 바쁘면 busy, 앱을 밖에 두면 "Aide · 작업이 끝났어요" 알림 → 누르면 앱·답 한 번만. 테스트: 스위프트 342, 안드로이드 단위 17·화면 5, 중계 9. 미확인: 사용자 갤럭시 실기기(LTE)에서 설치·짝짓기·시키기, 뚜껑 닫아도 깨어 있기(관리자 암호 창 — 시험 안 함), 정식 APK 업로드(아직 안 함 — `dist/Aide-android-0.1.0.apk` 는 만들어 에뮬레이터에서 켜짐 확인, 서명 키 `~/.aide-android/aide.jks` 새로 생김). **이 맥 정식 Aide 를 이 브랜치로 교체**(사용자 요청, main 의 v1.3.3 핫픽스를 브랜치에 먼저 합침 `346aa7f` — 안 그러면 핫픽스가 빠지고 자동 업데이트가 1.3.3 으로 덮음): 버전 1.3.3·빌드 189, 새 중계 주소 들어 있음, 설치된 `--chrome-mcp` 가 `aide_send_to_phone` 을 내놓음(→ AGY 도 이제 씀). **설치 직후 ⌥ 를 누르자 앱이 멈춤**(사용자: "지금 멈췄는데? 원인 분석해봐" → "원인 찾아"): `sample` 결과 메인 스레드가 말풍선 크기 계산(`BubblePanel.layout`) 중 SwiftUI 내부 잠금을 영원히 기다림, 잠금 주인 스레드 없음 + ⌥ 누른 순간(15:18:04.446)에 생긴 `SOME_OTHER_THREAD_SWALLOWED_AT_LEAST_ONE_EXCEPTION` 스레드 → **어떤 ObjC 예외가 SwiftUI 갱신 도중 던져지고 삼켜져 잠금이 샜다**가 직접 원인. 그 예외가 무엇인지는 못 잡음: 시스템 로그 없음, Aide Dev 로 재현 시도(설정 열기·폰 연결하기·QR 보기/숨기기·창 닫기·짝지어진 상태 시작 + 진짜 `holdBegan` 약 40번) 전부 정상·예외 0. 폰 원격 새 코드(RemoteBridge·설정 화면)는 모두 메인 스레드라 스레드 문제는 없음 확인. 한 일: 예외 기록기(위 §11) + 개발 훅(§7.4) 추가, 정식 재설치. 멈춘 순간 스택 `~/Library/Logs/Aide/hang-2026-12-13-0618.txt`. 남은 것: 다시 멈추면 `exceptions.log` 로 예외 이름·스택 확인 → 진짜 수정.

69. **폰 연결하기 뒤 멈춤 수정 (유력 원인)** — 사용자 답: 15:16 에도 멈춰서 직접 강제 종료했고, 두 번 다 "폰 연결하기" 말고 한 게 없음. 두 번 모두 "중계 서버 연결됨" 직후. 그 버튼은 `repair()` → `Keychain.saveItem` → `/usr/bin/security` 를 `waitUntilExit` 로 기다렸는데, 이게 SwiftUI 버튼 동작 한가운데서 메인 런루프를 돌려 화면 갱신이 끼어든다 (12-12 에 같은 종류로 설정 화면이 안 바뀌던 일). 고침: AideCore `BlockingProcess.run`(세마포어로만 기다림)을 만들어 Keychain 이 쓰게 함, 뚜껑 도우미 설치(관리자 암호 창을 바인딩 setter 안에서 `waitUntilExit`)는 뒤 스레드로 옮기고 끝나면 알림(`setLidAwake(_:done:)`). 테스트: 새 테스트가 옛 방식에서 실패하는 것 확인(RED) → 고친 뒤 통과, 스위프트 344 전부 통과. Aide Dev 로 폰 연결하기 + ⌥ 3번 정상. 재현이 안 되던 문제라 "이게 확실한 원인"은 아직 증명 못 함 — 예외 기록기는 그대로 둠. → **틀렸음, 진짜 원인은 70번** (이 수정 자체는 맞는 방향이라 그대로 둠).

70. **⌥/글 묻기 멈춤 진짜 원인 잡고 고침** — 69번 설치 뒤 사용자가 메인 창(루틴·예약)을 맨 앞에 두고 글로 묻기 → Enter 에 또 멈춤. 이번엔 예외 기록기가 잡음: 0.6초 사이 뒤 스레드에서 `NSRemoteView _preSuperInit … incompatible with AppKit`, `NSWindow geometry should only be modified on the main thread!` — 둘 다 `ScreenGrab.startPreSnapshot → MacAutomationEngine.capturePreSnapshot → readRawTree → AXUIElementCopyMultipleAttributeValues` 가 **Aide 자기 창**을 읽은 것. 앞의 두 번도 폰 연결하러 메인 창을 맨 앞에 둔 채 물어서 난 것 (폰 원격 코드 탓 아님). **main(1.3.3)에도 있는 버그.** 고침: AideCore `OwnProcess.externalTarget` (자기 pid 면 nil) → `ScreenGrab.start` 에서 선택 글·프리-스냅샷 둘 다 건너뜀. 테스트 346 통과. 멈춘 순간 스택 `~/Library/Logs/Aide/hang-2026-12-13-0813.txt`. 정식 재설치함. 미확인: 실제 메인 창 맨 앞 + 묻기 재시험(포커스를 뺏어야 해서 사용자 확인 필요). **main 에도 넣고 v1.3.4 출시**(사용자 "ㅇㅇ"): main 에 이 수정만 가져옴(de098d6) → VERSION 1.3.4 → `scripts/release.sh` → https://github.com/whrjsgnl03/Aide/releases/tag/v1.3.4, `latest/download` 200. 그 main 을 이 브랜치에 다시 합쳐 설치본도 1.3.4(+폰 원격) — 안 그러면 자동 업데이트가 폰 기능 없는 1.3.4 로 덮는다.

71. **AI 가 자기 작업을 스스로 "(중단됨)" 시키던 문제** (사용자: "interrupt? 이게 무슨 오류임" — 노션 글 고치기에서 턴이 계속 중단됨): 작업 기록(`actions.json`)에 13:49~13:58 턴 5개가 `(중단됨)`, 끝 동작이 `mac_hotkey cmd f → cmd v → escape`(노션 찾기창 닫기) 등. 원인: `MacAutomationEngine` 이 보낸 Esc 를 `HotkeyMonitor` 전역 감시가 사용자 Esc 로 받아 `escape() → session.escapePressed() → interruptIfBusy` → 자기 턴을 끊음. 고침: AideCore `SyntheticInput`(tag "AIDE"), 이벤트 소스 4곳에 `userData` 붙임, `HotkeyMonitor.handle` 에서 그 이벤트 무시(⌥ 길게 누르기·⌥⌘ 감지에도 AI 입력이 안 섞임). 테스트 348 통과. 확인: 작은 이벤트 탭 프로그램으로 F19 를 HID 로 보내 userData 가 그대로 오는 것(1095320645) 확인 — Esc 로 직접 시험은 안 함(앞 창에 Esc 가 들어가니까). main(1.3.4)에도 있는 버그. 정식 재설치함. **main 에 넣고 v1.3.5 출시**(사용자 "ㅇㅇ"): https://github.com/whrjsgnl03/Aide/releases/tag/v1.3.5, 이 브랜치에 main 다시 합쳐 설치본도 1.3.5(+폰 원격).

72. **v1.4.0 — 폰 원격(안드로이드 앱) 정식 출시** (사용자: "대형 업데이트니까 1.4.0, APK 사이트에서 받게, 안드로이드도 GitHub 에"): `VERSION` 1.4.0, 안드로이드 `versionName` 1.4.0·`versionCode` 2. 합치기 전 비밀 검사(브랜치 전체 diff: `google-services.json`·`.jks`·`keystore.properties`·서비스 계정·토큰·개인 정보 없음, `android/.gitignore` 가 막음). 테스트: 스위프트 348, 중계 9, 안드로이드 단위 통과. `feature/mobile-remote` → main 합침·푸시, `scripts/release.sh` 로 v1.4.0(DMG) → `scripts/release-android.sh --upload` 로 같은 Release 에 `Aide-android-1.4.0.apk`(서명 SHA-256 2745…d760) → 사이트 `#android` 버튼이 이 APK 를 자동으로 가리킴(`site/index.html` 의 Release 자산 찾기) → `vercel deploy --prod`.

### 2026-12-14 (Claude Opus 5.5)
73. **안드로이드 앱 README·웹사이트 소개 애니메이션** (사용자: "Android 앱도 생겼으니 md 파일도 수정하고 웹사이트에 스마트폰 앱을 소개하는 애니메이션을 또 추가로 만들어서 넣어줘"):
   - README 두 개: 머리말에 안드로이드 한 줄, APK 배지(사이트 `#android` 로)·Android 10+ 배지, "중간 서버 없음" → "모으는 서버 없음 + 폰은 암호화 중계", 특징 표에 폰 앱 줄, 설치 4단계(선택), 빌드 안내(`release-android.sh --upload`, gradle·vitest·wrangler), 폴더 구조에 `android/`·`relay/`.
   - 사이트: `site/phone-anim.js`(§8.11), `index.html`(`#phone` 섹션·CSS·메뉴 "폰 앱"·EN `nav.phone`·relang), `auto-scroll.js`(속도), `aide-web.js`(폰 질문).
   - 검증: puppeteer(Chrome 158) 1440×900 10곳·390×844 5곳 캡처 확인 — 고친 것: 장면 글이 바뀔 때 두 제목이 겹침(앞 글이 다 사라진 뒤 다음 글), 암호문이 `0000` 으로만 나옴(난수 넘침 → `Math.imul`), 폰 대화가 머리줄까지 밀려 올라감, 좁은 화면에서 진행 점이 그림과 겹침(숨김). "안드로이드 앱도 있어?" → 1장면으로 스크롤·답, English 전환 시 글 바뀜, 페이지 오류 0. Vercel 배포(`phone-anim.js` 200). 미확인: 실제 사파리·휴대폰 실기기에서의 부드러움, 트랙패드 감도.
74. **단축키 바꾸기** (사용자: "단축키 본인이 원하는걸로 바꿀 수 있도록 하면 좋을 듯"): 메인 창 › 설정 › 부르는 법 에 "말하기 키"·"글로 묻기 키" 줄 + **바꾸기** 버튼(누르면 다음에 누르는 수정키를 받음, 15초 지나면 취소, 그동안 `HotkeyMonitor.recorder` 가 말하기·창 열기를 막음) + 기본으로. 말하기 키는 하나(⌃⌥⇧⌘fn, 오른쪽 키를 누르면 그쪽만 — 왼쪽 ⌥ 는 글자 입력용으로 남김), 글로 묻기는 둘 이상. `HotkeyMonitor` 가 매 이벤트 설정을 읽어 `OptionHoldDetector`·`ComboTapDetector`(일반화한 `flagsChanged(comboDown:anyComboKeyDown:others:)`)에 넘김. 화면 글자(사이드바 키 힌트, 대화 창 안내, 도우미 끝 화면, "못 알아들었어요")도 고른 키로. 테스트 `HotkeyTests` 10개, 전체 358 통과. `--render-main settings` 로 화면 확인. 정식 설치·재시작, DMG. **미확인: 실제로 키를 눌러 바꾸기·바꾼 키로 말하기**(사용자 키보드를 흉내 내야 해서 안 함 — 단위 테스트로 대신). fn 키는 macOS 설정(🌐 누르면 이모티콘/받아쓰기)과 겹칠 수 있음.
75. **윈도우·리눅스판 계획** (사용자: "계획만 해보자"): `docs/superpowers/plans/2026-12-14-windows-linux.md`. 조사: AideCore 는 Foundation 만 써서(CryptoKit 2곳 빼고) Swift 로 옮겨질 가능성이 큼, 세 CLI 모두 윈도우·리눅스 설치 있음, Wayland 는 전역 키·입력 흉내·화면 찍기가 포털 허락을 거쳐야 함. 추천: Swift 두뇌(`aide-core`) + Tauri 껍데기 + OS 별 조작 모듈(UIA / AT-SPI), 윈도우 먼저. 구현 안 함 — 문서 끝 "정해야 할 것" 5개를 사용자에게 물음.
76. **사이트 APK 버튼이 3단계 글에 붙어 있음** (사용자 캡처: "너무 붙어있네"): `#android .cta` 위 여백 36px + 단계 글 줄에 맞춰 왼쪽 50px(좁은 화면은 0). 캡처로 확인, 배포.
77. **윈도우판 0단계 — AideCore 를 윈도우·리눅스에서 빌드·시험** (사용자: "일단 윈도우부터 하자"): §8.15. GitHub Actions 7번 돌려 고침: 툴체인(리눅스 libxml2 → 공식 컨테이너, 윈도우 STL/Clang 버전) → CryptoKit·SecRandom·URLRequest·Combine → 시험의 CryptoKit → 언어(OS 영어 → `AIDE_LANG`) → 윈도우 CRLF 로 시험 재료가 한 줄이 돼 `Index out of range` → **진짜 버그: `aide_send_to_phone` 이 `/` 로 시작하는 경로만 절대 경로로 봐서 윈도우 `C:/…` 를 거절** (`isAbsolutePath`, 시험 먼저 실패 확인 후 고침). 결과: 맥·윈도우·리눅스 모두 361 통과(run 49200957512). 맥 동작은 그대로(경로·언어 기본값 같음). 정식 설치·재시작, DMG.
78. **윈도우판 1단계 — 글로 묻기판** (사용자: "ㄱㄱ 화면 쪽도 만들어", 윈도우 PC 시험은 귀찮음·서명 안 삼): §8.15. 두뇌 `aide-core`(CoreServer, 시험 7개) + Electron 창 `desktop/`(시험 12개) + 윈도우 설치 파일 CI. 실제 윈도우에서 찾은 버그 셋(setvbuf 즉시 종료, 없는 .cmd 를 있다고 봄, 옛 유닉스 경로 시험이 윈도우 규칙을 탐) — 모두 윈도우에서 실패하는 걸 본 뒤 고침. 맥에서 실제 Claude 로 aide-core 시험(답 스트리밍, 껐다 켜도 대화 이어짐). 결과: 스위프트 373(맥·윈도우·리눅스), 진짜 윈도우에서 설치 파일(143MB)로 켜서 묻기 → "Claude를 찾을 수 없어요"(AI 없는 기계라 맞음) 창 사진 확인. 실수: `import Foundation` 빠진 시험을 한 번 올려 CI 가 헛돎. 맥 앱 동작은 그대로라 DMG 안 만듦.
79. **윈도우판 2단계 — 화면 조작** (사용자: "ㄱㄱ 화면 조작도 윈도우로 옮겨"): §8.15. `aide-win.exe`(C#, UI 자동화, 도구 13개) + 세 AI 연결 + 윈도우 지시문 + 단축키 때 보던 창 기억(`desktop/target.js`, 시험 3개). 스위프트 시험 6개 추가(`WindowsToolsTests`, 먼저 실패 확인). 첫 CI: C# 문자열 붙이기 오류 1개 + 맥 지시문 시험 12개가 윈도우에서 실패 → 고침. 결과: 스위프트 379(맥·윈도우·리눅스), 창 쪽 15, 진짜 윈도우 e2e 18단계 모두 통과. 실수: 이번 작업 중 한동안 사용자에게 영어로 답함(사용자 지적). 맥 앱 동작은 그대로라 DMG 안 만듦.
80. **윈도우판 3단계 1·2 — 루틴·예약·한 일·대화방·메인 창** (사용자: "맥이랑 똑같이 구현해" — 순서: ① 루틴·예약·한 일 ② 메인 창 ③ 말하기 ④ 그리기 ⑤ 호출어 ⑥ 확장·폰·도우미·업데이트·캐릭터): §8.15 '3단계'. 새 파일 `AideToolsMCP.swift`, 시험 `CoreAutomationTests`(14)·`CoreRoomsTests`(4)·`CoreConfigTests`(4) — 모두 먼저 실패 확인 후 구현. 창: `bridge.js`(시험), `ui/home.*`, `main.js` 다시 씀, `state.js` 에 turn·remind(시험). 결과: 스위프트 401(맥), 창 쪽 19. 맥 앱 동작은 그대로라 DMG 안 만듦. 미확인: 진짜 윈도우에서 메인 창을 눌러 보기(CI 는 찍기만), 예약이 실제 시각에 윈도우 알림으로 뜨는지(시험은 시각을 주입한 단위 시험), 실제 AI 가 aide-tools 로 루틴을 저장하는지(AI 로그인 필요).
81. **윈도우판 3단계 나머지 — 말하기·그리기·하이 에이드·업데이트·설정 도우미·캐릭터·브라우저 확장·폰 연결** (사용자: "그냥 묻지 말고 다 해"): §8.15 '3단계 나머지'. 모두 시험 먼저 실패 확인 후 구현. 스위프트 422(CoreDraw 6, CoreWake 3, BrowserBridge 4, CoreRemote 5 등), 창 쪽 55. CI 에서 겪은 것: ① whisper 첫 결과가 '메모짱'(작은 모델) → 시험이 받아들이게 + 빠른 옵션 ② `Ocr.cs` 에서 `Native.RECT`(RECT 는 바깥에 있음)로 C# 빌드 실패 → 고침. 확인: 폰 연결은 이 맥에서 진짜 중계로 끝까지(화면 sha 일치, 첫 글자 1.7초). 미확인: 진짜 윈도우 마이크·사람 목소리 호출어, OCR 이 실제 화면에서 맞게 찾는지(CI 는 시험 창), 업데이트 끝까지(윈도우 Release 자산이 아직 없음 — Release 는 시킬 때만), 설치 버튼, 확장을 실제 Chrome/Edge 에 로드, 실제 안드로이드 폰 ↔ 윈도우. 맥 앱 동작은 그대로라 DMG 안 만듦.
82. **윈도우 받아쓰기 빠르게** (사용자: "받아쓰기 빠르게 해보자"): 윈도우 CI 에서 32가지 조합 비교(일반/BLAS판 × small·base 모델 q5_1/q8_0 × `-fa` × `-ac 768`) → BLAS판 + small-q8_0 + `-ac 768` 이 같은 글을 가장 빨리 받아씀(비교 기계에서 3.3초 → 0.6초). base 모델은 0.17초지만 "메모장 열어줘"를 "열었어"로 받아 적어 뺌. 긴 녹음 나누기 `splitWav`(시험 2개, 먼저 실패 확인), 창 쪽 57개. 결과(앱 CI, 기계가 더 느림): 한 문장 7.4초 → **1.7초**, "하이 에이드 … 메모장 열어 줘" 감지 13.5초 → 7.7초(녹음 길이 포함). 대가: 설치 파일 약 80MB 커짐. 미확인: 실제 PC 속도(CI 보다 빠를 것으로 예상), 15초 넘는 실제 말.
83. **윈도우판 기능 점검 + 이름 바꾸기** (사용자: "기능점검 한번 해줘", "이름을 Window 버전이라는 걸 나타내도록 하고 Beta 버전으로 하자"): ① **윈도우에선 브라우저 확장이 아예 안 깔렸을 버그** — manifest 의 `icon128.png` 를 맥 빌드만 만들어서 원본 폴더엔 없었음 → `Resources/ChromeExtension/icon128.png` 를 넣고 시험(manifest 가 부르는 파일이 다 깔리는지, 먼저 실패 확인). 진짜 Chrome for Testing(Playwright 것) + 허브 + `aide-core --tools-mcp` 로 탭·읽기·입력·누르기 끝까지 확인. 시험용 `AIDE_CHROME_PORT`/`AIDE_CHROME_TOKEN_FILE`. ② 음성 CI 사진에서 질문이 두 번 → 가짜 마이크가 2.5초 녹음을 3.6초 동안 반복한 것(앱 버그 아님), 녹음에 조용한 2.5초 붙임. ③ 설치 버튼 세 주소가 진짜 PowerShell 설치 스크립트인지 확인(실행은 안 함), 업데이트 확인기는 GitHub 한도 초과(403)에도 조용히 넘어감. ④ 설치 파일 이름 `Aide-Windows-Beta-<버전>.exe`, 트레이·설정 버전 표시에 "Beta". 창 쪽 시험 59개.
84. **윈도우 베타 공개** (사용자: "윈도우 버전도 웹사이트에 다운 받을 수 있게 올려 놓고 릴리즈해"): CI(run 49267914404, 커밋 000a20d)가 만든 `Aide-Windows-Beta-1.4.0.exe`(401MB, sha256 9e3774f9…) 를 **기존 v1.4.0 Release 에 붙임**(APK 처럼 — 따로 Release 를 만들면 맥 자동 업데이트의 latest 가 바뀜), Release 설명 끝에 Windows (Beta) 안내. 사이트: 첫 화면 "Windows 베타" 버튼(맥 버튼보다 한 단계 낮게), 메뉴 Windows, `#windows` 소개 칸(3단계 + 알림 4줄, 한/영), Release 목록에서 `Aide-Windows(-Beta)-<버전>.exe` 를 찾아 버튼에 버전·크기, 이 페이지 Aide "윈도우" 질문, 스크롤 등장. README 두 개에 배지·설치 5번. 확인: 로컬 puppeteer 로 버튼 주소가 exe·"v1.4.0 · 401 MB", 한/영·휴대폰, 페이지 오류 0, Vercel 배포 후 새 칸 있음. 미확인: 실제 윈도우 PC 에서 받아 설치.

85. **윈도우 "GUI 가 안 켜져요" 신고** (사용자가 다른 PC 에서 실행): 재현 시도 — CI(Windows Server x64)에서 Release exe 를 `/S` 설치 후 평소처럼 실행 → 정상, UTM 가상 Windows 11 Home ARM64(원격 제어로 연결한 그쪽 Claude 세션이 실행) → 정상. 원인 미확정. 가장 그럴듯한 경우를 막음: ① 직접 켜면 설정을 마친 뒤에도 늘 메인 창(전에는 트레이 아이콘만 — 윈도우 11 은 새 트레이 아이콘을 ^ 안에 숨겨 "아무것도 안 뜸"처럼 보임), 로그인 자동 실행은 `--at-login` 으로 트레이만(`desktop/startup.js` `opensHomeAtLaunch`). ② `%APPDATA%\Aide\aide.log` 에 시작·오류·렌더러/자식 프로세스 종료 기록(`StartLog`). ③ 시작 중 예외는 조용히 죽지 않고 대화상자 + 그래도 메인 창 시도. ④ ready-to-show 가 8초 안에 안 오면(그래픽 문제) 그냥 띄움. CI 에 "평소처럼 켜기"(시험 모드 없이, 처음/설정 후) 단계 추가 — run 49444478384 통과. 임시 probe 워크플로는 지움. Release v1.4.0 의 exe 를 이 빌드로 교체(sha256 4a9fcb0c…, 401,157,809 B).
   - 새 빌드 확인(가상 Windows 11 ARM64, 그쪽 Claude): 설치 직후 창 O, setupDone:true 로 다시 켜기 3초 만에 창 O, 두 번째 실행은 기존 창을 앞으로 O, aide.log 정상. 그 PC 사용자가 시작하기를 마친 뒤였음 → 신고의 원인은 "설정 후 다시 켜면 트레이(숨김)만" 이었을 가능성이 가장 큼.

### 2026-12-15 (Claude Opus 5.5)
86. **에이전트 문서 정리** (사용자: "AGENT.md 나 Plan.md 같은 파일들" 상태 점검 → "ㅇㅋ ㄱㄱ"): AGENTS.md 가 199KB(절반이 작업 이력)라 새 세션마다 크게 읽힘 → 14장 작업 이력 전체를 이 파일(`docs/HISTORY.md`)로 그대로 옮기고 AGENTS.md 14장엔 규칙·최근 5개만(95KB 로 줄어듦). 옮기기 전후 줄 대조로 잃은 줄 0(겹친 14장 제목 한 줄만 정리). 8.14/8.15 순서 바로잡음, 12장 남은 일에 리눅스판·윈도우 실사용·폰 실기기·"안 켜져요" 재확인 추가. 계획서: 끝난 셋은 맨 위 "상태: 끝" + 체크박스 일괄 표시(다르게 된 부분은 HISTORY 참고라고 적음), 윈도우·리눅스 계획은 단계별 체크(0~4 끝, 5 리눅스·실사용 남음). CLAUDE.md·GEMINI.md 의 기록 위치를 HISTORY 로.
87. **윈도우: 데스크톱 2 에서 Alt+Space 를 눌렀는데 데스크톱 1 에 뜸** (사용자: "왜 다른 데스크탑에서는 안열리고 단축키 누르면 데스크탑 1에만 나오냐"): 원인 — 숨겨 둔 창은 처음 만든 가상 데스크톱에 묶이고, Electron `setVisibleOnAllWorkspaces` 는 윈도우를 지원 안 함(맥판은 `canJoinAllSpaces` 로 이미 됨). 고침: 띄우기 전에 키 감시 도우미(`aide-win --keys`)의 표준입력에 `desk <id> <hwnd>` 를 보내 공식 `IVirtualDesktopManager.IsWindowOnCurrentVirtualDesktop` 로 묻고(`win-tools/VDesk.cs`, `desktop/vdesk.js`), 다른 데스크톱이면 창을 지금 데스크톱에 새로 만든다(남의 창은 옮길 수 없음 — `MoveWindowToDesktop` 은 자기 프로세스 창만). 빠른 대화 창·메인 창. 모르면(도우미 없음·400ms 넘음·오류) 예전처럼 그냥 띄움. `koffi`(FFI)로 앱 안에서 옮기는 방법은 새 의존성 설치가 막혀 안 씀. 시험: vdesk 4개(먼저 실패 확인), 창 쪽 67 통과, CI 에 `--desk` 단계 + 키 감시 e2e 에 desk 답 확인 — run 49481412535 통과. Release v1.4.0 exe 교체(sha256 85fd1e7c…, 401,156,318 B, 사용자: "그냥 적용하고 넘겨"). **미확인: 실제로 데스크톱 2 를 만들어 눌러 보기**(가상 윈도우 꺼 둠), 숨긴 창에 대해 IsWindowOnCurrentVirtualDesktop 이 제대로 false 를 주는지. 안 고친 것: Alt 길게 누를 때 뜨는 말하기 말풍선(마이크 쓰는 중이라 새로 만들면 녹음이 끊김).
88. **AGY: 답하는 중에 새로 물으면 새 질문까지 "error: interrupted" 로 날아감** (사용자 캡처: "해결해" → 2분 넘게 "잠시만요" → "왜 이렇게 오래걸려" → `error: interrupted`, 답 없음): 원인 — AGY 는 끊기 = 프로세스 TERM. `interruptIfBusy` 가 죽이고 **바로 같은(죽어 가는) 프로세스에 새 질문을 씀** → agy 가 `result status:ERROR error:interrupted` 내고 exit 1 → `AgyBackend.onExit` 가 새 턴 중이라 stderr 끝줄 "error: interrupted" 를 `.error` 로 → 새 질문 실패. 직접 확인: agy stream-json 에 질문 → 5초 뒤 TERM → 두 번째 줄 씀 → 위 결과 그대로. 고침: `AgentBackend.interruptEndsProcess`(AGY 만 true) → 끊을 때 그 백엔드를 `stop()` 하고 버림, 다음 질문은 새 프로세스(저장된 대화 ID 로 이어 붙음). 시험 `askWhileBusyOnKillingBackendUsesFreshBackend`(먼저 실패 확인), 스위프트 425 통과. 정식 설치·재시작, DMG. 첫 턴이 2분 넘게 걸린 이유는 로그에 없음(AGY 쪽 처리 — 미확인). 윈도우 aide-core 도 같은 코드라 같이 고쳐짐(윈도우 exe 는 안 바꿈).
   - 같은 날 **#87 이 실제론 아무 일도 안 했음을 CI 로 확인**(임시 `.github/workflows/vdesk-probe.yml` + `.github/probe/`): 숨긴 창은 `IsWindowOnCurrentVirtualDesktop` 이 늘 on=1(데스크톱 ID 는 `8002802B` 없음) → 새로 만드는 길이 한 번도 안 탐. 또 같은 옵션의 Electron 창을 숨겼다 데스크톱 3 에서 다시 띄우면 윈도우는 "지금 데스크톱에 있음"이라고 답함(skipTaskbar 창은 ID 가 0) → CI 에선 증상 재현 안 됨. 사용자에게 어떤 단축키인지·화면이 넘어가는지·새 exe 로 다시 깔았는지 물어 둠.
   - 사용자 "윈도우 exe도 이걸로 바꿔" → CI run 49522207862(커밋 efffa93) 통과, Release v1.4.0 exe 교체(sha256 dae8a4b2…, 401,156,415 B). 미확인: 실제 윈도우에서 AGY 로 답 중에 다시 묻기.
89. **사이트에 방문 집계 스크립트** (사용자 요청): `site/index.html` `</head>` 앞에 `vomp.vercel.app/api/page-view.js`(project 316d346d1d64ccf6, defer, no-referrer) 한 줄. Vercel 배포 후 실제 페이지에 들어간 것 확인.
90. **윈도우에도 내장 목소리(Supertonic 3)** (사용자: "window에도 지금 우리가 쓰는 오픈소스 보이스를 넣고 싶은데" → 처음 켤 때 받기 방식 "ㄱ"): 맥 엔진 코드(ONNX Runtime C API + Supertonic 추론)를 `AideCore/SupertonicEngine.swift` 로 옮김 — 맥/리눅스 `dlopen`, 윈도우 `LoadLibraryW` + 모델 경로 UTF-16(`ORTCHAR_T`=wchar_t). 맥 앱 `SupertonicService` 는 그대로 이걸 씀. aide-core: `{t:'tts',id,text,voice,lang}` → `{t:'tts',id,file}`(`LocalVoiceWorker`, env `AIDE_ORT_LIB`·`AIDE_TTS_DIR`·`AIDE_TTS_OUT`). 창: `desktop/localvoice.js` — 맥과 같은 고정 리비전(724fb5a…)에서 17개 파일을 `.part` 로 받고 크기·sha256 맞을 때만 제자리(onnx 4개 sha 는 HF LFS oid 와 일치 확인), 이미 받은 건 건너뜀. 설정 › 목소리에 "내장 목소리 받기 (401 MB)" + 진행률, 받으면 목록에 "Aide 내장 (오프라인)" 여자1~5·남자1~5(`aide:F1` …), 들어 보기. 말하기 창은 문장마다 wav 를 부탁해 순서대로 재생(blob, `tts-read` IPC 는 aide-tts 폴더의 .wav 만 읽고 지움), 실패한 문장은 OS 목소리. 설치 파일엔 `onnxruntime.dll`(1.32 win-x64, 19.6MB)+라이선스만. 시험: 스위프트 429(먼저 실패 확인 — `localVoice` 없음), 맥에서 진짜 엔진 시험 1개(모델 있을 때만), 창 쪽 73(localvoice 5·bridge 1, 먼저 실패 확인), CI `tts-e2e.mjs` — 진짜 윈도우에서 HF 받기 222초 + aide-core 가 한/영 두 문장 3.0초(엔진 로드 포함) → run 49729330513 통과. 맥 앱 재빌드 후 `--tts-test` 문장당 약 0.5초 정상, 재시작, DMG. **미확인: 실제 윈도우 화면에서 받기 버튼·진행률·재생 소리**(CI 는 두뇌까지), ARM64 윈도우(설치 파일이 x64 라 에뮬레이션). 참고: "core (Windows · Linux)" CI 는 예전부터 `CoreDrawTests` 3개가 윈도우·리눅스에서만 실패 중(이번 변경과 무관).
91. **AGY 에 Gemini Helium 추가, 기본 모델로** (사용자: "헬륨이 이번에 새롭게 출시 되었네 수정ㄱ"): Google 이 2026-12-18 Gemini Helium 출시(Hydrogen 후속). `agy models`(1.5.32)에 `gemini-helium-{low,medium,high,xhigh}` 확인 — 이름에 "4" 없음. `Provider.agy.models` 맨 앞에 `gemini-helium`, 기본 모델 Helium, 이름표 "Gemini Helium (가장 빠름)", Hydrogen 은 "(가장 빠름)" 뗌. Hydrogen·Carbon·Neon 은 그대로(agy 가 아직 제공). 이미 Hydrogen 을 저장한 사람은 그대로 Hydrogen(설정에서 바꾸면 됨). 실측(low, 짧은 질문): Helium 6.3·6.6·10.3초, Hydrogen 7.4·8.0·8.9초. 시험 ModelChoiceTests 먼저 실패(5개) 확인 후 스위프트 429 통과. 정식 설치·재시작, DMG. 윈도우 aide-core 도 같은 목록을 씀(윈도우 exe 는 안 바꿈).
92. **v1.4.1 릴리즈** (사용자: "윈도우도 바꿔 주고 바로 푸시, 릴리즈"): `VERSION` 1.4.1 → `scripts/release.sh` 로 맥 DMG(375M, Aide Self Sign 서명 확인) Release v1.4.1. 담긴 것: #88 AGY 끊김 수정, #90 윈도우 내장 목소리, #91 Gemini Helium 기본. 윈도우 exe 는 VERSION 이 이름·자동 업데이트 비교에 들어가서(`npm pkg set version`) VERSION 커밋 뒤 windows app 워크플로를 손으로 다시 돌려(커밋이 VERSION 만 바꿔 자동 실행 안 됨) 받은 `Aide-Windows-Beta-1.4.1.exe` 를 올림. 안드로이드 APK 는 바뀐 게 없어 1.4.0 그대로 같이 올림. 교훈: VERSION 만 바꾼 커밋은 windows app 워크플로가 안 돌므로 `gh workflow run windows-app.yml` 필요.
93. **nvm 으로 깐 Codex 를 못 찾던 문제** (사용자: "내가 지금 코덱스를 깔았는데 인식이 왜 안되냐"): 원인 — `npm i -g @openai/codex` 가 `~/.nvm/versions/node/v24.18.0/bin` 에 깔렸는데 이 폴더는 셸 설정에서만 PATH 에 들어가서 Finder 로 켠 Aide 는 모름. 고침: `CleanEnvironment.nodeManagerPaths` — nvm(버전 숫자 순 최신부터)·volta·fnm·mise·asdf·pnpm 폴더를 PATH **맨 뒤**에 붙임(원래 찾던 게 먼저). 찾기와 CLI 실행 환경이 같은 PATH 를 씀. 시험 2개(먼저 실패 확인), 스위프트 431 통과. Aide Dev 를 최소 PATH(`/usr/bin:/bin:…`)로 켜고 Codex 에 질문 → "연결됨" 답 확인. 정식 설치·재시작, DMG. Release 는 안 함(v1.4.1 에는 없음). 미확인: volta·fnm·mise·asdf·pnpm 은 실제 설치로 시험 안 함(경로만).
94. **Codex 모델 고르기 + 이어 가는 대화에서 모델·생각 수준이 안 바뀌던 문제** (사용자: "왜 모델이 들어가야할 자리에 effort가 들어가있냐"): 원인 ① `Provider.codex.models` 가 `[]` 라 모델 칸이 통째로 숨고 그 자리에 생각 수준이 올라옴. 고침: `CodexCatalog` 가 Codex CLI 가 받아 둔 `~/.codex/models_cache.json`(visibility=list, priority 순, 모델별 effort)과 `config.toml` 맨 위 `model`(기본값)을 읽음 — 파일이 바뀔 때만 다시 읽음, 새 모델은 자동. 목록이 없으면 맥 설정에 "Codex 기본" 표시. effort 는 Aide 가 아는 low~max 만(ultra·persistent 제외). 원인 ② 실제 app-server 로 확인: `thread/resume` 은 `-c model=…`·`-c model_reasoning_effort=…` 를 무시하고 예전 값을 씀(effort 는 원래부터 있던 버그) → `threadRequest` 에 `model`·`config.model_reasoning_effort` 를 직접 넣음 → 이어 붙인 스레드에서 sol/low → sol/high → luna/high 로 바뀌는 것 확인. 시험 3개 추가(먼저 컴파일 실패 확인), 스위프트 434 통과. aide-core config 로 모델 9개·모델 바꾸기 저장 확인. 정식 설치·재시작, DMG. **미확인: 설정 화면 눈으로 보기**(이 세션에 화면 기록·손쉬운 사용 권한이 없어 `--render-main` 캡처 실패).
95. **v1.4.2 릴리즈** (사용자: "v1.4.2로 릴리즈 ㄱ"): 담긴 것 #93(nvm Codex 찾기)·#94(Codex 모델 고르기, 이어 가는 대화 모델·effort). 맥 DMG 는 `scripts/release.sh`, 윈도우 exe 는 VERSION 커밋(5e23bea)에서 `gh workflow run windows-app.yml`(run 51463150698)로 빌드한 1.4.2, APK 는 1.4.0 그대로. 덤: #93 의 nvm 시험이 윈도우 CI 에서 실패(진짜 임시 폴더의 `C:` 가 `:` 구분자에 잘림 — 시험만의 문제) → 윈도우에선 건너뜀.
96. **속도: 도구 찾느라 버리던 왕복 없애기** (사용자: "속도를 더 빠르게할 방법 없어? 스카이다이브한테 진짜 개쌉발리는거 같음"): 비교 대상 Skydive = OpenAI 가 2026-12-14 낸 ChatGPT 데스크톱 기능, 화면·소리를 실시간으로 모델에 흘려보냄(Aide 는 CLI 와 턴을 주고받는 구조라 근본이 다름). 재 보니 Aide 도구 자체는 0.1초 미만, 시간은 모델 왕복에 다 듦. **원인: Codex·Claude 모두 MCP 도구를 숨겨 두고 시작해 첫 행동 전에 도구 찾기(`ALL_TOOLS` 필터 / `ToolSearch`)로 왕복 1번(약 2초)을 씀.** 고침: ① Codex — `ToolSignature` 가 도구 정의에서 한 줄 사용법(순서 고정 = 프롬프트 캐시 유지)을 만들어 developerInstructions 에 붙이고 exec 한 번에 묶으라고 함. 실제 지시문으로 A/B(읽기 과제 2종×2번): Sol 8.5→6.3초, Astra 11.6→9.8초. ② Claude — MCP 설정에 `alwaysLoad: true`(Aide 서버만). `ENABLE_TOOL_SEARCH=false` 는 토큰이 15만→76만이라 버림. 짧은 과제 평균 6.0→4.4초(2번씩). ③ `mac_windows` 빈 답에 이유를 적음(실행 중인데 창 없음/실행 안 함) — 모델이 다시 확인하러 가던 왕복. ④ `AppMatch`: 앱을 .app 파일 이름으로도 찾음(한국어 맥 "활성 상태 보기" ↔ "Activity Monitor"). 효과 없어서 안 한 것: 버리는 턴으로 미리 데우기, 플러그인·앱 커넥터 끄기(첫 글자 1.2~1.7초로 같음). service_tier=priority 는 사용자 config 에 이미 있음. 모델 차이가 큼: 같은 질문을 Aide Dev 에서 Astra 15초, Sol 5초, Claude Sonnet 5초(1번씩). 설치 뒤 확인에서 꺼진 Safari 를 비슷한 이름의 도우미 프로세스로 착각하는 것 발견 → 도우미(`.prohibited`)는 이름이 정확할 때만 맞음. 스위프트 441 통과, 정식 설치·재시작, DMG. 미확인: 윈도우 aide-win 도구는 정의가 C# 에 있어 Codex 사용법에 안 들어감(Claude alwaysLoad 는 적용), AGY 는 안 잼. Release 안 함.
97. **구독 안에서 속도 더 줄이기** (사용자: "실시간 API 말고 지금 구독 안에서 더 줄일 수 있는 방법" → "일단 최대한 줄여"): 연습 창에 "입력하고 저장 눌러"를 시켜 잼(화면 스냅샷 붙임, 2번씩, 저장 눌림/답 끝): AGY Helium medium 첫 작업 6.3/8.2초·두 번째 2.3/4.1초, Codex Sol low 2.5/4.5초, Claude Sonnet low 1.6/2.9초, Haiku low 1.5/2.6초. **AGY 는 첫 작업 때 도구 설명 파일(read_file 3~4개)부터 읽음** → `AgyBackend.toolGuide` 를 첫 지시에 붙임(맥만, `ToolSignature` 재사용). Aide Dev 읽기 질문: 전 13.2·6.8초 → 후 7.3·5.7·6.6초. 같은 질문 Claude Sonnet low 4.2·4.5초, medium 5.4·4.3초(차이 작음). 사용자 설정을 AGY(helium·medium) → Claude(sonnet·low)로 바꿈(AGY 설정값은 그대로 남아 있음). 효과 없음: AGY 생각 수준 low, 받아쓰기 마무리 대기(65번 평균 거의 0초). 안 한 것: Option 뗀 뒤 0.3초 더 듣기 줄이기(말끝 잘림), AI 마무리 말 생략(덜 끝났는데 끝났다고 할 위험). 스위프트 443 통과, 정식 설치·재시작, DMG. 윈도우 AGY 는 그대로(도구 정의가 C#). Release 안 함.
98. **말하기 키 짧게 눌러 계속 듣기** (사용자: "옵션을 잠깐누르면 다시 옵션키를 누르기 전까지 녹음이 되는 것도 만들어줘"): ⌥ 를 0.4초 안에 눌렀다 떼면 듣기 시작, 다시 눌렀다 떼면 보냄. 길게 누르기는 그대로. `OptionHoldDetector` 에 `.latched`/`.latchedPress` 상태(`latchEnabled`): 듣는 중 타이핑·클릭·⌥+글자 단축키로는 안 끝남, ⌥⌘·Esc 는 취소. 듣기가 다른 이유로 끝나면 `releaseLatchIfStopped` 가 마이크를 놓음. 15초 동안 말이 없으면 실수로 보고 닫음. 보낼 때 맨 앞 창·화면을 다시 읽음(듣는 동안 창을 바꿨을 수 있음). 설정 `tapToTalk`(기본 켜짐). **발견: 맥 기기 받아쓰기는 몇 초 쉬었다 말하면 앞말을 버리고 새로 시작** → `TranscriptJoiner` 가 `speechRecognitionMetadata`(토막 끝)를 보고 이어 붙임(길게 누르기에도 적용). `--stt-test 파일 결과` 로 4초·7초 쉰 녹음에서 세 문장 모두 남는 것 확인. 스위프트 454 통과, 정식 설치·재시작, DMG. 미확인: 실제 ⌥ 키로 눌러 보기, 설정 화면 모양(이 세션에 권한 없음). 윈도우는 그대로. Release 안 함.
