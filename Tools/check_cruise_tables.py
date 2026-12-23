"""Cross-check the cruise tables in the dataset against a second reading of the POH.

The dataset was transcribed by eye from rendered page images. This script reads the
PDF's embedded text instead, so a typo has to occur in both readings to go unnoticed.
It is a transcription check, not the independent aviation verification the app needs.

Usage: python Tools/check_cruise_tables.py <path to POH pdf>     (needs pdftotext)
"""
import collections, json, pathlib, re, subprocess, sys

DATASET = pathlib.Path(__file__).parent.parent / "Core/Sources/Resources/pa28-181-vb2960r1.json"


def fahrenheit(c):
    return c * 1.8 + 32


def main(pdf):
    failures = 0
    for table in json.loads(DATASET.read_text(encoding="utf-8"))["cruise"]:
        page = str(table["source"]["pdfPage"])
        raw = subprocess.run(["pdftotext", "-f", page, "-l", page, "-layout", pdf, "-"], capture_output=True, check=True)
        text = raw.stdout.decode("utf-8", "replace")
        name = f"{table['percentPower']}%"
        body = text[text.index("Pressure"):text.index("NOTE:")]
        rpm_pdf = collections.Counter(re.findall(r"\b2[2-6]\d[05]\b", body))
        tas_pdf = collections.Counter(re.findall(r"\b1[012]\d\b", body))
        rows = table["rows"]
        rpm = collections.Counter(str(r["rpm"]) for r in rows)
        # 106 and 113 also occur in the Fahrenheit column.
        tas = collections.Counter(str(r["tasKt"]) for r in rows if "tasKt" in r)
        tas += collections.Counter(f"{fahrenheit(r['oatC']):.0f}" for r in rows if fahrenheit(r["oatC"]) >= 100)
        flow = re.search(r"([\d.]+) GPH", text).group(1)
        for label, ours, theirs in (("RPM", rpm, rpm_pdf), ("TAS", tas, tas_pdf), ("GPH", float(flow), table["fuelFlowGPH"])):
            ok = ours == theirs
            failures += not ok
            print(f"{name} {label}: {'match' if ok else f'MISMATCH dataset={ours} pdf={theirs}'}")
        for r in rows:
            isa = 15 - r["pressureAltitudeFt"] / 500
            if r["oatC"] != isa + r["isaDeviationC"]:
                failures += 1
                print(f"{name}: OAT does not equal ISA + deviation in {r}")
    return failures


if __name__ == "__main__":
    sys.exit(1 if main(sys.argv[1]) else 0)
