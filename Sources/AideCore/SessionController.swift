import Foundation

@MainActor
public final class SessionController: ObservableObject {
    @Published public private(set) var phase: BubblePhase = .hidden
    @Published public private(set) var userText = ""
    @Published public private(set) var answerText = ""
    /// ⌥⌘ 텍스트 모드 창이 열려 있음 (자동으로 닫지 않고 ✕ 로만 닫는다)
    @Published public private(set) var textMode = false
    /// answerText 가 AI 답이 아니라 안내 문구일 때 (음성 모드에서 한 줄로 보여 준다)
    @Published public private(set) var isNotice = false
    /// 새 대화를 시작했을 때 (대화방 만들기)
    public var onNewConversation: (() -> Void)?

    private var makeBackend: () -> AgentBackend
    private let speaker: Speaker
    private let speakAnswers: () -> Bool
    private let now: () -> Date
    private let saveSession: (String?) -> Void
    private var gotSession = false        // 이 백엔드가 대화 ID 를 알려 줬는지

    private var backend: AgentBackend?
    private var backendDead = false
    private var turnInFlight = false
    private var ignoreUntilFinish = 0       // 중단한 턴의 늦은 이벤트를 버리기 위한 카운터
    private var lastActivity: Date?
    private var replaceOnNextDelta = false
    private var rawAnswer = ""             // <draw> 블록이 들어 있는 원래 답
    private var drawExtractor = DrawExtractor()
    /// 그림 명령이 완성될 때마다 (화면/칠판에 그리기)
    public var onDraw: ((DrawCommand) -> Void)?
    /// 대화 기록용: 사용자가 보낸 말 / 끝난(또는 멈춘) 답
    public var onUserTurn: ((String) -> Void)?
    public var onAnswer: ((String) -> Void)?
    /// 말로 물은 턴의 답이 끝났을 때 (되물었으면 바로 대답을 듣기 위해)
    public var onVoiceAnswer: ((String) -> Void)?
    /// 한 턴이 끝났을 때 (완료·오류·멈춤) — 에이전트 커서 숨김 등
    public var onTurnEnded: (() -> Void)?
    /// 새 질문·멈춤·닫기 때 그림 지우기
    public var onClearDrawings: (() -> Void)?
    /// 저장된 루틴 (말이 루틴 이름이면 저장된 요청을 보낸다)
    public var routines: () -> [Routine] = { [] }
    /// 무언가를 바꾸는 도구를 쓴 턴이 끝났을 때 (요청, 한 일, 답) — "최근 한 일" 기록
    public var onActions: ((String, [String], String) -> Void)?
    private var turnRequest = ""
    private var turnActions: [String] = []
    private var spokenCount = 0          // 현재 메시지에서 이미 읽은 문장 수
    private var currentTurnTyped = false   // 텍스트로 물은 턴은 소리 내어 읽지 않는다

    public var isBusy: Bool { turnInFlight }

    /// 폰에서 온 턴의 id (이 동안 맥은 소리·말풍선 없이 조용히 일한다)
    public private(set) var remoteTurnId: String?
    /// 마지막 턴이 폰 턴이면 끝난 뒤에도 맥 말풍선을 띄우지 않는다 (다음 맥 턴에서 풀림)
    @Published public private(set) var silentTurn = false
    /// 폰으로 보낼 진행 상황 (상태·답 조각·끝·오류)
    public var onRemoteEvent: ((RemoteMessage) -> Void)?
    private var lastRemoteDelta = ""
    private var remoteFromPhone = true

    public init(makeBackend: @escaping () -> AgentBackend, speaker: Speaker,
                speakAnswers: @escaping () -> Bool, now: @escaping () -> Date = Date.init,
                saveSession: @escaping (String?) -> Void = { _ in }) {
        self.makeBackend = makeBackend
        self.speaker = speaker
        self.speakAnswers = speakAnswers
        self.now = now
        self.saveSession = saveSession
    }

    /// 손을 떼고 듣는 중 (짧게 눌러 시작) — 끝내는 법을 화면에 알려 준다
    public private(set) var handsFree = false
    /// 듣는 동안 아직 받아쓴 말이 없을 때의 안내
    public var listeningHint: String {
        handsFree ? L("듣는 중 · \(AideSettings.holdKey.label) 를 다시 누르면 보내요", "Listening · press \(AideSettings.holdKey.label) again to send") : L("듣는 중…", "Listening…")
    }

    public func warmUp() { _ = ensureBackend() }

    /// 듣기 시작. 그려 둔 그림은 남긴다 — 그림을 보면서 이어서 묻는 일이 많다 (지우기: ✕ 그림 지우기·Esc·AI 가 clear)
    public func listeningStarted(handsFree: Bool = false) {
        self.handsFree = handsFree
        silentTurn = false
        speaker.stop()
        interruptIfBusy()
        userText = ""
        answerText = ""
        phase = .listening
    }

    /// ⌥⌘ 텍스트 모드 시작
    public func startTyping() {
        silentTurn = false
        speaker.stop()
        interruptIfBusy()
        userText = ""
        answerText = ""
        textMode = true
        phase = .typing
    }

    /// 할 일이 없을 때의 상태: 텍스트 창이 열려 있으면 입력 대기, 아니면 숨김 (텍스트 창은 ✕ 로만 닫힌다)
    private var restingPhase: BubblePhase { textMode ? .typing : .hidden }

    /// 로고를 눌러 텍스트 창 열기 — 하던 답은 그대로 둔다
    public func openTextMode() {
        silentTurn = false
        textMode = true
        if phase == .hidden { phase = .typing }
    }

    /// 텍스트 모드 창 닫기 (✕). 일하는 중이면 멈춘다.
    public func closeTextMode() {
        onClearDrawings?()
        speaker.stop()
        interruptIfBusy()
        textMode = false
        phase = .hidden
    }

    public func cancelTyping() { closeTextMode() }

    /// 텍스트 창 → 음성 모드 물방울로 줄이기. 닫기와 달리 하던 일·읽기는 그대로 둔다.
    public func minimizeTextMode() {
        textMode = false
        if phase == .typing { phase = .hidden }
    }

    public func submitTyped(_ text: String, frontApp: String?, windowTitle: String?, pid: Int32? = nil, windowId: Int? = nil,
                            screenshot: URL? = nil, windowSnapshot: String? = nil, selection: SelectionContext? = nil) {
        send(text, typed: true, frontApp: frontApp, windowTitle: windowTitle, pid: pid, windowId: windowId, screenshot: screenshot,
             windowSnapshot: windowSnapshot, selection: selection)
    }

    /// 사용자가 말하지 않은 지시를 보낸다 (예약된 작업, 되돌리기). 화면에는 shownAs 로 보인다. 답은 음성 턴처럼 읽는다.
    public func runInstruction(_ prompt: String, shownAs: String, frontApp: String? = nil, windowTitle: String? = nil,
                               pid: Int32? = nil, windowId: Int? = nil) {
        send(prompt, typed: false, frontApp: frontApp, windowTitle: windowTitle, pid: pid, windowId: windowId, screenshot: nil,
             display: shownAs)
    }

    /// 폰에서 온 질문. 맥이 다른 일을 하고 있으면 끊지 않고 false (폰에 busy).
    @discardableResult
    /// fromPhone: false 면 윈도우·리눅스 껍데기(같은 컴퓨터) — "밖에서 폰으로" 안내를 붙이지 않는다
    public func submitRemote(id: String, text: String, spoken: Bool, fromPhone: Bool = true,
                             frontApp: String? = nil, windowTitle: String? = nil, pid: Int32? = nil, windowId: Int? = nil,
                             display: String? = nil) -> Bool {
        guard !turnInFlight else { return false }
        remoteFromPhone = fromPhone
        send(text, typed: true, frontApp: frontApp, windowTitle: windowTitle, pid: pid, windowId: windowId, screenshot: nil,
             display: display, remote: id)
        return true
    }

    public func partialTranscript(_ text: String) {
        guard phase == .listening else { return }
        userText = text
    }

    public func finalTranscript(_ text: String, frontApp: String?, windowTitle: String?, pid: Int32? = nil, windowId: Int? = nil,
                                screenshot: URL? = nil, windowSnapshot: String? = nil, selection: SelectionContext? = nil) {
        send(text, typed: false, frontApp: frontApp, windowTitle: windowTitle, pid: pid, windowId: windowId, screenshot: screenshot,
             windowSnapshot: windowSnapshot, selection: selection)
    }

    private func send(_ text: String, typed: Bool, frontApp: String?, windowTitle: String?, pid: Int32?, windowId: Int?,
                      screenshot: URL?, windowSnapshot: String? = nil, selection: SelectionContext? = nil, display: String? = nil,
                      remote: String? = nil) {
        interruptIfBusy()   // 답하는 중에 새로 물으면 앞 답은 멈춘다
        remoteTurnId = remote
        silentTurn = remote != nil
        lastRemoteDelta = ""
        currentTurnTyped = typed
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var shown = display ?? t
        if display == nil, let r = Routines.match(t, in: routines()) {
            t = Routines.prompt(for: r)
            shown = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        userText = shown
        guard !t.isEmpty else {
            // 말로 했는데 아무것도 못 받아 적었으면 조용히 사라지지 말고 알려 준다
            if let r = remote { endRemote(.error(id: r, message: L("빈 질문이에요.", "The question was empty."))) }
            if typed { phase = textMode ? .typing : .hidden } else { fail(L("못 알아들었어요. \(AideSettings.holdKey.label) 를 누른 채 다시 말해 주세요.", "I didn't catch that. Hold \(AideSettings.holdKey.label) and try again.")) }
            return
        }

        if display == nil, NewConversationCommand.matches(t) {
            newConversation()
            answerText = L("새 대화를 시작했어요.", "Started a new conversation.")
            isNotice = true
            phase = .answered
            if speakAnswers(), !typed { speaker.speak(answerText) }
            if let r = remote { endRemote(.done(id: r, text: answerText)) }
            return
        }

        lastActivity = now()

        guard let b = ensureBackend() else {
            if let r = remote { endRemote(.error(id: r, message: L("AI 에 연결하지 못했어요.", "Couldn't reach the AI."))) }
            return
        }
        onUserTurn?(shown)
        turnRequest = shown
        turnActions = []
        isNotice = false
        answerText = ""
        rawAnswer = ""
        drawExtractor.reset()   // 그림은 지우지 않는다 (새 그림이 바꾸려면 AI 가 "clear":true)
        replaceOnNextDelta = false
        spokenCount = 0
        do {
            let turn = remote == nil || !remoteFromPhone ? t : PromptBuilder.remoteLine + "\n" + t
            try b.send(PromptBuilder.userTurn(transcript: turn, frontApp: frontApp, windowTitle: windowTitle, pid: pid, windowId: windowId,
                                              hasScreenshot: screenshot != nil, windowSnapshot: windowSnapshot, selection: selection, now: now()), image: screenshot)
            turnInFlight = true
            phase = .thinking
            if let r = remote { onRemoteEvent?(.status(id: r, phase: "thinking")) }
        } catch {
            fail(error.localizedDescription)
        }
    }

    /// 안내 문구를 답처럼 보여 준다 (설치 완료 등)
    public func showMessage(_ text: String) {
        answerText = text
        isNotice = true
        phase = .answered
    }

    /// 권한·마이크 문제 등을 창에 한 줄로
    public func showError(_ message: String) { fail(message) }

    /// 듣던 중 타이핑으로 판정되어 취소
    public func cancelListening() {
        guard phase == .listening else { return }
        userText = ""
        phase = restingPhase
    }

    public func escapePressed() {
        guard turnInFlight else { return }
        speaker.stop()
        interruptIfBusy()
        phase = answerText.isEmpty ? restingPhase : .answered
    }

    /// 메뉴 "새 대화": 저장된 대화 ID 를 지우고 새로 시작
    public func newConversation() {
        interruptIfBusy()
        onNewConversation?()
        saveSession(nil)
        resetBackend()
        _ = ensureBackend()
    }

    /// 앱 종료 시 CLI 프로세스를 남기지 않는다
    public func shutdown() {
        speaker.stop()
        resetBackend()
    }

    public func replaceBackendFactory(_ make: @escaping () -> AgentBackend) {
        makeBackend = make
        // 모델·AI 를 바꿔도 대화는 이어 간다 (새 백엔드가 저장된 ID 로 이어 붙인다)
        interruptIfBusy()
        resetBackend()
        _ = ensureBackend()
    }

    // MARK: - 내부

    private func interruptIfBusy() {
        guard turnInFlight, let b = backend else { return }
        if !answerText.isEmpty { onAnswer?(answerText + L(" (중단됨)", " (stopped)")) }
        recordActions(answer: answerText + L(" (중단됨)", " (stopped)"))
        onTurnEnded?()
        if let r = remoteTurnId { endRemote(.error(id: r, message: remoteFromPhone ? L("맥에서 멈췄어요.", "Stopped on the Mac.") : L("멈췄어요.", "Stopped."))) }
        turnInFlight = false
        if b.interruptEndsProcess {
            // 죽어 가는 프로세스에 다음 질문을 쓰면 그 질문도 "interrupted" 로 날아간다 → 버리고 다음엔 새로 (저장된 대화 ID 로 이어 붙음)
            b.stop()
            backend = nil
            ignoreUntilFinish = 0
            return
        }
        ignoreUntilFinish += 1
        b.interrupt()
    }

    private func ensureBackend() -> AgentBackend? {
        if let b = backend, !backendDead { return b }
        backend?.stop()
        let b = makeBackend()
        b.onEvent = { [weak self, weak b] e in
            guard let self, let b, b === self.backend else { return }
            self.handle(e)
        }
        backend = b
        backendDead = false
        gotSession = false
        ignoreUntilFinish = 0
        do { try b.start() } catch { backendDead = true; fail(error.localizedDescription); return nil }
        return b
    }

    private func resetBackend() {
        backend?.stop()
        backend = nil
        backendDead = false
        turnInFlight = false
        ignoreUntilFinish = 0
    }

    /// 이번 턴에 무언가를 바꿨으면 기록으로 넘긴다 (한 번만)
    private func recordActions(answer: String) {
        guard !turnActions.isEmpty else { return }
        onActions?(turnRequest, turnActions, answer)
        turnActions = []
    }

    private func fail(_ message: String) {
        if let r = remoteTurnId { endRemote(.error(id: r, message: message)) }
        turnInFlight = false
        phase = .error(message)
    }

    /// 완성된 문장이 생기는 대로 이어서 읽는다 (답 전체)
    /// 폰 턴을 끝낸다 (끝 알림은 한 번만)
    private func endRemote(_ last: RemoteMessage) {
        guard remoteTurnId != nil else { return }
        remoteTurnId = nil
        onRemoteEvent?(last)
    }

    private func speakNew(_ sentences: [String]) {
        guard remoteTurnId == nil else { return }   // 폰 턴은 맥에서 소리 내지 않는다
        guard speakAnswers() else { return }   // 글로 물은 것도 읽는다 (끄려면 창의 음소거 버튼·메뉴 "답 읽어 주기")
        while spokenCount < sentences.count {
            speaker.speak(sentences[spokenCount])
            spokenCount += 1
        }
    }

    private func handle(_ e: AgentEvent) {
        if case .session(let id) = e {
            gotSession = true
            saveSession(id)
            return
        }
        if case .exited = e {
            // 대화 ID 를 받기도 전에 꺼졌으면 이어 붙이기가 잘못된 것 → 다음엔 새로 시작
            if !gotSession { saveSession(nil) }
            backendDead = true
            ignoreUntilFinish = 0
            if turnInFlight { recordActions(answer: ""); fail(L("AI 연결이 끊겼어요. 다시 말하면 새로 연결해요.", "Lost the AI connection. Ask again to reconnect.")); onTurnEnded?() }
            return
        }
        if ignoreUntilFinish > 0 {
            switch e {
            case .turnFinished, .error: ignoreUntilFinish -= 1
            default: break
            }
            return
        }
        guard turnInFlight else { return }
        lastActivity = now()
        switch e {
        case .messageStarted:
            replaceOnNextDelta = true
        case .textDelta(let s):
            if replaceOnNextDelta { rawAnswer = s; replaceOnNextDelta = false; spokenCount = 0; drawExtractor.reset() } else { rawAnswer += s }
            let (visible, commands) = drawExtractor.process(rawAnswer)
            answerText = visible
            commands.forEach { onDraw?($0) }
            speakNew(SpokenText.completeSentences(answerText))
            if let r = remoteTurnId, answerText != lastRemoteDelta {
                lastRemoteDelta = answerText
                onRemoteEvent?(.delta(id: r, text: answerText))
            }
        case .toolUse(let name, let detail):
            let next: BubblePhase = ToolKind.classify(name) == .look ? .looking : .working
            if let r = remoteTurnId, next != phase { onRemoteEvent?(.status(id: r, phase: next == .looking ? "looking" : "working")) }
            phase = next
            if ActionLog.isAction(name) { turnActions.append(ActionLog.describe(name, detail: detail)) }
        case .turnFinished:
            turnInFlight = false
            phase = .answered
            if !answerText.isEmpty { onAnswer?(answerText) }
            recordActions(answer: answerText)
            onTurnEnded?()
            speakNew(SpokenText.allSentences(answerText))
            if let r = remoteTurnId { endRemote(.done(id: r, text: answerText)); return }
            if !currentTurnTyped, !textMode, !answerText.isEmpty { onVoiceAnswer?(answerText) }
        case .error(let m):
            backendDead = true
            recordActions(answer: m)
            fail(m)
            onTurnEnded?()
        case .exited, .session:
            break
        }
    }
}
