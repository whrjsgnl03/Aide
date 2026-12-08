import Foundation

/// 물방울 테두리 진동 (실제 물리 공식 기반).
///
/// 테두리 r(θ) = 1 + Σ_n [c_n cos nθ + s_n sin nθ],  n = 2…8
/// 각 모드는 감쇠 진동자:  ẍ + 2β_n ẋ + ω_n² x = F
/// - 진동수: Rayleigh(1879) 자유 물방울  ω_n² ∝ n(n−1)(n+2)
/// - 감쇠:   Lamb(1881) 점성 감쇠        β_n ∝ (n−1)(2n+1)
/// 짧은 물결(높은 n)일수록 빨리 떨고(모세관파 ω² = σk³/ρ 와 같은 경향) 빨리 잦아든다.
/// 화면용이라 기준값(2번 모드 진동수·감쇠)만 보기 좋게 정하고, 모드 사이 비율은 공식 그대로 쓴다.
public struct DropletPhysics {
    public static let modes = Array(2...8)
    /// 2번 모드(타원 출렁임) 진동수 [rad/s] — 약 1.1Hz
    public var omega2 = 2 * Double.pi * 1.1
    /// 2번 모드 감쇠율 [1/s] — 약 1.4초면 1/e 로
    public var beta2 = 0.45

    private var c = [Double](repeating: 0, count: 7), s = [Double](repeating: 0, count: 7)
    private var vc = [Double](repeating: 0, count: 7), vs = [Double](repeating: 0, count: 7)
    private var rng = SystemRandomNumberGenerator()
    static let limit = 0.26          // 모드 하나가 넘지 않을 크기 (모양이 깨지지 않게)

    public init() {}

    public func omega(_ n: Int) -> Double { omega2 * (Double(n * (n - 1) * (n + 2)) / 8).squareRoot() }
    public func beta(_ n: Int) -> Double { beta2 * Double((n - 1) * (2 * n + 1)) / 5 }

    /// 한 점을 톡 친다: 그 방향으로 모든 모드에 속도를 준다 (높은 모드일수록 약하게 — 손끝이 뾰족하지 않다)
    public mutating func tap(angle: Double, strength: Double) {
        for (i, n) in Self.modes.enumerated() {
            let w = strength * 0.9 / Double(n)
            vc[i] += w * cos(Double(n) * angle)
            vs[i] += w * sin(Double(n) * angle)
        }
    }

    /// 한쪽으로 잡아당기는 힘(가속도) — 끌기·쏠림
    public mutating func push(angle: Double, strength: Double) {
        for (i, n) in Self.modes.prefix(2).enumerated() {
            vc[i] += strength * cos(Double(n) * angle)
            vs[i] += strength * sin(Double(n) * angle)
        }
    }

    /// 기준 프레임 간격 (60fps) — 프레임레이트가 달라져도 출렁임 속도·세기가 같게 유지한다
    private static let refDt = 1.0 / 60.0

    /// drive: 무작위로 흔드는 세기 (공기·목소리·말소리). 0 이면 자유 진동.
    public mutating func step(dt: Double, drive: Double) {
        let h = min(max(0, dt), 0.25)
        guard h > 0 else { return }
        // 낮은 프레임레이트(10~15fps)에서도 느려지거나 불안정해지지 않게 1/60초 단위로 나눠 적분
        let chunks = max(1, Int(ceil(h / Self.refDt)))
        let chunkDt = h / Double(chunks)
        let sub = 4, d = chunkDt / Double(sub)
        // 백색잡음 충격의 분산이 시간당 일정하게 유지되도록 √(refDt / chunkDt) 로 보정
        let noiseScale = (Self.refDt / chunkDt).squareRoot()
        for _ in 0..<chunks {
            for (i, n) in Self.modes.enumerated() {
                let w = omega(n), b = beta(n)
                // 무작위 힘: 낮은 모드에 더 (큰 출렁임이 주가 되게)
                let kick = drive / Double(n * n) * 6 * noiseScale
                let fc = kick == 0 ? 0 : kick * gaussian()
                let fs = kick == 0 ? 0 : kick * gaussian()
                for _ in 0..<sub {
                    // 반암시적 오일러 (주파수가 높아도 안정)
                    vc[i] += (fc - 2 * b * vc[i] - w * w * c[i]) * d
                    vs[i] += (fs - 2 * b * vs[i] - w * w * s[i]) * d
                    c[i] += vc[i] * d
                    s[i] += vs[i] * d
                }
                // 부드럽게 한계를 둔다 (딱 잘리면 출렁임이 멈칫해 보인다)
                c[i] = Self.limit * tanh(c[i] / Self.limit)
                s[i] = Self.limit * tanh(s[i] / Self.limit)
            }
        }
    }

    /// θ 방향의 반지름 (1 = 기본)
    public func radius(at th: Double) -> Double {
        var w = 0.0
        for (i, n) in Self.modes.enumerated() { w += c[i] * cos(Double(n) * th) + s[i] * sin(Double(n) * th) }
        return 1 + 0.32 * tanh(w / 0.32)      // 아무리 세도 ±32% 안에서 둥글게
    }

    public var energy: Double { Self.modes.indices.reduce(0) { $0 + modeEnergy(Self.modes[$1]) } }
    public func modeEnergy(_ n: Int) -> Double {
        let i = n - 2, w = omega(n)
        return 0.5 * (vc[i] * vc[i] + vs[i] * vs[i]) + 0.5 * w * w * (c[i] * c[i] + s[i] * s[i])
    }
    public func cosCoef(_ n: Int) -> Double { c[n - 2] }
    public mutating func setMode(_ n: Int, cos value: Double) { c[n - 2] = value }

    /// 표준정규 난수 (박스–뮬러)
    private mutating func gaussian() -> Double {
        let u1 = Double.random(in: Double.ulpOfOne..<1, using: &rng), u2 = Double.random(in: 0..<1, using: &rng)
        return (-2 * log(u1)).squareRoot() * cos(2 * .pi * u2)
    }
}
