import Foundation

/// 호출어("하이 에이드") 감지 결과
public struct WakeWordMatch: Equatable, Sendable {
    /// 호출어 뒤에 이어진 질문 텍스트 (호출어만 말했으면 빈 문자열)
    public let remainder: String
    /// 원문에서 호출어(뒤의 호격 조사·구두점 포함)가 끝나는 위치
    public let endIndex: String.Index
}

/// 한국어·영어 음성 인식 결과에서 "하이 에이드" 호출어를 찾고, 뒤따르는 질문을 분리한다.
/// - 단어 경계를 확인해 일반 문장 속 오탐(예: "하이웨이 드라이브")을 막는다.
/// - 여러 번 나오면 마지막 호출어를 기준으로 삼는다(재호출 시 앞부분 중복 제거).
public enum WakeWordMatcher {
    /// Apple SFSpeechRecognizer 에 넘길 힌트 문구
    public static let contextualStrings: [String] = [
        "하이 에이드", "하이에이드", "하이 에이드야", "에이드", "Aide", "Hi Aide", "Hey Aide",
    ]

    /// 한국어 호출어 변형 (공백·구두점 제거 기준)
    /// SFSpeechRecognizer(ko-KR) 이 외래어 "하이 에이드"를 들을 때 흔히 내는 발음 변형 포함
    private static let koreanPatterns: [String] = {
        let prefixes = ["하이", "헤이", "하위"]
        let suffixes = ["에이드", "에이트", "에이든", "에이도", "에이즈", "에이디", "에잇",
                        "애이드", "예이드", "웨이드", "레이드", "헤이드"]
        var list: [String] = []
        for p in prefixes {
            for s in suffixes { list.append(p + s) }
        }
        // 'ㅎ' 약화("아이 에이드" 계열)는 핵심 변형만 허용해 오탐 방지
        for s in ["에이드", "에이트", "에이든", "에이디", "애이드"] {
            list.append("아이" + s)
        }
        // 긴 패턴 우선 (예: "에이든" vs 짧은 것)
        return list.sorted { $0.count > $1.count }
    }()

    /// 영어 인식 변형 (소문자, 공백·구두점 제거 기준)
    private static let englishPatterns: [String] = [
        "highaide", "highaid", "heyaide", "heyaid", "hiaide", "hiaid",
        "heyade", "hiade", "heyayed", "hiayed", "heyaed", "hayaide", "heyaida", "hiaida",
    ]

    private static let separators: Set<Character> = Set(" \t\n\r,.!?:;~·…-—()[]\"'。，！？")
    private static let vocatives: Set<Character> = ["야", "아"]
    private static let looseParticles: Set<Character> = ["야", "아", "가", "는", "은", "도", "를", "을", "의"]
    private static let looseKoreanPrefixes: [String] = {
        let base = koreanPatterns + ["하의에이드", "하의에이트", "하의에이든", "하이웨이드", "하이에이"]
        return Array(Set(base)).sorted { $0.count > $1.count }
    }()
    private static let incompleteWakeOnly: Set<String> = [
        "하이", "하이에", "하이에이", "하의", "하의에", "하의에이", "헤이에", "헤이에이", "아이에", "아이에이",
    ]

    private struct MappedChar {
        let char: Character
        let start: String.Index
        let end: String.Index
        let precededByBreak: Bool
        let followedByBreak: Bool
    }

    public static func match(_ text: String) -> WakeWordMatch? {
        guard !text.isEmpty else { return nil }

        // 공백·구두점을 건너뛰며 원문 인덱스와 경계 정보를 보존한다
        var mapped: [MappedChar] = []
        mapped.reserveCapacity(text.count)
        var i = text.startIndex
        var hadBreakBefore = true
        while i < text.endIndex {
            let next = text.index(after: i)
            let c = text[i]
            if c.isWhitespace || separators.contains(c) {
                hadBreakBefore = true
                if !mapped.isEmpty {
                    let last = mapped.removeLast()
                    mapped.append(MappedChar(char: last.char, start: last.start, end: last.end,
                                             precededByBreak: last.precededByBreak, followedByBreak: true))
                }
            } else {
                let lowered = c.isASCII ? Character(c.lowercased()) : c
                mapped.append(MappedChar(char: lowered, start: i, end: next,
                                         precededByBreak: hadBreakBefore, followedByBreak: false))
                hadBreakBefore = false
            }
            i = next
        }
        if !mapped.isEmpty {
            let last = mapped.removeLast()
            mapped.append(MappedChar(char: last.char, start: last.start, end: last.end,
                                     precededByBreak: last.precededByBreak, followedByBreak: true))
        }
        guard !mapped.isEmpty else { return nil }

        let allPatterns = koreanPatterns + englishPatterns
        var bestMatchEnd: Int?       // mapped 내 끝 인덱스 (배타)
        var bestTextEnd: String.Index?

        for startPos in 0..<mapped.count {
            // 호출어 앞은 문장 시작이거나 공백/구두점이어야 한다
            guard mapped[startPos].precededByBreak else { continue }
            for pattern in allPatterns {
                let len = pattern.count
                let endPos = startPos + len
                guard endPos <= mapped.count else { continue }
                if !matches(mapped, at: startPos, pattern: pattern) { continue }

                // 호출어 끝 경계 확인:
                // 1) 바로 뒤에 공백·구두점·문자열 끝이 오거나
                // 2) 한국어 호격 조사("야"/"아") 뒤에 공백·구두점·문자열 끝이 오는 경우
                var finalEndPos = endPos
                var validEnd = mapped[endPos - 1].followedByBreak
                if !validEnd, endPos < mapped.count, vocatives.contains(mapped[endPos].char), mapped[endPos].followedByBreak {
                    finalEndPos = endPos + 1
                    validEnd = true
                }
                guard validEnd else { continue }

                // 같은 위치에서 더 긴 패턴이 이미 잡혔으면 유지, 더 뒤쪽 호출어면 갱신
                if bestMatchEnd == nil || finalEndPos > bestMatchEnd! {
                    bestMatchEnd = finalEndPos
                    bestTextEnd = mapped[finalEndPos - 1].end
                }
            }
        }

        guard let endIdx = bestTextEnd else { return nil }
        let rawTail = String(text[endIdx...])
        let cleaned = trimLeadingSeparators(rawTail)
        return WakeWordMatch(remainder: cleaned, endIndex: endIdx)
    }

    private static func matches(_ mapped: [MappedChar], at start: Int, pattern: String) -> Bool {
        var idx = start
        for ch in pattern {
            if mapped[idx].char != ch { return false }
            idx += 1
        }
        return true
    }

    private static func trimLeadingSeparators(_ s: String) -> String {
        var i = s.startIndex
        while i < s.endIndex, s[i].isWhitespace || separators.contains(s[i]) {
            i = s.index(after: i)
        }
        return String(s[i...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 이미 호출어가 감지된 뒤, 인식기가 앞부분 호출어를 약간 다르게 고쳐 쓴 경우("하이에이드가 …", "하의 에이드 …")만
    /// 앞부분을 떼어낸다. 완전히 새 문장으로 초기화된 경우(예: 2초 침묵 뒤 "지금 몇 시야")에는 nil 을 돌려준다.
    public static func stripLooseWakePrefix(_ text: String) -> String? {
        guard !text.isEmpty else { return nil }
        var mapped: [MappedChar] = []
        mapped.reserveCapacity(text.count)
        var i = text.startIndex
        var hadBreakBefore = true
        while i < text.endIndex {
            let next = text.index(after: i)
            let c = text[i]
            if c.isWhitespace || separators.contains(c) {
                hadBreakBefore = true
                if !mapped.isEmpty {
                    let last = mapped.removeLast()
                    mapped.append(MappedChar(char: last.char, start: last.start, end: last.end,
                                             precededByBreak: last.precededByBreak, followedByBreak: true))
                }
            } else {
                let lowered = c.isASCII ? Character(c.lowercased()) : c
                mapped.append(MappedChar(char: lowered, start: i, end: next,
                                         precededByBreak: hadBreakBefore, followedByBreak: false))
                hadBreakBefore = false
            }
            i = next
        }
        if !mapped.isEmpty {
            let last = mapped.removeLast()
            mapped.append(MappedChar(char: last.char, start: last.start, end: last.end,
                                     precededByBreak: last.precededByBreak, followedByBreak: true))
        }
        guard !mapped.isEmpty else { return nil }

        let squashed = String(mapped.map(\.char))
        if incompleteWakeOnly.contains(squashed) { return "" }

        for pattern in looseKoreanPrefixes {
            let len = pattern.count
            guard mapped.count >= len, matches(mapped, at: 0, pattern: pattern) else { continue }
            var endPos = len
            if endPos == mapped.count { return "" }
            if mapped[endPos - 1].followedByBreak {
                return trimLeadingSeparators(String(text[mapped[endPos - 1].end...]))
            }
            if looseParticles.contains(mapped[endPos].char) && mapped[endPos].followedByBreak {
                endPos += 1
                return trimLeadingSeparators(String(text[mapped[endPos - 1].end...]))
            }
        }
        return nil
    }
}

/// 호출어 감지 → 질문 수집 → 자동 전송 상태 머신 (시간 주입, 테스트 가능)
public enum WakeAction: Equatable, Sendable {
    /// 호출어 감지됨 (한 호흡으로 이어진 초기 질문 포함)
    case triggered(initialQuestion: String)
    /// 듣는 중 실시간 질문 갱신
    case partialQuestion(String)
    /// 말 끝남 → AI 에 질문 전송
    case submit(String)
    /// 호출어만 부르고 아무 말 없이 시간 초과 → 조용히 취소
    case timeoutCancelled
    /// 수집 중 인식 세션이 일찍 끝났으나 아직 질문 전 → 새 인식 세션으로 이어 듣기
    case restartCaptureRecognition
}

public struct WakeSessionStateMachine: Sendable {
    public struct Config: Equatable, Sendable {
        /// 질문 뒤 침묵이 이 시간 넘으면 자동 전송
        public var silenceSubmitDelay: TimeInterval
        /// 호출어만 부르고 말이 없을 때 자동 취소 시간
        public var emptyTimeout: TimeInterval
        /// 최대 수집 시간 (시끄러운 환경 안전장치)
        public var maxCaptureDuration: TimeInterval
        /// 전송/취소 직후 잔여 인식 결과로 재호출되는 것 방지
        public var cooldown: TimeInterval
        /// 호출 알림음(Tink) 직후 오디오 레벨 무시 시간
        public var triggerGrace: TimeInterval
        /// 수집 중 말소리로 볼 RMS 기준 (ASR 중간 침묵 시 끊김 방지)
        public var speechLevelThreshold: Float

        public init(silenceSubmitDelay: TimeInterval = 1.4,
                    emptyTimeout: TimeInterval = 6.0,
                    maxCaptureDuration: TimeInterval = 25.0,
                    cooldown: TimeInterval = 1.0,
                    triggerGrace: TimeInterval = 0.3,
                    speechLevelThreshold: Float = 0.015) {
            self.silenceSubmitDelay = silenceSubmitDelay
            self.emptyTimeout = emptyTimeout
            self.maxCaptureDuration = maxCaptureDuration
            self.cooldown = cooldown
            self.triggerGrace = triggerGrace
            self.speechLevelThreshold = speechLevelThreshold
        }
    }

    private enum State: Equatable {
        case idle
        case capturing(triggeredAt: TimeInterval, lastSpeechAt: TimeInterval, question: String, stripWakeWord: Bool)
    }

    public let config: Config
    private var state: State = .idle
    private var cooldownUntil: TimeInterval = -.infinity

    public init(config: Config = Config()) {
        self.config = config
    }

    public var isCapturing: Bool {
        if case .capturing = state { return true }
        return false
    }

    public var currentQuestion: String {
        if case .capturing(_, _, let q, _) = state { return q }
        return ""
    }

    /// 음성 인식의 부분/최종 문장 반영
    public mutating func transcriptUpdated(_ fullText: String, at t: TimeInterval) -> [WakeAction] {
        switch state {
        case .idle:
            guard t + 1e-9 >= cooldownUntil else { return [] }
            guard let m = WakeWordMatcher.match(fullText) else { return [] }
            state = .capturing(triggeredAt: t, lastSpeechAt: t, question: m.remainder, stripWakeWord: true)
            return [.triggered(initialQuestion: m.remainder)]

        case .capturing(let triggeredAt, let lastSpeechAt, let prevQuestion, let stripWakeWord):
            let extracted: String
            var nextStrip = stripWakeWord
            if let m = WakeWordMatcher.match(fullText) {
                extracted = m.remainder
            } else if !stripWakeWord {
                extracted = fullText.trimmingCharacters(in: .whitespacesAndNewlines)
            } else if let loose = WakeWordMatcher.stripLooseWakePrefix(fullText) {
                // 인식기가 앞부분 호출어를 조사 붙이거나 살짝 고쳐 쓴 경우(예: "하이에이드가 …", "하의에이드 …")
                extracted = loose
            } else {
                // Apple 온디바이스 인식기가 침묵 뒤 새 문장으로 초기화한 경우("하이에이드" → "지금 몇 시야")
                // 이후부터는 호출어 없이 원문 전체를 질문으로 받는다
                let trimmed = fullText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return [] }
                nextStrip = false
                extracted = trimmed
            }
            guard extracted != prevQuestion || nextStrip != stripWakeWord else { return [] }
            let newLastSpeech = extracted.isEmpty ? lastSpeechAt : t
            state = .capturing(triggeredAt: triggeredAt, lastSpeechAt: newLastSpeech,
                               question: extracted, stripWakeWord: nextStrip)
            return extracted != prevQuestion ? [.partialQuestion(extracted)] : []
        }
    }

    /// 수집 중 실시간 마이크 RMS 반영 (인식기가 단어를 모으는 동안 말끊김 방지)
    public mutating func audioLevel(rms: Float, at t: TimeInterval) {
        guard case .capturing(let triggeredAt, _, let question, let stripWakeWord) = state else { return }
        guard t - triggeredAt >= config.triggerGrace else { return }
        guard rms >= config.speechLevelThreshold else { return }
        // 이미 질문을 말하기 시작했거나 말하는 중이면 침묵 타이머를 미룬다
        if !question.isEmpty {
            state = .capturing(triggeredAt: triggeredAt, lastSpeechAt: t, question: question, stripWakeWord: stripWakeWord)
        }
    }

    /// 주기적 시간 확인 (약 0.1초마다 호출)
    public mutating func tick(at t: TimeInterval) -> [WakeAction] {
        guard case .capturing(let triggeredAt, let lastSpeechAt, let question, _) = state else { return [] }
        if !question.isEmpty {
            if t - lastSpeechAt + 1e-9 >= config.silenceSubmitDelay || t - triggeredAt + 1e-9 >= config.maxCaptureDuration {
                state = .idle
                cooldownUntil = t + config.cooldown
                return [.submit(question)]
            }
        } else if t - triggeredAt + 1e-9 >= config.emptyTimeout {
            state = .idle
            cooldownUntil = t + config.cooldown
            return [.timeoutCancelled]
        }
        return []
    }

    /// 인식 세션이 스스로 끝났을 때 (isFinal 또는 오류)
    public mutating func recognitionEnded(finalText: String, at t: TimeInterval) -> [WakeAction] {
        guard case .capturing(let triggeredAt, _, let prevQuestion, let stripWakeWord) = state else { return [] }
        let finalQuestion: String
        if let m = WakeWordMatcher.match(finalText) {
            finalQuestion = m.remainder
        } else if !stripWakeWord {
            finalQuestion = finalText.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if let loose = WakeWordMatcher.stripLooseWakePrefix(finalText) {
            finalQuestion = loose
        } else {
            let trimmed = finalText.trimmingCharacters(in: .whitespacesAndNewlines)
            finalQuestion = trimmed.isEmpty ? prevQuestion : trimmed
        }

        if !finalQuestion.isEmpty {
            state = .idle
            cooldownUntil = t + config.cooldown
            return [.submit(finalQuestion)]
        }
        if t - triggeredAt < config.emptyTimeout {
            // 호출어 직후 세션이 끊긴 경우: 새 세션은 호출어 없이 질문만 바로 받는다
            state = .capturing(triggeredAt: triggeredAt, lastSpeechAt: t, question: "", stripWakeWord: false)
            return [.restartCaptureRecognition]
        }
        state = .idle
        cooldownUntil = t + config.cooldown
        return [.timeoutCancelled]
    }

    /// 호출어 없이 바로 질문 수집 시작 (AI 가 되물은 뒤 대답 듣기). 말이 없으면 emptyTimeout 뒤 조용히 취소
    public mutating func beginCapture(at t: TimeInterval) {
        state = .capturing(triggeredAt: t, lastSpeechAt: t, question: "", stripWakeWord: false)
    }

    /// Esc, Option 누름, 기능 끄기 등으로 즉시 취소
    public mutating func cancel(at t: TimeInterval) {
        state = .idle
        cooldownUntil = t + config.cooldown
    }
}

/// 무음일 때 음성 인식기를 꺼 두어 CPU·배터리를 아끼는 음성 활동 감지기(VAD)
public enum VADSignal: Equatable, Sendable {
    case none
    case startRecognition
    case stopRecognition
    case recycleRecognition
}

public struct VoiceActivityGate: Sendable {
    public var noiseFloor: Float = 0.005
    public let minThreshold: Float
    public let floorMultiplier: Float
    public let idleSilenceStop: TimeInterval
    public let maxIdleRecognitionAge: TimeInterval

    private var active = false
    private var startedAt: TimeInterval = 0
    private var lastVoiceAt: TimeInterval = 0

    public init(minThreshold: Float = 0.012,
                floorMultiplier: Float = 2.5,
                idleSilenceStop: TimeInterval = 1.8,
                maxIdleRecognitionAge: TimeInterval = 40.0) {
        self.minThreshold = minThreshold
        self.floorMultiplier = floorMultiplier
        self.idleSilenceStop = idleSilenceStop
        self.maxIdleRecognitionAge = maxIdleRecognitionAge
    }

    public var isActive: Bool { active }

    public var threshold: Float {
        max(minThreshold, noiseFloor * floorMultiplier)
    }

    public mutating func process(rms: Float, at t: TimeInterval, muted: Bool, isCapturing: Bool) -> VADSignal {
        if muted && !isCapturing {
            if active {
                active = false
                return .stopRecognition
            }
            return .none
        }

        let speaking = rms >= threshold

        // 조용한 구간(또는 배경 소음이 일정할 때)에서 바닥 소음 수준을 천천히 따라간다
        if !speaking {
            noiseFloor = min(0.03, max(0.002, noiseFloor * 0.96 + rms * 0.04))
        } else if !isCapturing {
            // 아주 느리게 올려서 선풍기·에어컨 같은 지속 소음에도 적응
            noiseFloor = min(0.03, noiseFloor * 0.995 + rms * 0.005)
        }

        if isCapturing {
            active = true
            if speaking { lastVoiceAt = t }
            return .none
        }

        if !active {
            if speaking {
                active = true
                startedAt = t
                lastVoiceAt = t
                return .startRecognition
            }
            return .none
        }

        if speaking { lastVoiceAt = t }

        if t - lastVoiceAt + 1e-9 >= idleSilenceStop {
            active = false
            return .stopRecognition
        }
        if t - startedAt + 1e-9 >= maxIdleRecognitionAge {
            startedAt = t
            lastVoiceAt = t
            return .recycleRecognition
        }
        return .none
    }

    public mutating func reset() {
        active = false
        startedAt = 0
        lastVoiceAt = 0
    }
}
