import Foundation
import Testing
@testable import AideCore

@Suite struct DropletPhysicsTests {
    @Test func rayleighFrequencyRatios() {
        // ω_n² ∝ n(n−1)(n+2)  (Rayleigh, free drop)
        let p = DropletPhysics()
        #expect(abs(p.omega(3) / p.omega(2) - (30.0 / 8).squareRoot()) < 1e-9)
        #expect(abs(p.omega(4) / p.omega(2) - 3.0) < 1e-9)
    }
    @Test func lambDampingRatios() {
        // β_n ∝ (n−1)(2n+1)  (Lamb, viscous damping)
        let p = DropletPhysics()
        #expect(abs(p.beta(3) / p.beta(2) - 14.0 / 5) < 1e-9)
        #expect(abs(p.beta(5) / p.beta(2) - 44.0 / 5) < 1e-9)
    }
    @Test func tapRingsThenDecays() {
        var p = DropletPhysics()
        p.tap(angle: 0, strength: 1)
        var peak = 0.0
        for _ in 0..<30 { p.step(dt: 1.0 / 60, drive: 0); peak = max(peak, p.energy) }
        #expect(peak > 0)
        for _ in 0..<(60 * 6) { p.step(dt: 1.0 / 60, drive: 0) }
        #expect(p.energy < peak * 0.01)   // 6초 뒤에는 거의 잦아든다
    }
    @Test func highModesDieFasterThanLow() {
        var p = DropletPhysics()
        p.tap(angle: 0.3, strength: 1)
        for _ in 0..<60 { p.step(dt: 1.0 / 60, drive: 0) }
        #expect(p.modeEnergy(6) < p.modeEnergy(2))
    }
    @Test func mode2OscillatesAtItsFrequency() {
        // 2번 모드만 건드리면 그 주기로 부호가 바뀐다
        var p = DropletPhysics()
        p.setMode(2, cos: 0.05)
        var crossings = 0
        var prev = p.cosCoef(2)
        let seconds = 3.0
        for _ in 0..<Int(seconds * 240) {
            p.step(dt: 1.0 / 240, drive: 0)
            let now = p.cosCoef(2)
            if (prev > 0) != (now > 0) { crossings += 1 }
            prev = now
        }
        let expected = seconds * p.omega(2) / .pi      // 반주기마다 한 번
        #expect(abs(Double(crossings) - expected) <= 2)
    }
    @Test func radiusStaysBounded() {
        var p = DropletPhysics()
        for _ in 0..<600 { p.step(dt: 1.0 / 60, drive: 3) }
        for i in 0..<64 {
            let r = p.radius(at: Double(i) / 64 * 2 * .pi)
            #expect(r > 0.6 && r < 1.4)
        }
    }
}
