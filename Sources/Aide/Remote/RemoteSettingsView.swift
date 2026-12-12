import AideCore
import CoreImage.CIFilterBuiltins
import Combine
import SwiftUI

/// 메인 창 › 설정 › 폰 연결
struct RemoteSettingsRows: View {
    /// 스냅숏(--render-main)처럼 브리지가 없을 때는 연결 전 모습을 보여 준다
    @ObservedObject var bridge: RemoteBridgeBox
    @State private var showQR = false
    @State private var lidError = false
    @State private var tick = 0

    static let apkURL = URL(string: "https://aide-mauve.vercel.app/#android")!

    var body: some View {
        let _ = tick
        let b = bridge.bridge
        let paired = b?.pairing != nil
        VStack(spacing: 0) {
            if let p = b?.pairing, showQR || bridge.forceQR {
                qrBlock(p)
                divider
            }
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("폰에서 쓰기", "Use from your phone")).font(.system(size: 13.5, weight: .medium))
                    HStack(spacing: 6) {
                        Circle().fill(dotColor(b)).frame(width: 6, height: 6)
                        Text(statusText(b)).font(.system(size: 11.5)).foregroundStyle(Tone.faint)
                    }
                }
                Spacer(minLength: 12)
                if paired {
                    LineButton(title: showQR ? L("QR 숨기기", "Hide QR") : L("QR 보기", "Show QR")) { showQR.toggle() }
                    LineButton(title: L("새 QR 로 다시 연결", "Re-pair with new QR")) { b?.repair(); showQR = true }
                    LineButton(title: L("연결 끊기", "Unpair"), role: .destructive) { b?.unpair(); showQR = false; tick += 1 }
                } else {
                    FlowButton(title: L("폰 연결하기", "Connect phone")) { b?.repair(); showQR = true; tick += 1 }
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 13)
            divider
            toggleRow(L("밖에서 쓰기 (맥이 잠들지 않게)", "Away mode (keep the Mac awake)"),
                      L("밖에 있는 동안 맥이 스스로 잠들지 않아요. 뚜껑을 닫으면 잠들어요.", "The Mac won't idle-sleep while you're out. Closing the lid still sleeps it."),
                      isOn: Binding(get: { AideSettings.awayMode }, set: { AwakeKeeper.shared.setAwayMode($0); tick += 1 }))
            divider
            toggleRow(L("뚜껑 닫아도 깨어 있기 (전원 연결 시)", "Stay awake with the lid closed (on power)"),
                      lidError ? L("설치하지 못했어요. 다시 켜면 관리자 암호를 다시 물어요.", "Couldn't install. Turn on again to retry the admin prompt.")
                               : L("처음 한 번 관리자 암호를 물어요. 뚜껑이 닫혀 있으면 화면 사진은 못 찍어요.", "Asks for an admin password once. With the lid closed there's no screen to capture."),
                      isOn: Binding(get: { AideSettings.lidAwake }, set: { on in
                          lidError = !AwakeKeeper.shared.setLidAwake(on) && on
                          tick += 1
                      }), last: true)
        }
    }

    private var divider: some View { Rectangle().fill(Tone.line).frame(height: 1).padding(.leading, 18) }

    private func toggleRow(_ title: String, _ note: String, isOn: Binding<Bool>, last: Bool = false) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13.5, weight: .medium))
                Text(note).font(.system(size: 11.5)).foregroundStyle(Tone.faint).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Toggle("", isOn: isOn).toggleStyle(.switch).labelsHidden().tint(Tone.violet)
        }
        .padding(.horizontal, 18).padding(.vertical, 13)
    }

    private func qrBlock(_ p: RemotePairing) -> some View {
        HStack(alignment: .center, spacing: 22) {
            if let img = Self.qrImage(p.qr) {
                Image(nsImage: img).interpolation(.none).resizable().frame(width: 220, height: 220)
                    .padding(10).background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 10) {
                Text(L("안드로이드 Aide 앱에서 찍어 주세요", "Scan this with the Aide app on Android"))
                    .font(.system(size: 15, weight: .semibold))
                Text(L("한 번만 찍으면 돼요. 로그인은 없어요.\n대화는 맥과 폰 사이에서만 열 수 있게 암호화돼요.",
                       "One scan is all it takes. No login.\nMessages are encrypted so only your Mac and phone can read them."))
                    .font(.system(size: 12)).foregroundStyle(Tone.soft).fixedSize(horizontal: false, vertical: true)
                Link(L("안드로이드 앱 받기 →", "Get the Android app →"), destination: Self.apkURL)
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Tone.teal)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
    }

    private func dotColor(_ b: RemoteBridge?) -> Color {
        guard let b, b.pairing != nil else { return Tone.faint }
        if b.state.phoneOnline { return Tone.ok }
        return b.state.connected ? Tone.warn : Tone.bad
    }

    private func statusText(_ b: RemoteBridge?) -> String {
        guard let b, b.pairing != nil else { return L("아직 연결한 폰이 없어요", "No phone connected yet") }
        if b.state.phoneOnline { return L("폰 연결됨", "Phone connected") }
        return b.state.connected ? L("폰이 지금 꺼져 있어요 · 맥은 기다리는 중", "Phone is offline · Mac is waiting")
                                 : L("중계 서버에 다시 연결하는 중…", "Reconnecting to the relay…")
    }

    static func qrImage(_ text: String) -> NSImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
        let rep = NSCIImageRep(ciImage: out)
        let img = NSImage(size: rep.size)
        img.addRepresentation(rep)
        return img
    }
}

/// 설정 화면이 브리지(앱이 만든 것)를 바라보게 하는 상자. 브리지의 변화도 같이 알린다.
@MainActor
final class RemoteBridgeBox: ObservableObject {
    static let shared = RemoteBridgeBox()
    @Published var bridge: RemoteBridge? { didSet { observe() } }
    /// 스냅숏용: 연결 전이라도 QR 칸을 보여 줌
    var forceQR = false
    private var sub: Any?
    private func observe() {
        sub = bridge?.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
    }
}
