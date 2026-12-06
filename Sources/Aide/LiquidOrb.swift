import SwiftUI
import AideCore

/// macOS 26 Liquid Glass 로 만든 물방울 로고.
/// 큰 유리 물방울 위에 실제 AI 로고를 띄우고, 작은 물방울들이 상태에 따라 큰 물방울과 붙었다 떨어진다
/// (GlassEffectContainer 안의 유리 조각은 가까워지면 물처럼 합쳐진다).
@available(macOS 26.0, *)
struct LiquidOrb: View {
    let provider: Provider
    let state: OrbState
    @ObservedObject var model: OrbModel
    var size: CGFloat
    var pokedAt: Double

    private var tint: Color {
        switch state {
        case .working: return Color.orange.opacity(0.35)
        case .error: return Color.red.opacity(0.35)
        default: return Color.black.opacity(0.18)   // 맑은 물방울 (살짝만 어둡게)
        }
    }

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let main = size * 0.6
            ZStack {
                // 유리 물방울들 (가까우면 합쳐진다)
                GlassEffectContainer(spacing: size * 0.18) {
                    ZStack {
                        ForEach(0..<3, id: \.self) { i in
                            let d = drop(i, t)
                            Circle()
                                .fill(Color.clear)
                                .frame(width: d.size, height: d.size)
                                .glassEffect(.clear.tint(tint), in: Circle())
                                .offset(x: d.offset.width, y: d.offset.height)
                        }
                        Circle()
                            .fill(Color.clear)
                            .frame(width: main * breathe(t), height: main * breathe(t))
                            .glassEffect(.clear.tint(tint).interactive(), in: Circle())
                    }
                    .frame(width: size, height: size)
                }
                // 로고는 유리 위에 (유리가 로고를 번지게 하지 않도록 컨테이너 밖)
                if let glyph = LogoGlyph.image(for: provider) {
                    Image(nsImage: glyph).resizable().interpolation(.high)
                        .frame(width: main * 0.48, height: main * 0.48)
                        .rotationEffect(.radians(logoAngle(t)))
                        .scaleEffect(breathe(t))
                        .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(width: size, height: size)
    }

    /// 큰 물방울의 숨쉬기/맥박
    private func breathe(_ t: Double) -> CGFloat {
        var s: CGFloat
        switch state {
        case .idle: s = 1 + 0.015 * CGFloat(sin(t * 1.6))
        case .listening: s = 1 + model.level * 0.16
        case .thinking: s = 1 + 0.02 * CGFloat(sin(t * 3))
        case .working: s = 1 + 0.03 * CGFloat(sin(t * 6))
        case .speaking: s = 1 + 0.06 * CGFloat(abs(sin(t * 5.2)))
        case .error: s = 1
        }
        if model.isSpeaking(), state == .idle { s = 1 + 0.06 * CGFloat(abs(sin(t * 5.2))) }
        let since = t - pokedAt
        if since >= 0 && since < 1.2 { s += 0.08 * CGFloat(exp(-since * 4) * cos(since * 18)) }   // 건드리면 출렁
        return s
    }

    /// 작은 물방울 i 의 크기와 위치. 큰 물방울 반지름(0.3) 근처에 두어 가장자리에서 볼록 튀어나오게 한다
    private func drop(_ i: Int, _ t: Double) -> (size: CGFloat, offset: CGSize) {
        let base = Double(i) * 2 * .pi / 3
        let speaking = state == .speaking || (state == .idle && model.isSpeaking())
        var angle = base + t * 0.25
        var dist: CGFloat = size * 0.2                  // 큰 물방울 안쪽에 반쯤 묻혀 살짝만 볼록
        var sz: CGFloat = size * 0.2
        switch state {
        case .listening:
            dist = size * (0.22 + model.level * 0.16)  // 목소리만큼 밖으로 튀어나온다
            sz = size * (0.18 + model.level * 0.06)
            angle = base + t * 0.6
        case .thinking, .working:
            let speed = state == .working ? 2.0 : 1.0
            angle = base + t * speed
            dist = size * (0.27 + 0.08 * CGFloat(sin(t * speed * 1.7 + Double(i) * 1.3)))   // 돌며 떨어졌다 붙는다
            sz = size * 0.16
        case .error:
            dist = size * 0.18
        default:
            if speaking {
                dist = size * (0.22 + 0.06 * CGFloat(abs(sin(t * 5.2 + Double(i)))))
                sz = size * 0.18
            }
        }
        return (sz, CGSize(width: CGFloat(cos(angle)) * dist, height: CGFloat(sin(angle)) * dist))
    }

    private func logoAngle(_ t: Double) -> Double {
        switch (provider, state) {
        case (.agy, _): return sin(t * 1.3) * 0.08
        case (_, .thinking): return t * 0.8
        case (_, .working): return t * 1.8
        default: return 0
        }
    }
}
