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


def distance(phase, flaps, over50, pa, oat, weight, wind):
    c = next(c for c in DATA["distanceCharts"] if (c["phase"], c["flapsDeg"], c["over50Ft"]) == (phase, flaps, over50))
    alts = [(a["pressureAltitudeFt"], line(oat + (pa - a["pressureAltitudeFt"]) / 500, zip(a["oatC"], a["ft"])))
            for a in c["altitudes"] if abs(a["pressureAltitudeFt"] - pa) < 2000 and a["oatC"][0] <= oat + (pa - a["pressureAltitudeFt"]) / 500 <= a["oatC"][-1]]
    d = line(pa, alts) if len(alts) > 1 else alts[0][1]
    if weight < c["weightsLb"][0]:
        d = line(d, [(w[0], line(weight, [p for p in zip(c["weightsLb"], w) if p[1] is not None])) for w in c["weightLines"]
                     if weight >= min(p[0] for p in zip(c["weightsLb"], w) if p[1] is not None)])
    if wind:
        lines, top = (c["headwindLines"], c["headwindMaxKt"]) if wind > 0 else (c["tailwindLines"], c["tailwindMaxKt"])
        d = line(d, [(a, a + (b - a) * abs(wind) / top) for a, b in lines])
    return d


for flaps, over50, printed in ((0, True, 1907), (25, True, 1674), (0, False, 1073), (25, False, 1071)):
    near(f"POH takeoff example, flaps {flaps}, over 50 ft {over50}", distance("takeoff", flaps, over50, 2000, 23, 2400, 8), printed, printed * 0.01)
for over50, printed in ((True, 1290), (False, 820)):
    near(f"POH landing example, over 50 ft {over50}", distance("landing", 40, over50, 2500, 21, 2240, 5), printed, printed * 0.01)


def on_lines(lines, pa, oat):
    """Between the two altitude lines around pa, at the same distance from the standard temperature."""
    alts = {max(a["pressureAltitudeFt"] for a in lines if a["pressureAltitudeFt"] <= pa), min(a["pressureAltitudeFt"] for a in lines if a["pressureAltitudeFt"] >= pa)}
    points = [(a["pressureAltitudeFt"], line(oat + (pa - a["pressureAltitudeFt"]) / 500, zip(a["oatC"], a["values"]))) for a in lines if a["pressureAltitudeFt"] in alts]
    return line(pa, points) if len(points) > 1 else points[0][1]


def travel(phase, pa, oat):
    c = next(c for c in DATA["travelCharts"] if c["phase"] == phase)
    at = on_lines(c["altitudes"], pa, oat)
    return [line(at, zip(c["scale"], c[key])) for key in ("minutes", "fuelGal", "distanceNm")]


near("POH rate of climb example", on_lines(DATA["climbRate"]["altitudes"], 4000, 19), 487, 5)
# The examples print whole numbers, and their arrows are drawn a little beside the curves.
for phase, pa, oat, printed, tolerance in (("climb", 6000, 15, (12, 4, 17), (1, 0.5, 1)), ("climb", 2000, 23, (3, 2, 5), (1, 0.5, 1)),
                                           ("descent", 6000, 15, (16, 3.2, 33), (1, 0.1, 1.5)), ("descent", 2500, 21, (6, 1.3, 13), (1, 0.1, 1.5))):
    for name, got, want, near_enough in zip(("min", "gal", "nm"), travel(phase, pa, oat), printed, tolerance):
        near(f"POH {phase} example, {pa} ft, {name}", got, want, near_enough)

# Fig. 5-17 read by eye off an enlarged scan, at two heavy grid lines and two points on the ISA line.
climb = next(t for t in DATA["travelCharts"] if t["phase"] == "climb")
for at, readings in ((7, (18.5, 5.93, 26.6)), (8, (23.0, 6.95, 33.2))):
    for curve, want, tolerance in zip(("minutes", "fuelGal", "distanceNm"), readings, (0.5, 0.15, 0.5)):
        near(f"Fig. 5-17 by eye, grid line {at}, {curve}", climb[curve][climb["scale"].index(at)], want, tolerance)
for pa, oat, want in ((10000, -5, 7.87), (5000, 5, 3.93)):
    near(f"Fig. 5-17 by eye, {pa} ft line at ISA", on_lines(climb["altitudes"], pa, oat), want, 0.05)


def fuel(start, cruise_point, end, power, trip, headwind, reserve_min, board, taxi_lb):
    """(needed, on landing, trip gal, trip min, range nm, endurance min). A tailwind only counts in cruise."""
    flow = next(t for t in DATA["cruise"] if t["percentPower"] == power)["fuelFlowGPH"]
    parts = [[b - a for a, b in zip(travel(phase, *low), travel(phase, *cruise_point))] for phase, low in (("climb", start), ("descent", end))]
    minutes, gal, nm = (sum(p[i] for p in parts) for i in range(3))
    nm -= max(headwind, 0) * minutes / 60
    speed = cruise(power, *cruise_point)[1] - headwind
    hours, taxi, reserve = (trip - nm) / speed, taxi_lb / arm["fuelLbPerGal"], reserve_min / 60 * flow
    burn = gal + hours * flow
    spare = (board - taxi - gal - reserve) / flow
    return taxi + burn + reserve, board - taxi - burn, burn, minutes + hours * 60, nm + spare * speed, minutes + spare * 60


# Climb and descent from the printed examples (9 min, 2 gal, 12 nm and 10 min, 1.9 gal, 20 nm), then one hour at
# 9.5 gal/h and about 115 kt: 13.4 gal and 79 min. With 8 lb taxi and 45 min reserve 21.9 gal are needed.
got = fuel((2000, 23), (6000, 15), (2500, 21), 65, 147, 0, 45, 40, 8)
for name, value, want, tolerance in (("needed", got[0], 21.9, 0.5), ("on landing", got[1], 25.3, 0.5), ("trip", got[2], 13.4, 0.5), ("minutes", got[3], 79, 3)):
    near(f"fuel plan by hand, {name}", value, want, tolerance)
print("All reference values agree.")
