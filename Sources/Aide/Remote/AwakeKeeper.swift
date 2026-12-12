import AideCore
import Foundation
import IOKit.pwr_mgt

/// 밖에서 폰으로 쓸 때 맥이 잠들지 않게.
/// ① 밖에서 쓰기 = 유휴 잠자기 막기 (권한 필요 없음)
/// ② 뚜껑 닫아도 깨어 있기 = 처음 한 번 관리자 권한으로 작은 LaunchDaemon 을 깔고, 그 뒤엔 깃발 파일만 켜고 끈다.
///    데몬은 30초마다 깃발이 있고 전원이 연결돼 있을 때만 `pmset -a disablesleep 1`, 아니면 0.
@MainActor
final class AwakeKeeper {
    static let shared = AwakeKeeper()
    private var assertion: IOPMAssertionID = 0

    static let dir = "/Library/Application Support/Aide"
    static let flag = dir + "/lidawake.on"
    static let script = dir + "/lidawake.sh"
    static let plist = "/Library/LaunchDaemons/com.aide.lidawake.plist"

    func applySaved() {
        setAwayMode(AideSettings.awayMode)
        if AideSettings.lidAwake, isLidHelperInstalled { try? setFlag(true) }
    }

    func setAwayMode(_ on: Bool) {
        AideSettings.awayMode = on
        if on, assertion == 0 {
            let r = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                                                IOPMAssertionLevel(kIOPMAssertionLevelOn), "Aide: 밖에서 쓰기" as CFString, &assertion)
            AideLog.write("awake: 밖에서 쓰기 켬 (\(r == kIOReturnSuccess ? "ok" : "실패 \(r)"))")
        } else if !on, assertion != 0 {
            IOPMAssertionRelease(assertion)
            assertion = 0
            AideLog.write("awake: 밖에서 쓰기 끔")
        }
    }

    var isLidHelperInstalled: Bool { FileManager.default.fileExists(atPath: Self.plist) }

    /// 켜기: 데몬이 없으면 관리자 암호 창이 한 번 뜬다. 실패·취소면 false.
    @discardableResult
    func setLidAwake(_ on: Bool) -> Bool {
        if on, !isLidHelperInstalled {
            guard installHelper() else { return false }
        }
        do { try setFlag(on) } catch { AideLog.write("awake: 깃발 실패 \(error)"); return false }
        AideSettings.lidAwake = on
        return true
    }

    private func setFlag(_ on: Bool) throws {
        if on { try Data().write(to: URL(fileURLWithPath: Self.flag)) }
        else if FileManager.default.fileExists(atPath: Self.flag) { try FileManager.default.removeItem(atPath: Self.flag) }
    }

    static let scriptBody = """
    #!/bin/sh
    # Aide: 뚜껑 닫아도 깨어 있기 — 깃발이 있고 전원이 연결돼 있을 때만 잠자기 막기
    if [ -f "\(flag)" ] && /usr/bin/pmset -g ps | /usr/bin/grep -q "AC Power"; then
      /usr/bin/pmset -a disablesleep 1
    else
      /usr/bin/pmset -a disablesleep 0
    fi
    """

    static let plistBody = """
    <?xml version="1.0" encoding="UTF-8"?>
    <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
    <plist version="1.0"><dict>
      <key>Label</key><string>com.aide.lidawake</string>
      <key>ProgramArguments</key><array><string>/bin/sh</string><string>\(script)</string></array>
      <key>StartInterval</key><integer>30</integer>
      <key>RunAtLoad</key><true/>
    </dict></plist>
    """

    private func installHelper() -> Bool {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("aide-lidawake-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        let s = tmp.appendingPathComponent("lidawake.sh"), p = tmp.appendingPathComponent("com.aide.lidawake.plist")
        guard (try? Self.scriptBody.write(to: s, atomically: true, encoding: .utf8)) != nil,
              (try? Self.plistBody.write(to: p, atomically: true, encoding: .utf8)) != nil else { return false }
        let user = NSUserName()
        let cmd = [
            "mkdir -p '\(Self.dir)'",
            "cp '\(s.path)' '\(Self.script)'", "chown root:wheel '\(Self.script)'", "chmod 755 '\(Self.script)'",
            "chown \(user) '\(Self.dir)'",   // 깃발 파일은 사용자가 권한 없이 만들고 지운다
            "cp '\(p.path)' '\(Self.plist)'", "chown root:wheel '\(Self.plist)'", "chmod 644 '\(Self.plist)'",
            "launchctl bootstrap system '\(Self.plist)'",
        ].joined(separator: " && ")
        let escaped = cmd.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        task.arguments = ["-e", "do shell script \"\(escaped)\" with administrator privileges with prompt \"\(L("Aide 가 뚜껑을 닫아도 맥이 깨어 있게 작은 도우미를 설치해요.", "Aide will install a small helper to keep the Mac awake with the lid closed."))\""]
        do { try task.run() } catch { return false }
        task.waitUntilExit()
        try? FileManager.default.removeItem(at: tmp)
        AideLog.write("awake: 뚜껑 도우미 설치 \(task.terminationStatus == 0 ? "ok" : "실패/취소")")
        return task.terminationStatus == 0
    }
}
