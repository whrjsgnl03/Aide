import Testing
@testable import AideCore

@Suite struct VoicePickerTests {
    let voices = [
        VoiceInfo(identifier: "com.apple.voice.compact.ko-KR.Yuna", name: "Yuna", language: "ko-KR", quality: 1),
        VoiceInfo(identifier: "com.apple.eloquence.ko-KR.Rocko", name: "Rocko", language: "ko-KR", quality: 1),
        VoiceInfo(identifier: "com.apple.siri.natural.Minji", name: "음성 2", language: "ko-KR", quality: 2),
        VoiceInfo(identifier: "com.apple.voice.premium.ko-KR.Yuna", name: "Yuna", language: "ko-KR", quality: 3),
        VoiceInfo(identifier: "com.apple.voice.premium.en-US.Zoe", name: "Zoe", language: "en-US", quality: 3),
    ]
    @Test func picksHighestKoreanQuality() {
        #expect(VoicePicker.best(voices, saved: nil)?.identifier == "com.apple.voice.premium.ko-KR.Yuna")
    }
    @Test func skipsSiriAndNovelty() {
        let ids = VoicePicker.choices(voices).map(\.identifier)
        #expect(!ids.contains("com.apple.siri.natural.Minji"))       // 다른 앱에서 소리가 안 남
        #expect(!ids.contains("com.apple.eloquence.ko-KR.Rocko"))
        #expect(!ids.contains("com.apple.voice.premium.en-US.Zoe"))
    }
    @Test func savedChoiceWins() {
        #expect(VoicePicker.best(voices, saved: "com.apple.voice.compact.ko-KR.Yuna")?.identifier == "com.apple.voice.compact.ko-KR.Yuna")
    }
    @Test func missingSavedFallsBack() {
        #expect(VoicePicker.best(voices, saved: "gone")?.identifier == "com.apple.voice.premium.ko-KR.Yuna")
    }
    @Test func needsBetterVoiceWhenOnlyCompact() {
        #expect(VoicePicker.needsDownload(Array(voices.prefix(3))))
        #expect(!VoicePicker.needsDownload(voices))
    }
}
