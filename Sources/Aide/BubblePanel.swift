import AppKit
import SwiftUI

/// 화면 하단 정가운데의 작은 창. 포커스를 가져가지 않는다.
final class BubblePanel {
    private let panel: NSPanel
    private let host: NSHostingView<AnyView>
    private var hideWork: DispatchWorkItem?

    init<V: View>(rootView: V) {
        host = NSHostingView(rootView: AnyView(rootView))
        panel = NonKeyPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 60),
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

    func show() {
        hideWork?.cancel()
        layout()
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    /// 내용이 바뀌면 크기/위치를 맞춘다
    func layout() {
        let size = host.fittingSize
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let vf = screen?.visibleFrame else { return }
        let frame = NSRect(x: vf.midX - size.width / 2, y: vf.minY + 24, width: size.width, height: size.height)
        if panel.isVisible && panel.screen == screen {
            panel.setFrame(frame, display: true)   // 아래쪽 고정, 위로 커짐
        } else {
            panel.setFrame(frame, display: true)
        }
    }

    func hide(after seconds: TimeInterval?) {
        hideWork?.cancel()
        guard let seconds else { panel.orderOut(nil); return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if NSMouseInRect(NSEvent.mouseLocation, self.panel.frame, false) {
                self.hide(after: 2)   // 마우스가 올라가 있으면 미룬다
            } else {
                self.panel.orderOut(nil)
            }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }
}

private final class NonKeyPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
