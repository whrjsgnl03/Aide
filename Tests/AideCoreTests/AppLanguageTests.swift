import Foundation
import Testing
@testable import AideCore

@Suite struct AppLanguageTests {
    @Test func systemLanguageDecides() {
        #expect(AppLanguage.system(["ko-KR", "en-US"], environment: [:]) == .ko)
        #expect(AppLanguage.system(["en-US", "ko-KR"], environment: [:]) == .en)
        #expect(AppLanguage.system(["ja-JP"], environment: [:]) == .en)
        #expect(AppLanguage.system([], environment: [:]) == .en)
    }
    @Test func localesAndTags() {
        #expect(AppLanguage.ko.speechLocale == "ko-KR" && AppLanguage.en.speechLocale == "en-US")
        #expect(AppLanguage.ko.ttsLang == "ko" && AppLanguage.en.ttsLang == "en")
        #expect(SupertonicText.languages.contains(AppLanguage.en.ttsLang))
    }
    @Test func englishPromptCoversSameRules() {
        let p = PromptBuilder.englishPrompt
        #expect(p.contains("plain English"))
        for tool in ["aide-chrome", "chrome_read", "aide-mac", "mac_read", "mac_batch", "mac_screenshot", "<draw>", "mac_click"] {
            #expect(p.contains(tool), "영어 지시문에 \(tool) 없음")
        }
        #expect(!p.contains("cua-driver"))
        #expect(!p.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) })   // 한글 없음
    }
    @Test func englishNewConversationCommands() {
        #expect(NewConversationCommand.matches("New conversation"))
        #expect(NewConversationCommand.matches("start over!"))
        #expect(NewConversationCommand.matches("새 대화"))
        #expect(!NewConversationCommand.matches("what is a new conversation starter"))
    }
    @Test func englishWakeWord() {
        #expect(WakeWordMatcher.match("Hey Aide what time is it")?.remainder == "what time is it")
        #expect(WakeWordMatcher.match("hi aid, open safari")?.remainder == "open safari")
        #expect(WakeWordMatcher.match("they made it") == nil)
    }
    @Test func voicePickerFiltersByLanguage() {
        let all = [VoiceInfo(identifier: "a", name: "Yuna", language: "ko-KR", quality: 2),
                   VoiceInfo(identifier: "b", name: "Ava", language: "en-US", quality: 3)]
        #expect(VoicePicker.choices(all, language: .ko).map(\.name) == ["Yuna"])
        #expect(VoicePicker.choices(all, language: .en).map(\.name) == ["Ava"])
    }
    @Test func untitledRoomBothLanguages() {
        #expect(ConversationStore.Room.untitledTitles == ["새 대화", "New conversation"])
    }
}
