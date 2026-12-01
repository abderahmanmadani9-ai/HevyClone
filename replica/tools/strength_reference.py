"""Reference implementation of the ranked scoring rules (mirrors App/Domain/StrengthEngine.swift).

Used to compute the expected values in Tests/StrengthEngineTests.swift. Standard library only.

    python replica/tools/strength_reference.py            # reference lifts for an 80 kg lifter
    python replica/tools/strength_reference.py 487 310    # rank of given scores
"""
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CATALOG = json.loads((ROOT / "App/Resources/ranked_exercises_male.json").read_text(encoding="utf-8"))
BY_ID = {e["id"]: e for e in CATALOG["exercises"]}
ANCHORS = CATALOG["scoreAnchors"]
TIERS = ["Wood", "Bronze", "Silver", "Gold", "Platinum", "Diamond", "Champion", "Titan", "Olympian"]


def effective_load(weight, mode, bw, mult):
    if mode in ("total", "unilateral"):
        return weight
    if mode == "per_hand":
        return None if weight is None else weight * 2
    if bw is None or bw <= 0:
        return None
    return bw * mult + (weight or 0)


def e1rm(load, reps, rir=0.0):
    if load is None or load <= 0 or reps < 1:
        return None
    return load * (1 + min(reps + max(0.0, rir), 30) / 30)


def score(ratio, ratios):
    if ratio <= 0:
        return 0.0
    if ratio < ratios[0]:
        return 1 + (ratio / ratios[0]) * 99
    for i in range(len(ratios) - 1):
        if ratios[i] <= ratio <= ratios[i + 1]:
            return ANCHORS[i] + (ratio - ratios[i]) / (ratios[i + 1] - ratios[i]) * 100
    return ANCHORS[-1] + (ratio - ratios[-1]) / (ratios[-1] - ratios[-2]) * 100


def _lp(v):
    return min(99, max(0, math.floor(v)))


def rank(s):
    if s < 1 or not math.isfinite(s):
        return None
    if s >= 900:
        return "Olympian", None, math.floor(s - 900)
    if s < 200:
        for lo, hi, div in ((1, 67, "I"), (67, 134, "II"), (134, 200, "III")):
            if s < hi:
                return "Wood", div, _lp((s - lo) / (hi - lo) * 100)
    t = min(int(s / 100), 8) - 1
    off = s - (t + 1) * 100
    third = 33.333
    if off < third:
        return TIERS[t], "I", _lp(off / third * 100)
    if off < 66.667:
        return TIERS[t], "II", _lp((off - third) / third * 100)
    return TIERS[t], "III", _lp((off - 66.667) / third * 100)


def label(r):
    if r is None:
        return "unranked"
    tier, div, lp = r
    return f"{tier}{' ' + div if div else ''} · {lp} LP"


def muscle_score(scores):
    s = sorted((x for x in scores if x > 0), reverse=True)
    if not s:
        return None
    if len(s) == 1:
        return s[0]
    return 0.7 * (s[0] + s[1]) / 2 + 0.3 * sum(s) / len(s)


def gsr(scores):
    s = sorted((x for x in scores if x > 0), reverse=True)
    if not s:
        return None
    top = math.ceil(len(s) / 2)
    w = [1.3 if i < top else 0.7 for i in range(len(s))]
    return sum(a * b for a, b in zip(s, w)) / sum(w)


def simulate(exercise_id, weight, reps, rir=0.0, bw=80.0):
    e = BY_ID[exercise_id]
    load = effective_load(weight, e["weightInputMode"], bw, e["bwMultiplier"])
    orm = e1rm(load, reps, rir)
    sc = score(orm / bw, e["ratiosMale"])
    return load, orm, sc, rank(sc)


if __name__ == "__main__":
    if len(sys.argv) > 1:
        for a in sys.argv[1:]:
            print(a, label(rank(float(a))))
        sys.exit()
    for args in [("barbell_bench_press", 100, 5, 0), ("barbell_back_squat", 140, 3, 1), ("pull_up", 10, 8, 0),
                 ("dumbbell_curl", 16, 10, 0), ("barbell_deadlift", 300, 1, 0)]:
        load, orm, sc, r = simulate(*args)
        print(f"{args[0]:22} {args[1]:>6} x {args[2]} RIR {args[3]}  load {load:7.2f}  e1RM {orm:7.2f}  score {sc:8.2f}  {label(r)}")
    print("muscle [600,500,100] =", muscle_score([600, 500, 100]))
    print("gsr [200,600,400] =", gsr([200, 600, 400]), " gsr [800,600,400,200] =", gsr([800, 600, 400, 200]))
