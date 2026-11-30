# ADR-0018: A cap resting far off its centre rests there too, after longer

- Status: proposed
- Date: 2026-11-30
- Supersedes: ADR-0010 in part (its rule that a rest is taken only within `reach`; everything else stays)
- Related: ADR-0010 (`CapRest`), ADR-0017 (`SeizeGate` seizes a cap that rests as `CapRest` takes it); Space Glider

## Context

- Space Glider kept scrolling up while nobody touched the SpaceMouse (Tim's Mac, 2026-11-30, SpaceNavigator
  046D:C626 over USB, no 3Dconnexion helper). Its raw reports, read with `space-juggler-cli client --raw` for 12 s:
  1573 reports, every one `x 65 y 29 z -86 rx -15 ry 28 rz 0`, not one unit of wobble. On 2026-11-27 and 2026-11-29
  the same device had rested at 0 or 1.
- `CapRest` takes a rest only within `reach`, a sixth of the full scale (58 units); `x 65` and `z -86` lie beyond.
  So the holder got the whole deflection, and `SeizeGate` (ADR-0017) never found a rest: the device stayed open
  unseized for minutes, and macOS got its reports too.
- `reach` keeps a hand holding the cap still from being taken for a rest. Near the centre a hand can hold within
  `wobble` (4 units) for `settle` (1.5 s); farther out it presses against a spring and wobbles more, and not for
  several seconds. A cap pressed against its stop may report one value for as long as the hand presses.
- A cap that comes back to its middle reports all zeros, which takes any rest back (ADR-0010): a rest taken wrongly
  ends the moment a healthy cap is let go.

## Decision

- `CapRest` takes a rest in two ways: as before, a deflection within `wobble` for `settle` (1.5 s) within `reach`
  (a sixth of `deviceFullScale`); and newly a deflection within `wobble` for `farSettle` (5 s) within `farReach`
  (half of `deviceFullScale`, short of the stop).
- Both are measured in `deviceFullScale` units for every model, as `reach` was: the near rule does not grow for a
  model with a wider range (a hand at `y -60, rx -60` on a SpaceNavigator stays a hand).
- `SeizeGate` asks `CapRest` as before and so seizes a cap resting far off its centre after 5 s.
- `SpaceJuggler.version` goes to 19; the protocol stays 2.

## Consequences

- A cap resting far off its centre scrolls or steers its holder for 5 s after the device is opened, then nothing;
  the broker logs the rest. Beyond half the scale a cap is never taken as resting.
- A hand holding the cap within 4 units for 5 s between a sixth and half of the scale would be taken as rest; it
  ends with the zeros when the hand lets go. Seized in that moment, macOS would not see those zeros (ADR-0017's
  remaining risk, now also farther out).
- Seized at a rest far off its centre, macOS keeps the last deflection it saw; as with ADR-0017's worn cap, it may
  repeat it.

## Rules

- The axes a holder gets from a seized device are the deflection from its rest, only through `CapRest`.
- A rest is taken only from a deflection that stayed within `wobble` for `settle` within `reach`, or for
  `farSettle` within `farReach`; all zeros reset it.

## Enforced and verified by

- `CapRest`, `SeizeGate`.
- `CapRestTests.aCapStayingFarOffItsCentreBecomesItsRestLater` (the measured reports), `aHandFarOutWobblesAndIsNoRest`,
  `aCapHeldFarOutIsNoRest` (pressed at 300 for 20 s); `SeizeGateTests.aCapRestingFarOffItsCentreIsSeizedLater`, and a
  hand held tilted for 10 s never seized.
- At the device (Tim's Mac, 2026-11-30, the SpaceNavigator untouched at `x 65 … z -86`, Space Glider holding):
  version 19 took over from 18, opened the device, logged "the cap rests at x 65 y 29 z -86 rx -15 ry 28 rz 0"
  5.02 s later and "seized … 5.02 s after opening: cap resting off its centre".
- Open, at the device: Space Glider no longer scrolls (to be seen by Tim).
