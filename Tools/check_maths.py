"""Second implementation of the core's maths, checked against the same outside references as the Swift tests.

It shows that the formulas, the dataset and the expected values agree. It does NOT test the Swift code.
Usage: python Tools/check_maths.py
"""
import json, math, pathlib

DATA = json.loads((pathlib.Path(__file__).parent.parent / "Core/Sources/Resources/pa28-181-vb2960r1.json").read_text(encoding="utf-8"))
SCALE, N = 288.15 / 0.0065 / 0.3048, 5.25588


def near(name, got, want, tolerance):
    assert abs(got - want) <= tolerance, f"{name}: got {got}, want {want} within {tolerance}"
    print(f"ok  {name}: {got:.3f} (reference {want})")


def pressure_altitude(elevation, inhg):
    return elevation + SCALE * (1 - (inhg / 29.92126) ** (1 / N))


def density_altitude(pa, oat):
    sigma = (1 - pa / SCALE) ** N * 288.15 / (oat + 273.15)
    return SCALE * (1 - sigma ** (1 / (N - 1)))


def line(x, points):
    points = sorted(points)
    assert points[0][0] <= x <= points[-1][0], "outside published data"
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        if x0 <= x <= x1:
            return y0 + (y1 - y0) * (x - x0) / (x1 - x0)


def cruise(power, pa, oat):
    rows = next(t for t in DATA["cruise"] if t["percentPower"] == power)["rows"]
    deviation, out = oat - (15 - pa / 500), []
    for key in ("rpm", "tasKt"):
        by_alt = {}
        for r in rows:
            if key in r:
                by_alt.setdefault(r["pressureAltitudeFt"], []).append((r["isaDeviationC"], r[key]))
        near_alts = {max(a for a in by_alt if a <= pa), min(a for a in by_alt if a >= pa)}
        points = [(a, line(deviation, by_alt[a])) for a in near_alts]
        out.append(line(pa, points) if len(points) > 1 else points[0][1])
    return out


for inhg, alt in ((29.9213, 0), (28.8557, 1000), (27.8210, 2000), (31.0190, -1000)):
    near(f"pressure altitude at {inhg} inHg", pressure_altitude(0, inhg), alt, 2)
near("density altitude, ISA 5,000 ft", density_altitude(5000, 5.094), 5000, 5)
near("density altitude, ISA 10,000 ft", density_altitude(10000, -4.812), 10000, 5)
near("density altitude, 8,000 ft and 16.64 C", density_altitude(8000, 16.64), 10000, 10)

near("65% RPM, POH Fig. 5-19 example", cruise(65, 7375, 0.25)[0], 2487, 5)
near("65% RPM by hand, 1,000 ft ISA+5", cruise(65, 1000, 18)[0], 2421.25, 1e-6)
near("75% TAS cell, 5,000 ft 30 C", cruise(75, 5000, 30)[1], 125, 1e-6)

arm = DATA["loading"]
ramp_w = 1582 + 500 + 188 + 48 * arm["fuelLbPerGal"]
ramp_m = 136843 + 500 * arm["frontSeatArmIn"] + 188 * arm["rearSeatArmIn"] + 288 * arm["fuelArmIn"]
near("POH Fig. 6-9 ramp weight", ramp_w, 2558, 1e-9)
near("POH Fig. 6-9 ramp moment", ramp_m, 226656, 1)
near("POH Fig. 6-9 takeoff moment", ramp_m - 8 * arm["fuelArmIn"], 225896, 1)
near("POH Fig. 6-9 takeoff CG", (ramp_m - 8 * arm["fuelArmIn"]) / 2550, 88.6, 0.05)
near("forward limit at 2,300 lb", line(2300, [(p["weightLb"], p["cgIn"]) for p in DATA["envelope"]["forwardLimit"]]), 85.3, 1e-9)
near("30 degree crosswind, 20 kt", 20 * math.sin(math.radians(30)), 10, 1e-9)
print("All reference values agree.")
