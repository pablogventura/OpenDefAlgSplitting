#!/usr/bin/env python3
"""Generate regenerable historic-family corpus from testing/generadores + QF formula targets."""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import random
import sys
from contextlib import redirect_stdout
from pathlib import Path
from typing import Any


ROOT = Path(__file__).resolve().parents[1]
GEN_DIR = ROOT / "testing" / "generadores"


def cell_seeds(master: int, family: str, size_i: int, count: int) -> list[int]:
    digest = hashlib.md5(f"{master}:{family}:{size_i}".encode()).hexdigest()
    base = int(digest[:8], 16)
    return [base + i * 9973 for i in range(count)]


def load_generators() -> None:
    if str(GEN_DIR) not in sys.path:
        sys.path.insert(0, str(GEN_DIR))


def generate_algebra(family: str, size_i: int, fam_cfg: dict[str, Any]) -> str:
    load_generators()
    buf = io.StringIO()
    with redirect_stdout(buf):
        if family == "boole":
            from genera_ret import closure

            closure(size_i, 2**size_i)
        elif family == "grupo_abeliano_diverso":
            import genera_grupo_abeliano_diverso as gab

            numeros = gab.valores_para_generar(size_i)
            gab.generador(numeros)
        elif family == "alg_random":
            import genera_alg_random as gar

            arities = fam_cfg.get("alg_random_arities", [2])
            gar.generador(2**size_i, 0, 0, arities)
        else:
            raise ValueError(f"unknown family {family}")
    return buf.getvalue()


def append_formula_target(
    algebra_text: str,
    arity: int,
    sig: dict[str, int],
    depth: int,
    conjuncts: int,
) -> str:
    load_generators()
    import formulaaleatoria as fa

    formula = fa.formula_aleatoria(depth, conjuncts, dict(sig), arity)
    text = algebra_text.rstrip() + "\n" + formula + "\n"
    return text


def universe_size_from_text(text: str) -> int:
    for line in text.splitlines():
        s = line.strip()
        if not s or s.startswith("#"):
            continue
        return len(s.split())
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--manifest", type=Path, required=True)
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--smoke", action="store_true", help="n_per_cell_smoke instead of full")
    ap.add_argument("--max-i", type=int, default=0, help="if >0, skip sizes_i above this")
    args = ap.parse_args()

    man = json.loads(args.manifest.read_text(encoding="utf-8"))
    master = int(man["master_seed"])
    n_cells = int(man["n_per_cell_smoke"] if args.smoke else man["n_per_cell_full"])
    mode = "smoke" if args.smoke else "full"
    arity = int(man["target_arity"])
    depth = int(man.get("formula_depth", 3))
    conjuncts = int(man.get("formula_conjuncts", 2))
    sizes_i = [int(x) for x in man["sizes_i"]]
    if args.max_i > 0:
        sizes_i = [i for i in sizes_i if i <= args.max_i]

    out_root = args.out / mode
    out_root.mkdir(parents=True, exist_ok=True)
    index: list[dict[str, Any]] = []
    written = 0

    for fam in man["families"]:
        fid = fam["id"]
        sig = fam["sig"]
        for size_i in sizes_i:
            for i, seed in enumerate(cell_seeds(master, fid, size_i, n_cells)):
                random.seed(seed)
                algebra = generate_algebra(fid, size_i, fam)
                random.seed(seed + 17)
                text = append_formula_target(algebra, arity, sig, depth, conjuncts)
                n = universe_size_from_text(algebra)
                name = f"{fid}_n{n}_i{size_i}_k{arity}_formula_i{i}.model"
                path = out_root / name
                header = (
                    f"# historic corpus family={fid} size_i={size_i} n={n} "
                    f"k={arity} seed={seed}\n"
                )
                path.write_text(header + text, encoding="utf-8")
                index.append(
                    {
                        "file": str(path.relative_to(args.out)),
                        "family": fid,
                        "size_i": size_i,
                        "n": n,
                        "k": arity,
                        "seed": seed,
                    }
                )
                written += 1

    (args.out / f"index_{mode}.json").write_text(
        json.dumps(index, indent=2), encoding="utf-8"
    )
    print(f"wrote={written} -> {out_root}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
