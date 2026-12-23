"""Makes the sheet an instructor uses to compare the app's numbers with the POH. Print the result or save it as PDF.

Usage: python -X utf8 Tools/make_check_sheet.py <output.html>
Everything comes from the dataset, so make a new sheet whenever the dataset changes.
"""
import contextlib, functools, html, io, math, sys
with contextlib.redirect_stdout(io.StringIO()):
    import check_maths as cm

D = cm.DATA
# The same number as `fingerprint` in AircraftDataset.swift.
MARK = f'{functools.reduce(lambda h, b: ((h ^ b) * 0x100000001b3) % 2**64, cm.pathlib.Path(cm.__file__).parent.parent.joinpath("Core/Sources/Resources/pa28-181-vb2960r1.json").read_bytes().replace(b"\r\n", b"\n"), 0xcbf29ce484222325):016x}'
e = lambda v: html.escape(f"{v:,.10g}" if isinstance(v, (int, float)) else str(v))
page = lambda s: f'{e(s["item"])}, page {e(s["page"])}'
BOX = '<td class="box">☐</td>'

def table(head, rows, cls=""):
    return f'<table class="{cls}"><thead><tr>' + "".join(f"<th>{h}</th>" for h in head) + "</tr></thead><tbody>" + "".join(f"<tr>{''.join(r)}</tr>" for r in rows) + "</tbody></table>"

td = lambda v: f"<td>{e(v)}</td>"
blank = '<td class="blank"></td>'

L, A, V = D["limits"], D["loading"], D["envelope"]
values = [("Max ramp weight", f'{L["maxRampLb"]:,} lb', L), ("Max takeoff weight", f'{L["maxTakeoffLb"]:,} lb', L), ("Max landing weight", f'{L["maxLandingLb"]:,} lb', L),
          ("Seats", L["maxSeats"], L), ("Fuel, total", f'{L["totalFuelGal"]} gal', L), ("Fuel, usable", f'{L["usableFuelGal"]} gal', L),
          ("Front seats, arm", f'{A["frontSeatArmIn"]} in', A), ("Rear seat, arm", f'{A["rearSeatArmIn"]} in', A), ("Fuel, arm", f'{A["fuelArmIn"]} in', A),
          ("Fuel weight", f'{A["fuelLbPerGal"]} lb/gal', A), ("Start, taxi and run-up fuel", f'{A["taxiFuelAllowanceLb"]} lb', A)]
values += [(f'Forward CG limit at {p["weightLb"]:,} lb' + (" and below" if i == 0 else ""), f'{p["cgIn"]} in', V) for i, p in enumerate(V["forwardLimit"])]
values += [("Aft CG limit, all weights", f'{V["aftLimitIn"]} in', V), ("Demonstrated crosswind", f'{D["demonstratedCrosswindKt"]} kt', {"source": D["demonstratedCrosswindSource"]})]
values += [(f'{r["group"]}: {r["name"]}', r["value"], r) for r in D["reference"]]

def cruise(t):
    rows, last = [], None
    for r in t["rows"]:
        alt = r["pressureAltitudeFt"]
        rows.append([td(alt if alt != last else ""), td(f'{r["isaDeviationC"]:+g}'), td(r["oatC"]), td(r["rpm"]), td(r.get("tasKt") or "blank"), BOX]); last = alt
    return f'<div class="part"><h3>{t["percentPower"]}% power, {t["fuelFlowGPH"]} gal/h</h3><p>{page(t["source"])}</p>' + table(["Press. alt. ft", "ISA °C", "OAT °C", "RPM", "KTAS", "OK"], rows) + "</div>"

TAKEOFF = [(0, 15, 2550, 0), (1000, 30, 2300, 0), (3000, 10, 2450, 12), (4000, 35, 2100, 10), (5000, 20, 2200, 5), (6500, 0, 2350, -3), (8000, 25, 2500, 0)]
LANDING = [(0, 15, 2550, 0), (1000, 30, 2300, 0), (3000, 10, 2450, 3), (4000, 30, 2100, 0), (5000, 20, 2400, 5), (6500, 0, 2350, -3), (7000, 25, 2500, 0)]

def distances(c):
    rows = []
    for alt, oat, lb, wind in TAKEOFF if c["phase"] == "takeoff" else LANDING:
        d = cm.distance(c["phase"], c["flapsDeg"], c["over50Ft"], alt, oat, lb, wind)
        assert c["minFt"] <= d <= c["maxFt"], (c["source"], alt, oat, lb, wind, d)
        rows.append([td(alt), td(oat), td(lb), td("none" if not wind else f'{abs(wind)} kt {"head" if wind > 0 else "tail"}'), blank, td(round(d)), td(f"± {max(20, math.ceil(d * .02 / 10) * 10)}"), BOX])
    name = f'{c["phase"].capitalize()}, flaps {c["flapsDeg"]}°, {"over 50 ft" if c["over50Ft"] else "ground roll"}'
    return f'<div class="part"><h3>{name}</h3><p>{page(c["source"])}</p>' + table(["Press. alt. ft", "OAT °C", "Weight lb", "Wind", "My reading, ft", "App, ft", "Allowed", "OK"], rows) + "</div>"

def rate():
    rows = [[td(a), td(t), blank, td(round(cm.on_lines(D["climbRate"]["altitudes"], a, t))), td("± 10"), BOX] for a, t in ((0, 15), (1500, 30), (3000, -5), (5000, 25), (7000, 1), (9500, 10), (12000, -9))]
    return f'<div class="part"><h3>Rate of climb</h3><p>{page(D["climbRate"]["source"])}</p>' + table(["Press. alt. ft", "OAT °C", "My reading, ft/min", "App, ft/min", "Allowed", "OK"], rows) + "</div>"

def travel(c, points, allowed):
    rows = []
    for a, t in points:
        m, g, n = cm.travel(c["phase"], a, t)
        rows.append([td(a), td(t), blank, td(f"{m:.1f}"), blank, td(f"{g:.1f}"), blank, td(f"{n:.1f}"), BOX])
    return (f'<div class="part"><h3>Time, fuel and distance, {c["phase"]}</h3><p>{page(c["source"])}. Single readings from sea level, before subtracting. Allowed: {allowed}.</p>'
            + table(["Press. alt. ft", "OAT °C", "My min", "App min", "My gal", "App gal", "My nm", "App nm", "OK"], rows) + "</div>")

app = [("Weight and balance", "The sample airplane of Fig. 6-9", "2,558 lb ramp, takeoff CG 88.6 in"),
       ("Takeoff, flaps 25°, over 50 ft", "2,000 ft, 23 °C, 2,400 lb, 8 kt headwind (Fig. 5-9)", "1,674 ft, ± 1%"),
       ("Takeoff, flaps up, ground roll", "Same (Fig. 5-11)", "1,073 ft, ± 1%"),
       ("Climb", "2,000 ft, 23 °C to 6,000 ft, 15 °C (Fig. 5-17)", "9 min, 2 gal, 12 nm, ± 1"),
       ("Rate of climb", "4,000 ft, 19 °C (Fig. 5-15)", "487 ft/min, ± 5"),
       ("Cruise, 65%", "6,000 ft, 3 °C (Fig. 5-23)", "2,470 RPM"),
       ("Descent", "6,000 ft, 15 °C to 2,500 ft, 21 °C (Fig. 5-37)", "10 min, 1.9 gal, 20 nm, ± 1.5"),
       ("Landing, over 50 ft", "2,500 ft, 21 °C, 2,240 lb, 5 kt headwind (Fig. 5-41)", "1,290 ft, ± 1%")]
climb, descent = D["travelCharts"]

out = f"""<!doctype html><html lang="en"><meta charset="utf-8"><title>Pilot 100i app, POH check sheet</title><style>
@page {{ size: Letter; margin: 14mm 13mm 15mm; @bottom-right {{ content: "Page " counter(page) " of " counter(pages); font: 9pt sans-serif }} @bottom-left {{ content: "Data version {MARK}"; font: 9pt sans-serif }} }}
body {{ font: 10pt/1.4 "Segoe UI", Arial, sans-serif; color: #111; max-width: 190mm; margin: 0 auto }}
h1 {{ font-size: 20pt; margin: 0 0 2mm }} h2 {{ font-size: 14pt; margin: 8mm 0 2mm; border-bottom: 1.5pt solid #111; break-after: avoid }} h3 {{ font-size: 11pt; margin: 4mm 0 0; break-after: avoid }} p {{ margin: 1mm 0 2mm }}
table {{ border-collapse: collapse; width: 100% }} th, td {{ border: .5pt solid #777; padding: 1mm 1.8mm; text-align: left; font-variant-numeric: tabular-nums }} th {{ background: #eee; font-size: 9pt }} thead {{ display: table-header-group }} tr {{ break-inside: avoid }}
.box {{ text-align: center; width: 9mm; font-size: 12pt; line-height: 1 }} .blank {{ min-width: 20mm; height: 6mm }} .part {{ break-inside: avoid }} .three {{ display: grid; grid-template-columns: repeat(3, 1fr); gap: 4mm }} .three th, .three td {{ padding: .7mm 1mm; font-size: 8.3pt }} .three .box {{ width: 6mm; font-size: 10pt }}
.new {{ break-before: page }} .line {{ display: inline-block; border-bottom: .7pt solid #111; min-width: 55mm; height: 6mm }} li {{ margin: 1mm 0 }}
</style><body>
<h1>Pilot 100i app: POH check sheet</h1>
<p>For a flight instructor. It compares the numbers inside the app with the POH. Until this is done, the app marks all its POH data as not verified.</p>
<p><b>POH used:</b> {e(D["document"])}, {e(D["revision"])}. <b>Aircraft:</b> {e(D["aircraft"])}, serial numbers {e(D["serialNumbers"])}.</p>
<h2>How to check</h2>
<ol><li>Use your own copy of the POH. Check that the report number and revision match the line above.</li>
<li>Tick OK when a number agrees. If it does not, cross it out and write the POH's number beside it.</li>
<li>For the graphs, cover the App column first, read the graph yourself, write your reading, then compare.</li>
<li>The allowed differences are suggestions. If you want stricter ones, change them before you start.</li></ol>
<h2>Three questions</h2>
<ol><li>Is this POH revision still the current one?<br>☐ Yes &nbsp; ☐ No, current is <span class="line"></span></li>
<li>Fig. 5-43 (landing ground roll, page 5-33) carries a small "Archer III" label. Does the graph apply to the Pilot 100i?<br>☐ Yes &nbsp; ☐ No &nbsp; ☐ Don't know</li>
<li>At 65% power, 7,375 ft and standard temperature, Fig. 5-27 (page 5-25) gives 117 KTAS, but the table in Fig. 5-23 (page 5-22) gives about 115. The app shows the table. Which should it use?<br>☐ Table &nbsp; ☐ Fig. 5-27 &nbsp; ☐ Don't know</li></ol>
<h2>Result</h2>
<p>☐ Everything agrees &nbsp;&nbsp; ☐ Differences are marked on the sheet</p>
<p>Name <span class="line"></span> &nbsp; Certificate <span class="line"></span></p><p>Signature <span class="line"></span> &nbsp; Date <span class="line"></span></p><p>POH revision used <span class="line"></span></p>
<h2 class="new">1. Limits, weights and speeds</h2>
{table(["Item", "In the app", "Where in the POH", "OK"], [[td(n), f"<td><b>{e(v)}</b></td>", f'<td>{page(s["source"])}</td>', BOX] for n, v, s in values])}
<h2 class="new">2. Cruise tables</h2>
<p>All {D["cruise"][0]["weightLb"]:,} lb, best economy mixture. "blank" means the POH prints no speed in that row.</p>
<div class="three">{"".join(map(cruise, D["cruise"]))}</div>
<h2 class="new">3. Takeoff and landing graphs</h2>
{"".join(map(distances, D["distanceCharts"]))}
<h2 class="new">4. Climb and descent graphs</h2>
{rate()}{travel(climb, ((1000, 20), (2500, 30), (4000, 7), (6000, -5), (7500, 15), (9000, 5)), "± 1 min, ± 0.3 gal, ± 1.5 nm")}{travel(descent, ((1000, 20), (2500, 30), (4000, 7), (6000, -5), (7500, 15), (9000, 5)), "± 0.5 min, ± 0.1 gal, ± 1 nm")}
<h2 class="new">5. The app itself</h2>
<p>The App columns above were worked out by a second program from the same data. Here, enter each case in the app and compare it with the answer printed in the POH.</p>
{table(["Screen", "Enter", "POH prints", "App shows", "OK"], [[td(a), td(b), td(c), blank, BOX] for a, b, c in app])}
</body></html>"""
open(sys.argv[1], "w", encoding="utf-8").write(out)
