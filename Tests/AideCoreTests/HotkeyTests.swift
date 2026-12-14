import Testing
@testable import AideCore

// NSEvent.modifierFlags 의 원래 값 (기기 독립 + 왼/오른쪽 비트)
private let SHIFT: UInt = 1 << 17, CTRL: UInt = 1 << 18, OPT: UInt = 1 << 19, CMD: UInt = 1 << 20, FN: UInt = 1 << 23
private let LALT: UInt = 0x20, RALT: UInt = 0x40, LCMD: UInt = 0x08, RCMD: UInt = 0x10, LCTL: UInt = 0x01, LSHIFT: UInt = 0x02

@Suite struct HotkeyTests {
    @Test func readsModifierState() {
        let s = ModifierState(raw: OPT | RALT | CMD | LCMD)
        #expect(s.down == [.option, .command])
        #expect(s.right == [.option])
        #expect(s.left == [.command])
        #expect(ModifierState(raw: FN).down == [.fn])
    }

    @Test func defaultsAreOptionAndOptionCommand() {
        #expect(HoldKey.standard == HoldKey(key: .option, side: .either))
        #expect(ComboKeys.standard.keys == [.option, .command])
        #expect(HoldKey.standard.label == "⌥")
        #expect(ComboKeys.standard.label == "⌥⌘")
    }

    @Test func eitherSideHoldKey() {
        let h = HoldKey(key: .option, side: .either)
        #expect(h.isDown(ModifierState(raw: OPT | LALT)))
        #expect(h.isDown(ModifierState(raw: OPT | RALT)))
        #expect(!h.othersDown(ModifierState(raw: OPT | LALT)))
        #expect(h.othersDown(ModifierState(raw: OPT | LALT | CMD | LCMD)))
    }

    @Test func rightOnlyHoldKeyIgnoresLeftSide() {
        let h = HoldKey(key: .option, side: .right)
        #expect(!h.isDown(ModifierState(raw: OPT | LALT)))     // 왼쪽 ⌥ 는 글자 입력용으로 남는다
        #expect(h.isDown(ModifierState(raw: OPT | RALT)))
        #expect(h.othersDown(ModifierState(raw: OPT | RALT | LALT)))   // 양쪽 다 누르면 다른 키가 섞인 것
        #expect(h.label == "오른쪽 ⌥" || h.label == "Right ⌥")
    }

    @Test func comboMatchesExactSetOnly() {
        let c = ComboKeys(keys: [.control, .option])
        #expect(c.allDown(ModifierState(raw: CTRL | LCTL | OPT | LALT)))
        #expect(!c.allDown(ModifierState(raw: CTRL | LCTL)))
        #expect(c.anyDown(ModifierState(raw: CTRL | LCTL)))
        #expect(c.othersDown(ModifierState(raw: CTRL | OPT | CMD)))
        #expect(c.label == "⌃⌥")
    }

    @Test func roundTripsThroughStorageStrings() {
        for h in [HoldKey.standard, HoldKey(key: .command, side: .right), HoldKey(key: .fn, side: .either)] {
            #expect(HoldKey(storage: h.storage) == h)
        }
        let c = ComboKeys(keys: [.shift, .command, .control])
        #expect(ComboKeys(storage: c.storage) == c)
        #expect(HoldKey(storage: "garbage") == nil)
        #expect(ComboKeys(storage: "option") == nil)          // 하나뿐이면 조합이 아님
    }

    @Test func recorderReadsSingleHoldKeyWithSide() {
        var r = HotkeyRecorder()
        #expect(r.feed(ModifierState(raw: OPT | RALT)) == nil)
        #expect(r.feed(ModifierState(raw: 0)) == .single(HoldKey(key: .option, side: .right)))
        var l = HotkeyRecorder()
        _ = l.feed(ModifierState(raw: CMD | LCMD))
        #expect(l.feed(ModifierState(raw: 0)) == .single(HoldKey(key: .command, side: .either)))
    }

    @Test func recorderReadsComboAsEverythingHeldTogether() {
        var r = HotkeyRecorder()
        _ = r.feed(ModifierState(raw: CTRL | LCTL))
        _ = r.feed(ModifierState(raw: CTRL | LCTL | SHIFT | LSHIFT))
        _ = r.feed(ModifierState(raw: SHIFT | LSHIFT))     // 하나씩 떼도
        #expect(r.feed(ModifierState(raw: 0)) == .multiple(ComboKeys(keys: [.control, .shift])))
    }

    @Test func recorderStartsFreshAfterEachPress() {
        var r = HotkeyRecorder()
        _ = r.feed(ModifierState(raw: OPT | LALT)); _ = r.feed(ModifierState(raw: 0))
        _ = r.feed(ModifierState(raw: CMD | LCMD))
        #expect(r.feed(ModifierState(raw: 0)) == .single(HoldKey(key: .command, side: .either)))
    }

    @Test func comboDetectorWorksWithAnyKeySet() {
        var d = ComboTapDetector()
        #expect(d.flagsChanged(comboDown: false, anyComboKeyDown: true, others: false) == .none)
        #expect(d.flagsChanged(comboDown: true, anyComboKeyDown: true, others: false) == .pressed)
        #expect(d.flagsChanged(comboDown: false, anyComboKeyDown: false, others: false) == .released)
    }
}

@Suite struct AppLanguageEnvTests {
    @Test func envForcesLanguage() {
        #expect(AppLanguage.system(["en-US"], environment: ["AIDE_LANG": "ko"]) == .ko)
        #expect(AppLanguage.system(["ko-KR"], environment: ["AIDE_LANG": "en"]) == .en)
        #expect(AppLanguage.system(["ko-KR"], environment: ["AIDE_LANG": "fr"]) == .ko)
    }
}

@Suite struct AidePathsTests {
    @Test func supportFolderPerOS() {
        let p = AidePaths.support(environment: ["APPDATA": "C:/Users/me/AppData/Roaming", "XDG_DATA_HOME": "/tmp/xdg"]).path
        #if os(macOS)
        #expect(p.hasSuffix("Library/Application Support/Aide"))
        #elseif os(Windows)
        #expect(p.hasSuffix("Roaming/Aide") || p.hasSuffix("Roaming\\Aide"))
        #else
        #expect(p == "/tmp/xdg/Aide")
        #endif
    }
}

@Suite struct AbsolutePathTests {
    @Test func recognisesUnixAndWindowsAbsolutePaths() {
        #expect(isAbsolutePath("/Users/me/a.pdf"))
        #expect(isAbsolutePath("~/a.pdf"))
        #expect(isAbsolutePath("C:/Users/me/a.pdf"))
        #expect(isAbsolutePath("D:\\work\\a.pdf"))
        #expect(isAbsolutePath("\\\\server\\share\\a.pdf"))
        #expect(!isAbsolutePath("상대/경로.txt"))
        #expect(!isAbsolutePath("C:relative.txt"))
        #expect(!isAbsolutePath("screenshot"))
    }
}

@Suite struct WindowsLocatorTests {
    let home = #"C:\Users\u"#
    @Test func windowsPathUsesSemicolonsAndUserDirs() {
        let out = CleanEnvironment.make(from: ["Path": #"C:\Windows\system32;C:\Tools"#], home: home, windows: true)
        let parts = out["Path"]!.split(separator: ";").map(String.init)
        #expect(parts.contains(#"C:\Windows\system32"#))
        #expect(parts.contains(#"C:\Users\u\.local\bin"#))
        #expect(parts.contains(#"C:\Users\u\AppData\Roaming\npm"#))
        #expect(parts.contains(#"C:\Users\u\AppData\Local\agy\bin"#))   // Antigravity 공식 설치 (install.ps1)
        #expect(!parts.contains("/usr/bin"))
        #expect(out["PATH"] == nil)   // 윈도우 키 이름(Path)을 그대로 둔다 — 둘이면 자식 프로세스가 헷갈림
    }
    @Test func windowsFindsExeBeforeCmd() {
        let found = ExecutableLocator.find("codex", env: ["Path": #"C:\Tools"#], home: home, windows: true,
                                           isExecutable: { [#"C:\Users\u\AppData\Roaming\npm\codex.cmd"#, #"C:\Tools\codex.exe"#].contains($0) })
        #expect(found == #"C:\Tools\codex.exe"#)
    }
    @Test func windowsFindsNpmCmd() {
        let found = ExecutableLocator.find("codex", env: [:], home: home, windows: true,
                                           isExecutable: { $0 == #"C:\Users\u\AppData\Roaming\npm\codex.cmd"# })
        #expect(found == #"C:\Users\u\AppData\Roaming\npm\codex.cmd"#)
    }
}
