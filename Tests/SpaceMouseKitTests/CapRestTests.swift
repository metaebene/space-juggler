import Testing
@testable import SpaceMouseKit

/// Where the cap rests (ADR-0010).
struct CapRestTests {
    /// Reports every 16 ms from `start` for `seconds`, each the cap at `axes`; the last one passed on.
    private func hold(_ rest: inout CapRest, _ axes: SpaceMouseAxes, from start: Double, for seconds: Double) -> SpaceMouseAxes {
        var passed = SpaceMouseAxes.zero
        var t = start
        while t <= start + seconds {
            passed = rest.corrected(axes, at: t)
            t += 0.016
        }
        return passed
    }

    @Test func aCapStayingOffItsCentreBecomesItsRest() {
        // A report of Kugelblitz (2026-10-25): an old SpaceNavigator untouched a little beyond the client's dead zone.
        var rest = CapRest()
        let off = SpaceMouseAxes(y: 32, rz: -30)
        #expect(hold(&rest, off, from: 0, for: 1) == off, "not yet: a hand may hold it")
        #expect(hold(&rest, off, from: 1, for: 1) == .zero)
        #expect(rest.rest == off)
        #expect(rest.corrected(SpaceMouseAxes(y: 35, rz: -28), at: 2.1) == .zero, "its wobble is rest too")
        // A hand from there: the deflection from the rest.
        #expect(rest.corrected(SpaceMouseAxes(x: 200, y: 32, rz: -30), at: 2.2) == SpaceMouseAxes(x: 200))
        // The device in its middle takes the rest back.
        #expect(rest.corrected(.zero, at: 2.3) == .zero)
        #expect(rest.rest == .zero)
        #expect(rest.corrected(off, at: 2.4) == off)
    }

    @Test func aMovingCapIsNoRest() {
        var rest = CapRest()
        var t = 0.0
        for i in 0..<300 {
            _ = rest.corrected(SpaceMouseAxes(x: 20 + (i % 20)), at: t)   // a slow push, back and forth
            t += 0.016
        }
        #expect(rest.rest == .zero)
    }

    @Test func aCapStayingFarOffItsCentreBecomesItsRestLater() {
        // Measured 2026-11-30 (ADR-0018): a SpaceNavigator untouched, the same report for minutes, beyond `reach`.
        var rest = CapRest()
        let off = SpaceMouseAxes(x: 65, y: 29, z: -86, rx: -15, ry: 28)
        #expect(hold(&rest, off, from: 0, for: CapRest.settle + 1) == off, "beyond reach: not after settle")
        #expect(hold(&rest, off, from: CapRest.settle + 1.016, for: CapRest.farSettle - CapRest.settle - 1.1) == off)
        #expect(rest.rest == .zero)
        #expect(hold(&rest, off, from: CapRest.farSettle - 0.05, for: 0.1) == .zero)
        #expect(rest.rest == off)
        #expect(rest.corrected(SpaceMouseAxes(x: 63, y: 30, z: -84, rx: -15, ry: 29), at: 6) == .zero)
        // A hand from there gets through; the device in its middle takes the rest back.
        #expect(rest.corrected(SpaceMouseAxes(x: 65, y: 129, z: -86, rx: -15, ry: 28), at: 6.1) == SpaceMouseAxes(y: 100))
        #expect(rest.corrected(.zero, at: 6.2) == .zero)
        #expect(rest.rest == .zero)
    }

    @Test func aHandFarOutWobblesAndIsNoRest() {
        var rest = CapRest()
        var t = 0.0
        for i in 0..<1000 {
            _ = rest.corrected(SpaceMouseAxes(y: -120 - (i / 3) % 8, rx: 90), at: t)   // held, never quite still
            t += 0.016
        }
        #expect(rest.rest == .zero)
    }

    @Test func aCapHeldFarOutIsNoRest() {
        // Pressed against the stop, a cap may report one value for as long as the hand presses: beyond `farReach`.
        var rest = CapRest()
        let pushed = SpaceMouseAxes(z: 300)
        #expect(hold(&rest, pushed, from: 0, for: 20) == pushed)
        #expect(rest.rest == .zero)
    }
}
