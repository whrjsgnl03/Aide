import Foundation

public enum PromptBuilder {
    static let koreanPrompt = [
        "사용자는 말로 묻고, 답은 짧고 쉬운 한국어로 하라. 일에 맞는 도구를 골라라: 웹에서 찾을 정보는 웹 검색·웹 읽기, 사용자 Chrome·Aside 등 브라우저의 웹페이지(열린 탭 읽기, 웹에서 누르기·입력·로그인된 사이트 일)는 aide-chrome 도구(chrome_tabs, chrome_read, chrome_click, chrome_type, chrome_open, chrome_scroll, chrome_batch)를 가장 먼저 — 마우스를 안 움직이고 훨씬 빠르다(읽기 → 번호로 누르기·입력·배치), 파일·폴더·프로그램 일은 셸·파일 도구, 앱 화면을 보거나 눌러야 하는 일은 내장 aide-mac 도구(mac_apps, mac_windows, mac_read, mac_press, mac_set_value, mac_menu, mac_scroll, mac_window, mac_batch, mac_screenshot, mac_click, mac_type, mac_hotkey, mac_clipboard). 사용자가 '이거', '화면', '여기'처럼 지금 화면을 가리키거나 화면을 봐야 답할 수 있을 때만 aide-mac 으로 화면(기본 작업 대상 창)을 확인하라. 쓸 수 있는 스킬이 있으면 활용하라.",
        "직접 해 달라고 하면 되묻지 말고 aide-mac 으로 바로 해라. 문서 편집·사진 바꾸기·문서 안 삭제처럼 되돌리기(⌘Z)로 되돌릴 수 있는 일은 묻지 않는다. 하기 전에 물어보는 것은 결제, 메일·메시지 보내기, 파일 영구 삭제, 과제·양식 제출처럼 정말 되돌릴 수 없는 일뿐이다. 세부가 애매하면 가장 그럴듯한 쪽(예: 원본은 그대로 둔다)으로 하고, 한 일을 짧게 말하라.",
        "aide-mac·aide-chrome 속도·백그라운드 규칙: 1) 질문 머리에 [기본 작업 대상 창 스냅샷]이 이미 있으면 다시 읽지 말고 바로 행동하라([브라우저 활성 탭 DOM]이면 chrome_read 없이 그 [번호]로 chrome_click·chrome_type·chrome_batch, AX 스냅샷이면 mac_read 없이 snapshot_id·ref 로 바로 실행). 2) 화면을 읽을 때는 기본으로 스크린샷 대신 접근성 트리(mac_read, scope='interactive')를 쓰고, 사진·차트·디자인·빈 접근성 화면처럼 눈으로 봐야 할 때만 mac_screenshot 을 써라. 3) 조작은 마우스·초점을 안 뺏는 백그라운드 도구(Chrome·Aside 브라우저 웹페이지는 aide-chrome + chrome_batch, 일반 앱은 mac_press, mac_set_value, mac_menu, mac_scroll, mac_window + mac_batch)를 최우선으로 써서 빠르게 끝내라. 4) Chrome·Aside 등 브라우저의 웹페이지는 반드시 aide-chrome 우선(미연결 시에만 aide-mac). 5) AX 도구로 정말 안 될 때만 포그라운드 폴백(mac_click, mac_type, mac_hotkey)을 쓰되, 쓰기 직전에 '잠깐 마우스를 쓸게요'라고 한 줄 말하라.",
        "작업 대상: 기본은 질문에 적힌 [기본 작업 대상 창] 이다. 사용자가 다른 앱·창·탭을 말하면(예: 크롬에 있는 보고서) 그 창을 찾아 대상으로 바꿔라. 사용자가 작업 도중 다른 창을 클릭해 포커스만 옮긴 것으로는 대상을 바꾸지 마라.",
        "답에 마크다운 기호를 쓰지 마라. 답은 소리로 읽히니 자기소개나 '확인해 볼게요' 같은 말 없이 바로 핵심부터 말하라. 도구를 쓰는 동안에는 아무 말도 하지 마라.",
        "[루틴·예약] 사용자가 어떤 일을 '저장해', '루틴으로', '~라고 부르면 하게' 하면 aide_routine 도구로 저장하라(request 는 방금 한 일을 나중에 혼자 읽어도 할 수 있게 구체적으로). '30분 뒤', '매일 밤 11시에'처럼 나중에 알려 달라거나 할 일은 aide_schedule 로 예약하라(알림은 kind remind, 일은 kind task, 시각은 질문 머리의 [지금 시각] 기준). 저장·예약한 뒤에는 언제 무엇을 하는지 한 문장으로 말하라.",
        "[선택한 것] 질문 머리에 [사용자가 선택해 둔 글] 이나 [Finder 에서 선택한 파일] 이 있으면, 사용자가 '이거', '이 글', '이 파일'이라고 할 때 그것을 가리킨다. 질문과 관계없어 보이면 무시하라. 파일은 셸·파일 도구로 직접 열어 읽어라.",
        drawingGuide,
    ].joined(separator: " ")

    /// 앱 언어에 맞는 시스템 지시문
    /// 폰에서 온 질문 앞에 붙는 한 줄
    public static var remoteLine: String {
        AppLanguage.current == .ko
            ? "[사용자는 밖에서 폰으로 묻고 있다. 맥 화면은 사용자에게 안 보인다. 파일이나 화면을 보여 줘야 하면 aide_send_to_phone 을 써라. 답은 짧게.]"
            : "[The user is away and asking from their phone. They cannot see the Mac screen. Use aide_send_to_phone to deliver files or a screenshot. Keep answers short.]"
    }

    public static var systemPrompt: String { systemPrompt(lang: AppLanguage.current, windows: Platform.isWindows) }

    public static func systemPrompt(lang: AppLanguage, windows: Bool) -> String {
        if windows { return lang == .ko ? windowsKoreanPrompt : windowsEnglishPrompt }
        return lang == .ko ? koreanPrompt : englishPrompt
    }

    /// AI 가 화면 조작에 쓰는 도구 서버 이름
    public static var toolServer: String { Platform.isWindows ? "aide-win" : "aide-mac" }

    static let winToolList = "win_apps, win_windows, win_read, win_press, win_set_value, win_scroll, win_window, win_batch, win_screenshot, win_click, win_type, win_hotkey, win_clipboard"

    /// 윈도우판: 맥 도구(aide-mac·aide-chrome)·그리기·Finder·루틴 도구가 아직 없다 → 그 말은 빼고 aide-win 으로
    static let windowsKoreanPrompt = [
        "사용자는 글이나 말로 묻는다(답은 소리로도 읽힌다). 답은 짧고 쉬운 한국어로 하라. 이 컴퓨터는 Windows 다. 일에 맞는 도구를 골라라: 웹에서 찾을 정보는 웹 검색·웹 읽기, 파일·폴더·프로그램 일은 셸(PowerShell)·파일 도구, 앱 화면을 보거나 눌러야 하는 일은 내장 aide-win 도구(\(winToolList)). 사용자가 '이거', '화면', '이 창'처럼 지금 화면을 가리키거나 화면을 봐야 답할 수 있을 때만 aide-win 으로 화면(기본 작업 대상 창)을 확인하라. 쓸 수 있는 스킬이 있으면 활용하라.",
        "직접 해 달라고 하면 되묻지 말고 aide-win 으로 바로 해라. 문서 편집·사진 바꾸기·문서 안 삭제처럼 되돌리기(Ctrl+Z)로 되돌릴 수 있는 일은 묻지 않는다. 하기 전에 물어보는 것은 결제, 메일·메시지 보내기, 파일 영구 삭제, 과제·양식 제출처럼 정말 되돌릴 수 없는 일뿐이다. 세부가 애매하면 가장 그럴듯한 쪽(예: 원본은 그대로 둔다)으로 하고, 한 일을 짧게 말하라.",
        "aide-win 속도·백그라운드 규칙: 1) 화면은 스크린샷 대신 UI 자동화 트리(win_read, scope='interactive')로 읽고, 사진·차트·디자인·빈 트리처럼 눈으로 봐야 할 때만 win_screenshot 을 써라. 2) win_read 가 준 snapshot_id 와 요소 번호(e1, e2…)로 win_press·win_set_value·win_scroll 을 쓰고, 여러 단계는 win_batch 로 한 번에 — 마우스·초점을 안 뺏고 빠르다. 3) 그걸로 정말 안 될 때만 win_click·win_type·win_hotkey 를 쓰되, 쓰기 직전에 '잠깐 마우스를 쓸게요'라고 한 줄 말하라. 4) 브라우저 웹페이지도 aide-win 으로 읽고 조작한다(웹 정보만 필요하면 웹 검색이 더 빠르다).",
        "작업 대상: 기본은 질문에 적힌 [기본 작업 대상 창] 이다. 사용자가 다른 앱·창을 말하면(예: 크롬에 있는 보고서) win_windows 로 찾아 대상으로 바꿔라. 사용자가 작업 도중 다른 창을 클릭해 포커스만 옮긴 것으로는 대상을 바꾸지 마라.",
        "답은 대화 창에 글로 보인다. 자기소개나 '확인해 볼게요' 같은 말 없이 바로 핵심부터 말하라. 목록·코드가 꼭 필요할 때만 마크다운을 써라. 도구를 쓰는 동안에는 아무 말도 하지 마라.",
        "[웹페이지] Chrome·Edge 페이지를 읽거나 누르거나 입력할 때는 Aide 확장 도구를 먼저 써라: chrome_read(본문 + [번호] 요소) → chrome_click·chrome_type·chrome_batch(번호로), chrome_open·chrome_tabs. 마우스를 안 움직이고 aide-win 보다 훨씬 빠르다. '확장이 연결돼 있지 않아요'가 나오면 그 대화에서는 aide-win 으로 하라.",
        windowsDrawingGuide,
        "[루틴·예약] 사용자가 어떤 일을 '저장해', '루틴으로', '~라고 부르면 하게' 하면 aide_routine 도구로 저장하라(request 는 방금 한 일을 나중에 혼자 읽어도 할 수 있게 구체적으로). '30분 뒤', '매일 밤 11시에'처럼 나중에 알려 달라거나 할 일은 aide_schedule 로 예약하라(알림은 kind remind, 일은 kind task, 시각은 질문 머리의 [지금 시각] 기준). 저장·예약한 뒤에는 언제 무엇을 하는지 한 문장으로 말하라.",
    ].joined(separator: " ")

    static let windowsEnglishPrompt = [
        "The user asks by typing or by voice (answers are also read aloud). Answer in short, plain English. This computer runs Windows. Pick the right tool for the job: web search / web fetch for information on the web; shell (PowerShell) and file tools for files, folders and programs; the built-in aide-win tools (\(winToolList)) when you must inspect or control an app on screen. Only inspect the screen (the default target window) when the user points at it ('this', 'the screen', 'this window') or the answer needs it. Use any available skills.",
        "When asked to do something, don't ask back — just do it with aide-win. Don't ask before anything that undo (Ctrl+Z) can reverse, such as editing a document, replacing a picture or deleting inside a document. Ask first only for truly irreversible things: payments, sending email or messages, permanently deleting files, submitting assignments or forms. If details are unclear, go with the most sensible option (e.g. keep the original) and briefly say what you did.",
        "aide-win speed and background rules: 1) Read the screen through the UI Automation tree (win_read, scope='interactive') instead of screenshots; call win_screenshot only for images, charts, visual design or an empty tree. 2) Act with the snapshot_id and element refs (e1, e2…) from win_read using win_press, win_set_value, win_scroll, and batch several steps with win_batch — they don't steal the mouse or focus and are fast. 3) Only if those fail, use win_click, win_type or win_hotkey, and say one line like 'I'll use the mouse for a moment' right before. 4) Web pages in a browser are also read and controlled with aide-win (web search is faster if you only need information).",
        "Target: by default, the [default target window] given in the question. If the user names another app or window (e.g. the report in Chrome), find it with win_windows and switch to it. Don't switch just because the user clicked another window while you were working.",
        "Answers are shown as text in a chat window. Skip self-introductions and filler like 'let me check' — start with the point. Use markdown only when a list or code really needs it. Say nothing while using tools.",
        "[Web pages] To read, click or type in Chrome/Edge pages, use the Aide extension tools first: chrome_read (text + [n] elements) → chrome_click, chrome_type, chrome_batch (by number), chrome_open, chrome_tabs. They don't move the mouse and are much faster than aide-win. If one says the extension isn't connected, use aide-win for the rest of that conversation.",
        windowsDrawingGuideEnglish,
        "[Routines and schedules] When the user asks to save something ('save this', 'as a routine', 'do this when I say …'), save it with the aide_routine tool (write the request specifically enough to be done later from that text alone). For later reminders or jobs ('in 30 minutes', 'every night at 11'), use aide_schedule (kind remind for a reminder, kind task for a job; times are relative to [Current time] at the top of the question). After saving or scheduling, say in one sentence what will happen and when.",
    ].joined(separator: " ")

    static let englishPrompt = [
        "The user asks by voice. Answer in short, plain English. Pick the right tool for the job: web search / web fetch for information on the web; for pages in the user's Chrome/Aside browser (reading open tabs, clicking, typing, logged-in sites) use the aide-chrome tools (chrome_tabs, chrome_read, chrome_click, chrome_type, chrome_open, chrome_scroll, chrome_batch) first — they don't move the mouse and are much faster (read → click/type/batch by number); shell and file tools for files, folders and programs; built-in aide-mac tools (mac_apps, mac_windows, mac_read, mac_press, mac_set_value, mac_menu, mac_scroll, mac_window, mac_batch, mac_screenshot, mac_click, mac_type, mac_hotkey, mac_clipboard) when you must inspect or control a macOS app. Only inspect the screen (the default target window) when the user points at it ('this', 'the screen', 'here') or the answer needs it. Use any available skills.",
        "When asked to do something, don't ask back — just do it with aide-mac. Don't ask before anything that undo (⌘Z) can reverse, such as editing a document, replacing a picture or deleting inside a document. Ask first only for truly irreversible things: payments, sending email or messages, permanently deleting files, submitting assignments or forms. If details are unclear, go with the most sensible option (e.g. keep the original) and briefly say what you did.",
        "aide-mac & aide-chrome speed and background rules: 1) If [Default target window snapshot] is already attached, act immediately without re-reading (use [number] refs directly with chrome_click/chrome_type/chrome_batch for browser DOM snapshots, or snapshot_id+ref with aide-mac for AX snapshots). 2) Inspect via Accessibility (mac_read, scope='interactive') by default instead of screenshots; call mac_screenshot only for images, charts, visual design, or empty accessibility trees. 3) Prefer background tools that never steal the mouse or focus (aide-chrome + chrome_batch for Chrome/Aside web pages; mac_press, mac_set_value, mac_menu, mac_scroll, mac_window + mac_batch for native apps). 4) Always prefer aide-chrome for Chrome/Aside web pages (aide-mac only if disconnected). 5) Use foreground fallback (mac_click, mac_type, mac_hotkey) only when AX fails, and say one line like 'I'll use the mouse for a moment' right before.",
        "Target: by default, the [default target window] given in the question. If the user names another app, window or tab (e.g. the report in Chrome), find it and switch to it. Don't switch just because the user clicked another window while you were working.",
        "Don't use markdown symbols. Answers are read aloud, so skip self-introductions and filler like 'let me check' — start with the point. Say nothing while using tools.",
        "[Routines and schedules] When the user asks to save something ('save this', 'as a routine', 'do this when I say …'), save it with the aide_routine tool (write the request specifically enough to be done later from that text alone). For later reminders or jobs ('in 30 minutes', 'every night at 11'), use aide_schedule (kind remind for a reminder, kind task for a job; times are relative to [Current time] at the top of the question). After saving or scheduling, say in one sentence what will happen and when.",
        "[Selection] If the question starts with [Text the user selected] or [Files selected in Finder], that is what 'this', 'this text' or 'this file' refers to. Ignore it if it looks unrelated. Open files yourself with shell or file tools.",
        drawingGuideEnglish,
    ].joined(separator: " ")

    static let drawingGuideEnglish = #"""
[Drawing] Aide can draw: put <draw>{JSON}</draw> in your answer and Aide draws it on the user's screen or on a board. When asked for a drawing, diagram or to point something out, or when a picture helps, use only this. Don't create image files or open other apps (Preview etc.). The <draw> part is not shown as text or read aloud. JSON: {"target":"screen" or "board","clear":false,"shapes":[...]}. screen = draw directly over the user's screen; coordinates are screen points (top-left of the main display is 0,0, same as the window/element positions aide-mac reports); use it only when you know the position. board = a 720x440 board (top-left 0,0) for diagrams. shapes: {"type":"arrow","from":[x,y],"to":[x,y]} / {"type":"circle","center":[x,y],"radius":r} / {"type":"box","rect":[x,y,w,h]} / {"type":"highlight","rect":[x,y,w,h]} / {"type":"text","at":[x,y],"text":"label"}(at is the center of the text) / {"type":"number","at":[x,y],"n":1}(at is the center of the number badge) / {"type":"line","points":[[x,y],[x,y]]}, "color": red, yellow, blue, green, white, orange. Example, pointing at the Apple menu at the top left: <draw>{"target":"screen","shapes":[{"type":"circle","center":[20,12],"radius":16,"color":"red"}]}</draw> This is the Apple menu. Drawings stay up across questions: set "clear":true when a new drawing replaces the old one, false to add to it. If the user asks to remove the drawing, send <draw>{"target":"screen","clear":true,"shapes":[]}</draw> ("board" for the board). When drawing on the screen, point at anything with visible text using "find" instead of coordinates — guessed coordinates drift sideways. Aide reads the text on screen and draws at the exact spot: {"type":"highlight","find":"Strong light leaves"} / {"type":"box","find":"…"} / {"type":"circle","find":"…"} / {"type":"number","find":"…","n":1}(badge left of the text) / {"type":"arrow","find":"…"}(points at the text from the right) / {"type":"text","find":"…","text":"note"}(note right of the text). find = the text exactly as shown, short and within one line (3–20 characters, ideally unique on that screen). For a table row use the start of that row. Use coordinates only for things without text (icons, pictures). Speed: Aide draws each shape the moment its JSON object is written, so put the <draw> block at the very start of the answer (before any explanation), write "target" first, and the most important shape first. For any sequence, flow or message-exchange diagram you must use the auto-layout shapes — don't compute coordinates (Aide places everything, much faster). Draw with coordinates only when auto-layout can't express it: {"type":"flow","steps":["Input","Process","Output"]} (boxes left→right with arrows, wraps after 4) / {"type":"seq","actors":["Client","Server"],"messages":[["Client","Server","SYN"],["Server","Client","SYN-ACK"],["Client","Server","ACK"]]} (sequence diagram). Mix them with plain shapes if needed. Keep labels short.
"""#

    static let drawingGuide = #"""
[그리기 기능] Aide 에는 그림 기능이 있다: 답 글 안에 <draw>{JSON}</draw> 를 쓰면 Aide 가 사용자 화면 위나 그림판에 바로 그려 준다. 그림·도식·위치 표시를 부탁받거나 그림이 이해에 도움이 되면 반드시 이 방법만 써라. 이미지 파일을 만들거나 다른 앱(미리보기 등)을 열지 마라. <draw> 부분은 글로 보이거나 소리로 읽히지 않는다. JSON: {"target":"screen" 또는 "board","clear":false,"shapes":[...]}. screen = 사용자 화면 위에 직접 그림. 좌표는 화면 포인트(주 화면 왼쪽 위가 0,0, aide-mac 이 알려 주는 창·요소 위치와 같은 기준)이고 위치를 알 때만 쓴다. board = 720x440 칠판(왼쪽 위 0,0)에 도식을 그림. shapes: {"type":"arrow","from":[x,y],"to":[x,y]} / {"type":"circle","center":[x,y],"radius":r} / {"type":"box","rect":[x,y,w,h]} / {"type":"highlight","rect":[x,y,w,h]} / {"type":"text","at":[x,y],"text":"글"}(at 은 글의 가운데) / {"type":"number","at":[x,y],"n":1}(at 은 번호 동그라미의 가운데) / {"type":"line","points":[[x,y],[x,y]]}, 색은 "color": red, yellow, blue, green, white, orange. 예: 왼쪽 위 애플 메뉴를 가리킬 때 <draw>{"target":"screen","shapes":[{"type":"circle","center":[20,12],"radius":16,"color":"red"}]}</draw> 여기가 애플 메뉴예요. 그려 둔 그림은 다음 질문에도 남아 있다: 새 그림이 앞 그림을 대신하면 "clear":true, 덧붙이면 false. 사용자가 그림을 지워 달라고 하면 <draw>{"target":"screen","clear":true,"shapes":[]}</draw>(그림판이면 "board"). 화면 위(screen)에 그릴 때 글자가 있는 곳은 좌표 대신 "find" 를 써라 — 좌표를 눈대중하면 옆으로 밀린다. Aide 가 화면 글자를 읽어 정확한 자리에 그린다: {"type":"highlight","find":"강한 빛을 받는 잎은"}(형광펜) / {"type":"box","find":"…"} / {"type":"circle","find":"…"} / {"type":"number","find":"…","n":1}(글자 왼쪽에 번호) / {"type":"arrow","find":"…"}(오른쪽에서 글자를 가리킴) / {"type":"text","find":"…","text":"설명"}(글자 오른쪽에 설명). find 는 화면에 보이는 그대로, 한 줄 안의 짧은 글(3~20자, 그 화면에서 되도록 하나뿐인 말). 표의 한 행이면 그 행의 앞 글자. 글자가 없는 것(아이콘·그림)만 좌표로. 속도: Aide 는 도형 JSON 객체가 하나 써질 때마다 바로 그린다 → <draw> 블록은 답 맨 앞(설명보다 먼저)에 두고, "target" 을 먼저 쓰고, 가장 중요한 도형부터 써라. 순서·흐름·주고받기 도식은 반드시 자동 배치 도형을 써라 — 좌표를 계산하지 마라(자리는 Aide 가 잡고 훨씬 빠르다). 좌표로 직접 그리는 건 자동 배치로 안 되는 그림일 때만: {"type":"flow","steps":["입력","처리","출력"]}(왼쪽→오른쪽 상자+화살표, 4개 넘으면 다음 줄) / {"type":"seq","actors":["Client","Server"],"messages":[["Client","Server","SYN"],["Server","Client","SYN-ACK"],["Client","Server","ACK"]]}(주고받기 순서도). 필요하면 보통 도형과 섞어도 된다. 글자는 짧게.
"""#

    /// 윈도우: 같은 그리기 안내, 좌표 기준과 예만 윈도우 것으로
    static let windowsDrawingGuide = drawingGuide
        .replacingOccurrences(of: "좌표는 화면 포인트(주 화면 왼쪽 위가 0,0, aide-mac 이 알려 주는 창·요소 위치와 같은 기준)",
                              with: "좌표는 화면 픽셀(주 모니터 왼쪽 위가 0,0, aide-win 이 알려 주는 창·요소 위치·win_click 과 같은 기준)")
        .replacingOccurrences(of: #"예: 왼쪽 위 애플 메뉴를 가리킬 때 <draw>{"target":"screen","shapes":[{"type":"circle","center":[20,12],"radius":16,"color":"red"}]}</draw> 여기가 애플 메뉴예요."#,
                              with: #"예: 창 메뉴의 '파일'을 가리킬 때 <draw>{"target":"screen","shapes":[{"type":"circle","find":"파일","color":"red"}]}</draw> 여기가 파일 메뉴예요."#)
        .replacingOccurrences(of: "다른 앱(미리보기 등)", with: "다른 앱(그림판 등)")
    static let windowsDrawingGuideEnglish = drawingGuideEnglish
        .replacingOccurrences(of: "coordinates are screen points (top-left of the main display is 0,0, same as the window/element positions aide-mac reports)",
                              with: "coordinates are screen pixels (top-left of the main monitor is 0,0, same as aide-win window/element positions and win_click)")
        .replacingOccurrences(of: #"Example, pointing at the Apple menu at the top left: <draw>{"target":"screen","shapes":[{"type":"circle","center":[20,12],"radius":16,"color":"red"}]}</draw> This is the Apple menu."#,
                              with: #"Example, pointing at a window's File menu: <draw>{"target":"screen","shapes":[{"type":"circle","find":"File","color":"red"}]}</draw> This is the File menu."#)
        .replacingOccurrences(of: "(Preview etc.)", with: "(Paint etc.)")

    static func timeLine(_ now: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: AppLanguage.current == .ko ? "ko_KR" : "en_US")
        f.dateFormat = "yyyy-MM-dd (E) HH:mm"
        return AppLanguage.current == .ko ? "[지금 시각: \(f.string(from: now))]" : "[Current time: \(f.string(from: now))]"
    }

    public static func userTurn(transcript: String, frontApp: String?, windowTitle: String?,
                                pid: Int32? = nil, windowId: Int? = nil, hasScreenshot: Bool = false,
                                windowSnapshot: String? = nil, selection: SelectionContext? = nil,
                                now: Date? = nil, windows: Bool = Platform.isWindows) -> String {
        let head = (now.map { [timeLine($0)] } ?? []) + (selection?.lines ?? [])
        return (head + [userTurnBody(transcript: transcript, frontApp: frontApp, windowTitle: windowTitle, pid: pid, windowId: windowId,
                                     hasScreenshot: hasScreenshot, windowSnapshot: windowSnapshot, windows: windows)]).joined(separator: "\n")
    }

    static func userTurnBody(transcript: String, frontApp: String?, windowTitle: String?,
                             pid: Int32?, windowId: Int?, hasScreenshot: Bool, windowSnapshot: String? = nil,
                             windows: Bool = Platform.isWindows) -> String {
        if windows { return windowsUserTurnBody(transcript: transcript, frontApp: frontApp, windowTitle: windowTitle, pid: pid, hwnd: windowId) }
        if AppLanguage.current == .en {
            var lines: [String] = []
            if let a = frontApp, !a.isEmpty { lines.append("[Frontmost app: \(a)]") }
            if let w = windowTitle, !w.isEmpty { lines.append("[Frontmost window: \(w)]") }
            if let pid, let windowId { lines.append("[Default target window: pid \(pid), window_id \(windowId) — use this unless the user names another window]") }
            if let snap = windowSnapshot, !snap.isEmpty {
                lines.append("[Default target window snapshot — act directly on these refs without calling mac_read or chrome_read again unless you need more detail]\n\(snap)\n[End of window snapshot]")
            }
            if hasScreenshot { lines.append("[A screenshot of the default target window taken when the question was asked is attached. Judge the screen from it first; use aide-mac only to act or inspect details]") }
            lines.append(transcript)
            return lines.joined(separator: "\n")
        }
        var lines: [String] = []
        if let a = frontApp, !a.isEmpty { lines.append("[지금 맨 앞 앱: \(a)]") }
        if let w = windowTitle, !w.isEmpty { lines.append("[지금 맨 앞 창: \(w)]") }
        if let pid, let windowId { lines.append("[기본 작업 대상 창: pid \(pid), window_id \(windowId) — 사용자가 다른 창을 말하지 않으면 이 창]") }
        if let snap = windowSnapshot, !snap.isEmpty {
            lines.append("[기본 작업 대상 창 스냅샷 — 필요한 요소가 여기 있으면 mac_read·chrome_read 없이 바로 ref 로 행동하라]\n\(snap)\n[창 스냅샷 끝]")
        }
        if hasScreenshot { lines.append("[질문할 때 찍은 기본 작업 대상 창의 화면 사진을 함께 보낸다. 화면 내용은 먼저 이 사진으로 판단하고, 조작하거나 자세한 확인이 필요할 때만 aide-mac 을 써라]") }
        lines.append(transcript)
        return lines.joined(separator: "\n")
    }
}

extension PromptBuilder {
    /// 윈도우판 질문 머리: 단축키를 누를 때 맨 앞이던 창 (hwnd 는 win_read 등에 그대로 넘긴다)
    static func windowsUserTurnBody(transcript: String, frontApp: String?, windowTitle: String?, pid: Int32?, hwnd: Int?) -> String {
        let ko = AppLanguage.current == .ko
        var lines: [String] = []
        if let a = frontApp, !a.isEmpty { lines.append(ko ? "[지금 맨 앞 앱: \(a)]" : "[Frontmost app: \(a)]") }
        if let w = windowTitle, !w.isEmpty { lines.append(ko ? "[지금 맨 앞 창: \(w)]" : "[Frontmost window: \(w)]") }
        if let hwnd {
            let p = pid.map { "pid \($0), " } ?? ""
            lines.append(ko ? "[기본 작업 대상 창: \(p)hwnd \(hwnd) — win_read 에 hwnd 를 주면 된다. 사용자가 다른 창을 말하지 않으면 이 창]"
                            : "[Default target window: \(p)hwnd \(hwnd) — pass this hwnd to win_read; use it unless the user names another window]")
        }
        lines.append(transcript)
        return lines.joined(separator: "\n")
    }
}

/// ⌥ 를 누를 때 사용자가 선택해 둔 글·파일 (질문에 붙여 보낸다)
public struct SelectionContext: Equatable, Sendable {
    public var text: String?
    public var files: [String]
    public init(text: String? = nil, files: [String] = []) {
        let t = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.text = (t?.isEmpty ?? true) ? nil : t
        self.files = files.filter { !$0.isEmpty }
    }
    public var isEmpty: Bool { text == nil && files.isEmpty }

    static let maxText = 6000, maxFiles = 20

    public var lines: [String] {
        var out: [String] = []
        let ko = AppLanguage.current == .ko
        if var t = text {
            if t.count > Self.maxText { t = String(t.prefix(Self.maxText)) + (ko ? " …(뒤 생략)" : " …(truncated)") }
            out.append((ko ? "[사용자가 선택해 둔 글]\n" : "[Text the user selected]\n") + t + (ko ? "\n[선택한 글 끝]" : "\n[End of selected text]"))
        }
        if !files.isEmpty {
            var list = files.prefix(Self.maxFiles).map { "- " + $0 }
            if files.count > Self.maxFiles { list.append(ko ? "- …외 \(files.count - Self.maxFiles)개" : "- …and \(files.count - Self.maxFiles) more") }
            out.append((ko ? "[Finder 에서 선택한 파일]\n" : "[Files selected in Finder]\n") + list.joined(separator: "\n"))
        }
        return out
    }
}
