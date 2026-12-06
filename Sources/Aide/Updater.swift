import AppKit
import Security
import AideCore

/// 업데이트: GitHub Releases 에서 새 버전 확인 → 알림 → (자동 업데이트면) 받아서 서명 확인 → 쉬고 있을 때 바꿔 끼우고 다시 켜기.
/// 새 앱이 지금 앱과 **같은 인증서로 서명**됐을 때만 설치한다. 확인할 수 없으면(임시 서명 등) 알림만.
@MainActor
final class Updater {
    static let shared = Updater()

    enum State: Equatable {
        case idle
        case checking
        case available(ReleaseInfo)          // 새 버전 있음 (아직 안 받음)
        case downloading(ReleaseInfo)
        case ready(ReleaseInfo)              // 받아서 확인까지 끝, 바꿔 끼우기만 남음
        case failed(String)
    }

    private(set) var state: State = .idle { didSet { onChange?() } }
    var onChange: (() -> Void)?
    var notify: ((String) -> Void)?
    /// 지금 바꿔 끼워도 되나 (답하는 중·창이 떠 있으면 안 됨)
    var canRestartNow: (() -> Bool)?

    private var lastActivity = Date()
    private var timer: Timer?
    private var stagedApp: URL?

    var currentVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }
    /// 개발용 빌드·앱 번들 밖 실행은 업데이트하지 않는다
    var isEnabled: Bool { (!ChromeBridgeConfig.isDev || Self.testMode) && Bundle.main.bundleURL.pathExtension == "app" }

    /// 개발 시험용 (AIDE_UPDATE_TEST=1 + AIDE_UPDATE_FEED=가짜 release JSON 주소): 개발용 앱에서도 돌고, 기다림을 1초로
    nonisolated static var testMode: Bool { ProcessInfo.processInfo.environment["AIDE_UPDATE_TEST"] == "1" }
    private var feedURL: URL {
        if Self.testMode, let f = ProcessInfo.processInfo.environment["AIDE_UPDATE_FEED"], let u = URL(string: f) { return u }
        return UpdateCheck.latestURL
    }
    private var idleNeeded: TimeInterval { Self.testMode ? 1 : UpdateCheck.idleBeforeInstall }

    private static let lastCheckKey = "updateLastCheck"
    private static let notifiedKey = "updateNotifiedTag"
    private static let updatedFromKey = "updateJustInstalledFrom"

    // MARK: 시작

    func start() {
        guard isEnabled else { return }
        cleanStaging()
        if let from = UserDefaults.standard.string(forKey: Self.updatedFromKey) {
            UserDefaults.standard.removeObject(forKey: Self.updatedFromKey)
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                guard let self else { return }
                self.notify?(L("Aide를 \(from)에서 \(self.currentVersion)(으)로 업데이트했어요.", "Aide was updated from \(from) to \(self.currentVersion)."))
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (Self.testMode ? 1 : 15)) { [weak self] in
            if Self.testMode { self?.check(userInitiated: false) } else { self?.checkIfDue() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: Self.testMode ? 2 : 60, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    /// 사용자가 뭔가 하는 중 (말하기·답·창) — 이때는 다시 켜지 않는다
    func noteActivity() { lastActivity = Date() }

    private func tick() {
        if !Self.testMode { checkIfDue() }
        if case .ready = state, AideSettings.autoUpdate { installWhenIdle() }
    }

    private func checkIfDue() {
        let last = UserDefaults.standard.object(forKey: Self.lastCheckKey) as? Date
        if UpdateCheck.shouldCheck(last: last) { check(userInitiated: false) }
    }

    // MARK: 확인

    func check(userInitiated: Bool) {
        guard isEnabled else {
            if userInitiated { notify?(L("개발용 빌드는 업데이트하지 않아요.", "Development builds don't update.")) }
            return
        }
        switch state {
        case .checking, .downloading: return
        case .ready(let r):
            if userInitiated { installNow(r) }
            return
        default: break
        }
        state = .checking
        var req = URLRequest(url: feedURL, timeoutInterval: 20)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("Aide-Updater", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            let code = (resp as? HTTPURLResponse)?.statusCode ?? (data != nil ? 200 : 0)   // file:// (시험용)은 HTTP 응답이 없다
            let info = data.flatMap(UpdateCheck.parseLatest)
            DispatchQueue.main.async {
                guard let self else { return }
                UserDefaults.standard.set(Date(), forKey: Self.lastCheckKey)
                guard code == 200, let r = info else {
                    // 404 = 아직 Release 가 하나도 없음
                    self.state = code == 404 || code == 200 ? .idle : .failed(err?.localizedDescription ?? "HTTP \(code)")
                    if userInitiated {
                        self.notify?(code == 404 || code == 200
                                     ? L("최신 버전이에요 (\(self.currentVersion)).", "You're up to date (\(self.currentVersion)).")
                                     : L("업데이트를 확인하지 못했어요. 인터넷 연결을 확인해 주세요.", "Couldn't check for updates. Check your internet connection."))
                    }
                    return
                }
                self.handle(r, userInitiated: userInitiated)
            }
        }.resume()
    }

    private func handle(_ r: ReleaseInfo, userInitiated: Bool) {
        guard UpdateCheck.isNewer(r, than: currentVersion) else {
            state = .idle
            if userInitiated { notify?(L("최신 버전이에요 (\(currentVersion)).", "You're up to date (\(currentVersion)).")) }
            return
        }
        state = .available(r)
        let alreadyTold = UserDefaults.standard.string(forKey: Self.notifiedKey) == r.tag
        let auto = AideSettings.autoUpdate && r.dmgURL != nil && Self.canVerifyUpdates
        if userInitiated || !alreadyTold {
            UserDefaults.standard.set(r.tag, forKey: Self.notifiedKey)
            let what = r.summary.isEmpty ? "" : " — " + r.summary
            notify?(auto
                    ? L("새 버전 \(r.version)이 나왔어요\(what). 쉬고 있을 때 알아서 설치할게요.", "Aide \(r.version) is out\(what). It will install itself when you're not using Aide.")
                    : L("새 버전 \(r.version)이 나왔어요\(what). 메뉴에서 설치할 수 있어요.", "Aide \(r.version) is out\(what). Install it from the menu."))
        }
        if auto || userInitiated { download(r) }
    }

    // MARK: 받기·확인

    /// 메뉴의 "새 버전 설치" — 받기부터 바꿔 끼우기까지
    func installFromMenu() {
        switch state {
        case .ready(let r): installNow(r)
        case .available(let r): download(r, thenInstall: true)
        case .downloading: break
        default: check(userInitiated: true)
        }
    }

    private func download(_ r: ReleaseInfo, thenInstall: Bool = false) {
        guard let url = r.dmgURL else {
            NSWorkspace.shared.open(r.pageURL)   // 설치 파일이 없으면 Release 페이지로
            return
        }
        guard Self.canVerifyUpdates else {
            // 이 앱은 임시 서명이라 새 앱이 진짜인지 확인할 수 없다 → 직접 받게 한다
            NSWorkspace.shared.open(r.pageURL)
            return
        }
        state = .downloading(r)
        URLSession.shared.downloadTask(with: url) { [weak self] tmp, resp, err in
            let code = (resp as? HTTPURLResponse)?.statusCode ?? (tmp != nil ? 200 : 0)
            var dmg: URL?
            if let tmp, code == 200 {
                let dst = FileManager.default.temporaryDirectory.appendingPathComponent("Aide-\(r.version).dmg")
                try? FileManager.default.removeItem(at: dst)
                if (try? FileManager.default.moveItem(at: tmp, to: dst)) != nil { dmg = dst }
            }
            guard let dmg else {
                DispatchQueue.main.async { self?.state = .failed(err?.localizedDescription ?? "HTTP \(code)") }
                return
            }
            let staging = Self.stagingDir
            let result = Self.prepare(dmg: dmg, expected: r.version, staging: staging)
            try? FileManager.default.removeItem(at: dmg)
            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .success(let app):
                    self.stagedApp = app
                    self.state = .ready(r)
                    AideLog.write("update: \(r.version) 준비됨 (서명 확인 통과)")
                    if thenInstall { self.installNow(r) }
                case .failure(let e):
                    self.state = .failed(e.message)
                    AideLog.write("update: 준비 실패 \(e.message)")
                    if thenInstall { self.notify?(L("업데이트를 준비하지 못했어요: ", "Couldn't prepare the update: ") + e.message) }
                }
            }
        }.resume()
    }

    struct UpdateError: Error { let message: String }

    /// DMG 를 열어 Aide.app 을 꺼내고, 지금 앱과 같은 인증서로 서명됐는지·버전이 맞는지 확인한 뒤 옆 폴더에 복사해 둔다
    nonisolated private static func prepare(dmg: URL, expected: AppVersion, staging: URL) -> Result<URL, UpdateError> {
        let mountBase = FileManager.default.temporaryDirectory.appendingPathComponent("aide-update-mnt")
        try? FileManager.default.createDirectory(at: mountBase, withIntermediateDirectories: true)
        let attach = run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-noverify", "-noautoopen",
                                              "-mountrandom", mountBase.path, "-plist", dmg.path])
        guard attach.status == 0, let mount = mountPoint(fromPlist: attach.out) else {
            return .failure(UpdateError(message: L("설치 파일을 열지 못했어요", "couldn't open the installer")))
        }
        defer { _ = run("/usr/bin/hdiutil", ["detach", mount, "-force"]) }
        let src = URL(fileURLWithPath: mount).appendingPathComponent("Aide.app")
        guard FileManager.default.fileExists(atPath: src.path) else {
            return .failure(UpdateError(message: L("설치 파일 안에 Aide 가 없어요", "no Aide.app in the installer")))
        }
        guard sameSigner(src) else {
            return .failure(UpdateError(message: L("서명이 지금 앱과 달라서 설치하지 않았어요", "signature doesn't match this app, so it wasn't installed")))
        }
        let v = Bundle(url: src)?.infoDictionary?["CFBundleShortVersionString"] as? String
        guard let v, let got = AppVersion(v), got == expected else {
            return .failure(UpdateError(message: L("버전이 맞지 않아요", "version mismatch")))
        }
        try? FileManager.default.removeItem(at: staging)
        try? FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        let dst = staging.appendingPathComponent("Aide.app")
        guard run("/usr/bin/ditto", [src.path, dst.path]).status == 0, sameSigner(dst) else {
            return .failure(UpdateError(message: L("새 앱을 복사하지 못했어요", "couldn't copy the new app")))
        }
        return .success(dst)
    }

    // MARK: 바꿔 끼우기

    private func installWhenIdle() {
        guard case .ready(let r) = state else { return }
        guard Date().timeIntervalSince(lastActivity) >= idleNeeded, canRestartNow?() ?? true else { return }
        installNow(r)
    }

    private func installNow(_ r: ReleaseInfo) {
        guard let staged = stagedApp, FileManager.default.fileExists(atPath: staged.path) else {
            download(r, thenInstall: true); return
        }
        let current = Bundle.main.bundleURL
        let fm = FileManager.default
        let old = Self.stagingDir.appendingPathComponent("Aide-old.app")
        try? fm.removeItem(at: old)
        do {
            try fm.moveItem(at: current, to: old)
            do { try fm.moveItem(at: staged, to: current) } catch {
                try? fm.moveItem(at: old, to: current)   // 되돌리기
                throw error
            }
        } catch {
            state = .failed(error.localizedDescription)
            notify?(L("업데이트를 설치하지 못했어요 (폴더 권한). DMG 로 직접 설치해 주세요.", "Couldn't install the update (folder permission). Please install from the DMG."))
            NSWorkspace.shared.open(r.pageURL)
            return
        }
        AideLog.write("update: \(currentVersion) → \(r.version) 바꿔 끼움, 다시 켬")
        UserDefaults.standard.set(currentVersion, forKey: Self.updatedFromKey)
        // 이 프로세스가 끝나기를 기다렸다가 새 앱을 켜는 작은 셸 (Aide 를 종료해도 살아 있다)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "while kill -0 \(getpid()) 2>/dev/null; do sleep 0.2; done; /usr/bin/open -g \"$0\"", current.path]
        try? p.run()
        NSApp.terminate(nil)
    }

    // MARK: 도우미

    /// 앱 옆의 숨은 폴더 (같은 디스크라 옮기기가 한 번에 된다)
    nonisolated static var stagingDir: URL {
        Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent(".Aide-update", isDirectory: true)
    }

    private func cleanStaging() {
        try? FileManager.default.removeItem(at: Self.stagingDir)
    }

    /// 지금 앱이 인증서로 서명돼 있어야(임시 서명 아님) 새 앱과 비교할 수 있다
    static var canVerifyUpdates: Bool {
        guard let req = designatedRequirement(), let s = requirementString(req) else { return false }
        return s.contains("certificate")
    }

    nonisolated private static func designatedRequirement() -> SecRequirement? {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        var req: SecRequirement?
        guard SecCodeCopyDesignatedRequirement(staticCode, [], &req) == errSecSuccess else { return nil }
        return req
    }

    nonisolated private static func requirementString(_ r: SecRequirement) -> String? {
        var s: CFString?
        guard SecRequirementCopyString(r, [], &s) == errSecSuccess else { return nil }
        return s as String?
    }

    /// 새 앱이 지금 앱의 지정 요구사항(같은 번들 ID + 같은 인증서)을 만족하는지, 서명이 온전한지
    nonisolated static func sameSigner(_ app: URL) -> Bool {
        guard let req = designatedRequirement(), let s = requirementString(req), s.contains("certificate") else { return false }
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return false }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        return SecStaticCodeCheckValidity(code, flags, req) == errSecSuccess
    }

    nonisolated private static func run(_ exe: String, _ args: [String]) -> (status: Int32, out: Data) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        do { try p.run() } catch { return (-1, Data()) }
        let d = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, d)
    }

    nonisolated private static func mountPoint(fromPlist data: Data) -> String? {
        guard let o = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let ents = o["system-entities"] as? [[String: Any]] else { return nil }
        return ents.compactMap { $0["mount-point"] as? String }.first
    }
}
