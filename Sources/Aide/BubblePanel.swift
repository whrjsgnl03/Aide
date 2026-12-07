import AppKit
import AideCore
import SwiftUI

/// 화면 하단 정가운데의 작은 창. 포커스를 가져가지 않는다.
final class BubblePanel {
    private let panel: NSPanel
    private let host: NSHostingView<AnyView>
    private var hideWork: DispatchWorkItem?
    /// true 인 동안은 숨기지 않는다 (예: 답을 소리로 읽는 중). 끝난 뒤에도 stayGrace 초는 더 보여 준다.
    var shouldStay: () -> Bool = { false }
    /// 실제로 사라질 때 (화면 위 그림도 같이 지우려고)
    var onHidden: () -> Void = {}
    var frame: NSRect { panel.frame }
    /// 크기·위치가 바뀐 뒤 (그림판 위치 다시 맞추기)
    var onLayout: () -> Void = {}
    private let stayGrace: TimeInterval = 3
    private var lastStay: Date?

    init<V: View>(rootView: V) {
        host = NSHostingView(rootView: AnyView(rootView))
        panel = BubbleNSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 60),
                            styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.hidesOnDeactivate = false
        panel.contentView = host
    }

    var isVisible: Bool { panel.isVisible }
    var isTyping: Bool { (panel as? BubbleNSPanel)?.allowKey == true }
    var isKeyWindow: Bool { panel.isKeyWindow }

    /// 텍스트 모드: 입력을 받도록 키 창이 된다 (앱은 활성화하지 않음)
    func beginTyping() {
        (panel as? BubbleNSPanel)?.allowKey = true
        show()
        panel.makeKeyAndOrderFront(nil)
    }

    func endTyping() {
        (panel as? BubbleNSPanel)?.allowKey = false
        panel.resignKey()
    }

    /// 음성 모드(물방울)에서는 창 그림자를 끈다 — 투명한 가장자리에서 그림자가 계단처럼 깨진다
    var windowShadow: Bool = true { didSet { panel.hasShadow = windowShadow; panel.invalidateShadow() } }

    func show() {
        hideWork?.cancel()
        layout()
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    /// 내용이 바뀌면 크기/위치를 맞춘다
    func layout() {
        let size = host.fittingSize
        if let top = movedTopLeft {
            // 사용자가 옮겨 둔 자리: 위쪽을 고정하고 아래로 커진다 (화면 밖으로 나가지 않게)
            let screen = NSScreen.screens.first { NSMouseInRect(top, $0.frame, false) } ?? NSScreen.main
            var f = NSRect(x: top.x, y: top.y - size.height, width: size.width, height: size.height)
            if let vf = screen?.visibleFrame {
                f.origin.x = min(max(f.origin.x, vf.minX), vf.maxX - f.width)
                f.origin.y = min(max(f.origin.y, vf.minY), vf.maxY - f.height)
            }
            panel.setFrame(f, display: true)
            onLayout()
            return
        }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let vf = screen?.visibleFrame else { return }
        // 기본 자리: 화면 아래 가운데, 아래쪽 고정·위로 커짐
        panel.setFrame(NSRect(x: vf.midX - size.width / 2, y: vf.minY + 24, width: size.width, height: size.height), display: true)
        onLayout()
    }

    // MARK: 끌어서 옮기기 (텍스트 모드)

    /// 옮겨 둔 창의 왼쪽 위 (화면 좌표). nil 이면 기본 자리.
    private var movedTopLeft: NSPoint?
    private var dragStart: (topLeft: NSPoint, mouse: NSPoint)?

    /// 실제 마우스 위치를 기준으로 옮긴다 (가장 정확). 포인터가 안 움직이는 합성 이벤트(자동화)일 때만 끈 거리를 쓴다.
    func dragChanged(translation: CGSize) {
        let mouse = NSEvent.mouseLocation
        if dragStart == nil { dragStart = (NSPoint(x: panel.frame.minX, y: panel.frame.maxY), mouse) }
        guard let start = dragStart else { return }
        var dx = mouse.x - start.mouse.x, dy = mouse.y - start.mouse.y
        if abs(dx) < 0.5 && abs(dy) < 0.5 { dx = translation.width; dy = -translation.height }
        movedTopLeft = NSPoint(x: start.topLeft.x + dx, y: start.topLeft.y + dy)
        layout()
    }

    func dragEnded() { dragStart = nil }

    /// 크기를 바꾸기 시작할 때: 지금 왼쪽 위를 고정해서 오른쪽 아래로 커지게
    func pinTopLeft() {
        if movedTopLeft == nil { movedTopLeft = NSPoint(x: panel.frame.minX, y: panel.frame.maxY) }
    }

    /// 다음에 열 때는 기본 자리로
    func resetPosition() { movedTopLeft = nil; dragStart = nil }

    func hide(after seconds: TimeInterval?) {
        hideWork?.cancel()
        guard let seconds else { panel.orderOut(nil); onHidden(); return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.shouldStay() {
                self.lastStay = Date()
                self.hide(after: 0.5)  // 읽는 동안은 계속 미룬다
            } else if let t = self.lastStay, Date().timeIntervalSince(t) < self.stayGrace {
                self.hide(after: 0.5)
            } else if NSMouseInRect(NSEvent.mouseLocation, self.panel.frame, false) {
                self.hide(after: 2)   // 마우스가 올라가 있으면 미룬다
            } else {
                self.lastStay = nil
                self.onHidden()
                self.panel.orderOut(nil)
            }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}

private final class BubbleNSPanel: NSPanel {
    var allowKey = false
    override var canBecomeKey: Bool { allowKey }
    override var canBecomeMain: Bool { false }

    /// 메뉴바 앱이라 편집 메뉴가 없어 ⌘C/⌘V 등이 아무 데도 안 갔다 → 여기서 입력칸에 직접 보낸다
    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        if let sel = EditKeys.action(for: e), NSApp.sendAction(sel, to: nil, from: self) { return true }
        return super.performKeyEquivalent(with: e)
    }
}

/// ⌘ 편집 단축키 → 표준 동작
enum EditKeys {
    static func action(for e: NSEvent) -> Selector? {
        guard e.type == .keyDown else { return nil }
        let mods = e.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.capsLock, .numericPad, .function])
        let key = e.charactersIgnoringModifiers?.lowercased() ?? ""
        if mods == .command {
            switch key {
            case "c": return #selector(NSText.copy(_:))
            case "v": return #selector(NSText.paste(_:))
            case "x": return #selector(NSText.cut(_:))
            case "a": return #selector(NSText.selectAll(_:))
            case "z": return Selector(("undo:"))
            default: return nil
            }
        }
        if mods == [.command, .shift], key == "z" { return Selector(("redo:")) }
        return nil
    }

    /// 숨은 편집 메뉴 (메인 창 등 다른 창에서도 ⌘C/⌘V 가 되게)
    @MainActor static func installMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); appItem.submenu = NSMenu()
        appItem.submenu?.addItem(withTitle: L("Aide 종료", "Quit Aide"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(appItem)
        let editItem = NSMenuItem(); let edit = NSMenu(title: L("편집", "Edit"))
        edit.addItem(withTitle: L("실행 취소", "Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: L("실행 복귀", "Redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: L("오려두기", "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: L("복사하기", "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: L("붙여넣기", "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: L("전체 선택", "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        let winItem = NSMenuItem(); let win = NSMenu(title: L("윈도우", "Window"))
        win.addItem(withTitle: L("닫기", "Close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        win.addItem(withTitle: L("최소화", "Minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winItem.submenu = win
        main.addItem(winItem)
        NSApp.mainMenu = main
    }
}
