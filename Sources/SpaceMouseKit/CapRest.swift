import Foundation

/// Where the cap rests (ADR-0010, ADR-0018). Read raw, an older cap whose rest has wandered off its centre keeps
/// reporting a deflection while nobody touches it – 3Dconnexion's driver zeroes that, a raw reader does not, and a
/// client sees a hand that never lets go. A deflection that stays within `wobble` becomes the cap's rest: near the
/// centre (within `reach`) after `settle`, farther out (within `farReach`) only after `farSettle`, longer than any hand
/// holds a cap that still. What is passed on is the deflection from the rest. A report of all zeros is the device
/// saying it is in the middle and takes the rest back to zero.
public struct CapRest: Sendable, Equatable {
    /// The deflection taken as the cap's middle; zero until the cap has stayed somewhere else.
    public private(set) var rest = SpaceMouseAxes.zero
    private var still = SpaceMouseAxes.zero
    private var stillSince: TimeInterval?

    /// How far a resting cap's reports wander, per axis, in device units.
    public static let wobble = 4
    /// The farthest from the centre a rest is taken after `settle`: a sixth of the full scale.
    public static let reach = SpaceMouseAxes.deviceFullScale / 6
    /// How long the cap must stay near the centre before it counts as resting: longer than a hand holds it that still.
    public static let settle: TimeInterval = 1.5
    /// The farthest from the centre a rest is taken at all, after `farSettle`: half the full scale, short of the stop,
    /// where a cap pressed against it would report one value for as long as a hand presses (ADR-0018).
    public static let farReach = SpaceMouseAxes.deviceFullScale / 2
    /// How long a cap beyond `reach` must stay before it counts as resting (ADR-0018): a SpaceNavigator untouched at
    /// `x 65 z -86` reported the same values for minutes; a hand that far out does not stay within `wobble` this long.
    public static let farSettle: TimeInterval = 5

    public init() {}

    /// The deflection from the rest for a report of `axes` at `time` (seconds of a monotonic clock).
    public mutating func corrected(_ axes: SpaceMouseAxes, at time: TimeInterval) -> SpaceMouseAxes {
        if axes.isZero {
            rest = .zero
            stillSince = nil
            return .zero
        }
        if let since = stillSince, zip(axes.all, still.all).allSatisfy({ abs($0 - $1) <= Self.wobble }) {
            let stayed = time - since
            let farthest = axes.all.map(abs).max() ?? 0
            if stayed >= Self.settle && farthest <= Self.reach || stayed >= Self.farSettle && farthest <= Self.farReach {
                rest = still
            }
        } else {
            still = axes
            stillSince = time
        }
        // Around the rest, its wobble is rest too.
        let off = zip(axes.all, rest.all).map { value, middle in
            middle != 0 && abs(value - middle) <= Self.wobble ? 0 : value - middle
        }
        return SpaceMouseAxes(x: off[0], y: off[1], z: off[2], rx: off[3], ry: off[4], rz: off[5])
    }
}
