import AppKit
import SwiftUI
import AideCore

/// 그려진 도형 하나 (애니메이션용 id)
struct PlacedShape: Identifiable {
    let id = UUID()
    let shape: DrawShape
}

final class DrawingModel: ObservableObject {
    @Published var shapes: [PlacedShape] = []
}

/// 화면 위 투명 막 + 그림판(칠판) 관리
@MainActor
final class DrawingController {
    private let screenModel = DrawingModel()
    private let boardModel = DrawingModel()
    private var overlays: [NSWindow] = []
    private var dismissPanel: NSPanel?
    private var board: NSPanel?
    /// 그림판 창을 띄울 위치 계산용 (말풍선 위)
    var bubbleFrame: () -> NSRect? = { nil }
    /// 화면이나 그림판에 표시 중인 그림이 있는지
    var hasDrawings: Bool { !screenModel.shapes.isEmpty || !boardModel.shapes.isEmpty }

    static let boardSize = CGSize(width: 720, height: 440)

    private let anchors = TextAnchor()

    func apply(_ cmd: DrawCommand) {
        let model = cmd.target == .screen ? screenModel : boardModel
        if cmd.clear { model.shapes.removeAll() }
        // 글자로 가리킨 도형("find")은 화면에서 그 글자를 찾아 정확한 자리에 그린다
        let pending = cmd.shapes.compactMap { if case .anchored(let a) = $0 { return a } else { return nil } }
        let plain = cmd.shapes.filter { if case .anchored = $0 { return false } else { return true } }
        if !pending.isEmpty, cmd.target == .screen {
            anchors.resolve(pending) { [weak self] shapes in
                guard let self, !shapes.isEmpty else { return }
                self.screenModel.shapes += shapes.map { PlacedShape(shape: $0) }
                self.showOverlays()
            }
        }
        model.shapes += plain.map { PlacedShape(shape: $0) }
        if plain.isEmpty, !pending.isEmpty { return }   // 찾는 동안 기다린다
        switch cmd.target {
        case .screen:
            if screenModel.shapes.isEmpty { clearScreen() } else { showOverlays() }
        case .board:
            if boardModel.shapes.isEmpty { board?.orderOut(nil) } else { showBoard() }
        }
    }

    func clearAll() {
        clearScreen()
        boardModel.shapes.removeAll()
        board?.orderOut(nil)
    }

    func clearScreen() {
        anchors.cancel()
        screenModel.shapes.removeAll()
        overlays.forEach { $0.orderOut(nil) }
        dismissPanel?.orderOut(nil)
    }

    // MARK: 화면 위 투명 막 (클릭은 통과)

    private func showOverlays() {
        if overlays.isEmpty {
            let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
            for screen in NSScreen.screens {
                let w = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
                w.isOpaque = false
                w.backgroundColor = .clear
                w.hasShadow = false
                w.ignoresMouseEvents = true
                w.level = .statusBar
                w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
                // AI 좌표(주 화면 왼쪽 위 0,0) → 이 창 안의 좌표
                let f = screen.frame
                let originTopLeft = CGPoint(x: f.minX, y: primaryHeight - f.maxY)
                w.contentView = NSHostingView(rootView: CanvasView(model: screenModel, origin: originTopLeft))
                overlays.append(w)
            }
        }
        overlays.forEach { $0.orderFrontRegardless() }
        showDismissButton()
    }

    /// 화면 위 그림을 사용자가 원할 때 직접 닫을 수 있는 작은 버튼 (자동으로 사라지지 않는다)
    private func showDismissButton() {
        if dismissPanel == nil {
            let host = NSHostingView(rootView: ScreenDrawDismissView { [weak self] in
                self?.clearScreen()
            })
            let size = host.fittingSize
            let p = NSPanel(contentRect: NSRect(origin: .zero, size: size),
                            styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            p.hidesOnDeactivate = false
            p.contentView = host
            dismissPanel = p
        }
        guard let p = dismissPanel else { return }
        let screen = NSScreen.screens.first ?? NSScreen.main
        if let vf = screen?.visibleFrame {
            p.setFrameOrigin(NSPoint(x: vf.maxX - p.frame.width - 16, y: vf.maxY - p.frame.height - 16))
        }
        p.orderFrontRegardless()
    }

    // MARK: 그림판

    /// 말풍선 크기가 바뀌면 그림판을 그 위로 다시 옮긴다
    func repositionBoard() {
        guard let p = board, p.isVisible else { return }
        placeBoard(p)
    }

    // 끌어서 옮긴 자리 (앱을 끌 때까지 기억 — 다음 그림도 거기에)
    private var boardTopLeft: NSPoint?
    private var boardDragStart: (topLeft: NSPoint, mouse: NSPoint)?

    func boardDragChanged() {
        guard let p = board else { return }
        let m = NSEvent.mouseLocation   // 화면 절대 좌표로 계산해야 창이 움직여도 떨리지 않는다
        if boardDragStart == nil { boardDragStart = (NSPoint(x: p.frame.minX, y: p.frame.maxY), m) }
        guard let s = boardDragStart else { return }
        let tl = NSPoint(x: s.topLeft.x + m.x - s.mouse.x, y: s.topLeft.y + m.y - s.mouse.y)
        boardTopLeft = tl
        p.setFrameTopLeftPoint(tl)
    }

    func boardDragEnded() { boardDragStart = nil }

    private func placeBoard(_ p: NSPanel) {
        if let tl = boardTopLeft, NSScreen.screens.contains(where: { $0.frame.insetBy(dx: -40, dy: -40).contains(tl) }) {
            p.setFrameTopLeftPoint(tl)   // 사용자가 옮겨 둔 자리 (화면을 빼서 사라졌으면 기본 자리로)
            return
        }
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let vf = screen?.visibleFrame else { return }
        let size = p.frame.size
        let bottom = (bubbleFrame()?.maxY ?? vf.minY + 120) + 12
        p.setFrameOrigin(NSPoint(x: vf.midX - size.width / 2, y: min(bottom, vf.maxY - size.height)))
    }

    private func showBoard() {
        if board == nil {
            let p = NSPanel(contentRect: NSRect(origin: .zero, size: CGSize(width: Self.boardSize.width + 24, height: Self.boardSize.height + 48)),
                            styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.level = .statusBar
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.hidesOnDeactivate = false
            p.contentView = NSHostingView(rootView: BoardView(model: boardModel, onClose: { [weak self] in
                self?.boardModel.shapes.removeAll(); self?.board?.orderOut(nil)
            }, onDragChanged: { [weak self] in self?.boardDragChanged() },
               onDragEnded: { [weak self] in self?.boardDragEnded() }))
            board = p
        }
        guard let p = board else { return }
        placeBoard(p)
        p.orderFrontRegardless()
    }
}

// MARK: - 그리기

struct CanvasView: View {
    @ObservedObject var model: DrawingModel
    /// 이 캔버스의 왼쪽 위가 AI 좌표계에서 어디인지
    var origin: CGPoint = .zero

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(model.shapes) { s in
                ShapeView(shape: s.shape, origin: origin)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
    }
}

struct ScreenDrawDismissView: View {
    var onClose: () -> Void

    var body: some View {
        Button(action: onClose) {
            HStack(spacing: 5) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
                Text(L("그림 지우기", "Clear Drawing")).font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.18)))
        }
        .buttonStyle(.plain)
        .help(L("화면 그림 지우기 (Esc)", "Clear screen drawing (Esc)"))
    }
}

struct BoardView: View {
    @ObservedObject var model: DrawingModel
    var onClose: () -> Void
    var onDragChanged: () -> Void = {}
    var onDragEnded: () -> Void = {}

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Image(systemName: "line.3.horizontal").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary)
                Text(L("그림판", "Board")).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).frame(width: 22, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(.secondary)
            }
            CanvasView(model: model)
                .frame(width: DrawingController.boardSize.width, height: DrawingController.boardSize.height)
                .background(Color(white: 0.11), in: RoundedRectangle(cornerRadius: 8))
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        // 어디를 잡아도 끌어서 옮긴다 (✕ 버튼 누르기는 그대로)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 2, coordinateSpace: .global)
            .onChanged { _ in onDragChanged() }
            .onEnded { _ in onDragEnded() })
        .help(L("끌어서 옮기기", "Drag to move"))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.08)))
    }
}

/// 도형 하나 — 선은 그려지듯이, 글자는 서서히 나타난다
struct ShapeView: View {
    let shape: DrawShape
    let origin: CGPoint
    @State private var progress: CGFloat = 0

    private func p(_ pt: Pt) -> CGPoint { CGPoint(x: pt.x - origin.x, y: pt.y - origin.y) }
    private func r(_ rc: DRect) -> CGRect { CGRect(x: rc.x - origin.x, y: rc.y - origin.y, width: rc.w, height: rc.h) }

    var body: some View {
        content
            .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
            .onAppear { withAnimation(.easeOut(duration: 0.6)) { progress = 1 } }
    }

    @ViewBuilder private var content: some View {
        switch shape {
        case .arrow(let from, let to, let c):
            ArrowShape(from: p(from), to: p(to)).trim(from: 0, to: progress)
                .stroke(color(c), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
        case .circle(let center, let radius, let c):
            let cc = p(center)
            Ellipse().trim(from: 0, to: progress)
                .stroke(color(c), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .frame(width: radius * 2, height: radius * 2)
                .position(cc)
        case .box(let rect, let c):
            let rr = r(rect)
            RoundedRectangle(cornerRadius: 6).trim(from: 0, to: progress)
                .stroke(color(c), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .frame(width: rr.width, height: rr.height)
                .position(x: rr.midX, y: rr.midY)
        case .highlight(let rect, let c):
            let rr = r(rect)
            RoundedRectangle(cornerRadius: 4).fill(color(c).opacity(0.28))
                .frame(width: rr.width * progress, height: rr.height)
                .position(x: rr.minX + rr.width * progress / 2, y: rr.midY)
        case .text(let at, let text, let size, let c):
            let pt = p(at)
            Text(text).font(.system(size: size, weight: .semibold)).foregroundStyle(color(c))
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Color.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 6))
                .fixedSize()
                .opacity(progress)
                .position(pt)   // at = 글의 가운데 (AI 가 대개 칸의 가운데 좌표를 준다)
        case .number(let at, let n, let c):
            Text("\(n)").font(.system(size: 15, weight: .bold)).foregroundStyle(.black)
                .frame(width: 28, height: 28)
                .background(color(c), in: Circle())
                .scaleEffect(progress)
                .position(p(at))
        case .line(let points, let c):
            Path { path in
                path.addLines(points.map(p))
            }
            .trim(from: 0, to: progress)
            .stroke(color(c), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
        case .anchored:
            EmptyView()   // 그리기 전에 TextAnchor 가 실제 도형으로 바꾼다
        }
    }

    private func color(_ c: DrawColor) -> Color {
        switch c {
        case .red: return Color(red: 1, green: 0.27, blue: 0.23)
        case .yellow: return Color(red: 1, green: 0.84, blue: 0.04)
        case .blue: return Color(red: 0.25, green: 0.6, blue: 1)
        case .green: return Color(red: 0.2, green: 0.84, blue: 0.4)
        case .white: return .white
        case .orange: return Color(red: 1, green: 0.6, blue: 0.1)
        }
    }
}

struct ArrowShape: Shape {
    let from: CGPoint, to: CGPoint
    func path(in _: CGRect) -> Path {
        var p = Path()
        p.move(to: from)
        p.addLine(to: to)
        let angle = atan2(to.y - from.y, to.x - from.x)
        let head: CGFloat = 16, spread: CGFloat = .pi / 7
        p.move(to: to)
        p.addLine(to: CGPoint(x: to.x - head * cos(angle - spread), y: to.y - head * sin(angle - spread)))
        p.move(to: to)
        p.addLine(to: CGPoint(x: to.x - head * cos(angle + spread), y: to.y - head * sin(angle + spread)))
        return p
    }
}
