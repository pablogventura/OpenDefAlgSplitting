#!/usr/bin/env python3
"""Plot historic-family HIT vs merge CSVs (classic B/W + per-family)."""

from __future__ import annotations

import argparse
import csv
import math
import re
import subprocess
from collections import defaultdict
from pathlib import Path
from statistics import median


def parse_n(model: str) -> int | None:
    m = re.search(r"_n(\d+)", Path(model).stem)
    return int(m.group(1)) if m else None


def parse_family(model: str) -> str:
    stem = Path(model).stem
    m = re.match(r"(.+)_n\d+", stem)
    return m.group(1) if m else "unknown"


def load(path: Path) -> dict[str, tuple[str, float]]:
    out: dict[str, tuple[str, float]] = {}
    with path.open(newline="", encoding="utf-8") as f:
        for row in csv.DictReader(f):
            name = Path(row["model"]).name
            try:
                ms = float(row["ms"])
            except (KeyError, ValueError):
                continue
            out[name] = (row.get("result", "").strip(), ms)
    return out


def write_agree(hit: dict, merge: dict, path: Path) -> tuple[int, int]:
    pairs = sorted(set(hit) & set(merge))
    agree_n = 0
    with path.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["model", "hit", "merge", "hit_ms", "merge_ms", "agree"])
        for name in pairs:
            hr, hms = hit[name]
            mr, mms = merge[name]
            if hr in ("TIMEOUT",) or mr in ("TIMEOUT",):
                continue
            ok = 1 if hr == mr else 0
            agree_n += ok
            w.writerow([name, hr, mr, hms, mms, ok])
    return agree_n, len(pairs)


def plot_family(
    out_dir: Path,
    family: str,
    by_n_hit: dict[int, list[float]],
    by_n_merge: dict[int, list[float]],
    classic: bool,
) -> Path:
    ns = sorted(set(by_n_hit) | set(by_n_merge))
    dat = out_dir / f"historic_{family}.dat"
    with dat.open("w", encoding="utf-8") as f:
        f.write("# n hit_s merge_s\n")
        for n in ns:
            hs = by_n_hit.get(n, [])
            ms = by_n_merge.get(n, [])
            hy = median(hs) / 1000.0 if hs else float("nan")
            my = median(ms) / 1000.0 if ms else float("nan")
            f.write(f"{n} {hy} {my}\n")
    pdf = out_dir / f"hit_vs_merge_historic_{family}.pdf"
    xtics = ", ".join(f'"{n}" {n}' for n in ns)
    title = family.replace("_", " ")
    if classic:
        gp = f"""
set terminal pdfcairo size 5.5,3.6 font 'Helvetica,11'
set output '{pdf}'
set xlabel 'Cardinality'
set ylabel 'Time (s)'
set title '{title}'
set logscale y
set grid
set key top left
set xtics ({xtics})
plot '{dat}' using 1:2 with linespoints lw 2 pt 7 lc rgb '#000000' title 'Splitting algorithm', \\
     '' using 1:3 with linespoints lw 2 pt 9 lc rgb '#000000' title 'Merging algorithm'
"""
    else:
        gp = f"""
set terminal pdfcairo size 5.5,3.6 font 'Helvetica,10'
set output '{pdf}'
set xlabel '|U|'
set ylabel 'median wall-clock (s)'
set title 'HIT vs merge ({title})'
set logscale y
set grid
set key top left
plot '{dat}' using 1:2 with linespoints lw 2 pt 7 title 'HIT', \\
     '' using 1:3 with linespoints lw 2 pt 5 title 'IsoType merge'
"""
    subprocess.run(["gnuplot"], input=gp, text=True, check=True)
    return pdf


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--hit", type=Path, required=True)
    ap.add_argument("--merge", type=Path, required=True)
    ap.add_argument("--out-dir", type=Path, required=True)
    ap.add_argument("--classic", action="store_true")
    args = ap.parse_args()
    args.out_dir.mkdir(parents=True, exist_ok=True)

    hit = load(args.hit)
    merge = load(args.merge)
    agree_n, paired = write_agree(hit, merge, args.out_dir / "verdict_agree_historic.csv")

    # family -> n -> ms lists
    fam_hit: dict[str, dict[int, list[float]]] = defaultdict(lambda: defaultdict(list))
    fam_merge: dict[str, dict[int, list[float]]] = defaultdict(lambda: defaultdict(list))
    all_hit: dict[int, list[float]] = defaultdict(list)
    all_merge: dict[int, list[float]] = defaultdict(list)

    for name, (_r, ms) in hit.items():
        if name not in merge:
            continue
        n = parse_n(name)
        if n is None:
            continue
        fam = parse_family(name)
        fam_hit[fam][n].append(ms)
        fam_merge[fam][n].append(merge[name][1])
        all_hit[n].append(ms)
        all_merge[n].append(merge[name][1])

    summary = args.out_dir / "hit_vs_merge_historic_summary.csv"
    with summary.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(
            ["family", "n", "hit_median_s", "merge_median_s", "hit_n", "merge_n", "ratio"]
        )
        for fam in sorted(fam_hit):
            for n in sorted(fam_hit[fam]):
                hs = fam_hit[fam][n]
                ms = fam_merge[fam][n]
                hm = median(hs) / 1000.0
                mm = median(ms) / 1000.0
                ratio = mm / hm if hm > 0 else float("nan")
                w.writerow(
                    [
                        fam,
                        n,
                        f"{hm:.6g}",
                        f"{mm:.6g}",
                        len(hs),
                        len(ms),
                        f"{ratio:.3g}" if not math.isnan(ratio) else "",
                    ]
                )

    pdfs = []
    for fam in sorted(fam_hit):
        pdfs.append(
            plot_family(args.out_dir, fam, fam_hit[fam], fam_merge[fam], args.classic)
        )
    pdfs.append(plot_family(args.out_dir, "all", all_hit, all_merge, args.classic))

    for p in pdfs:
        print(f"wrote {p}")
    print(f"wrote {summary}")
    print(f"agree={agree_n}/{paired}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
