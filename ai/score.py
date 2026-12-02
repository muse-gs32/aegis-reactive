#!/usr/bin/env python3
"""Score a price window with the trained Aegis risk model.

Usage:
  python3 ai/score.py scenarios.json calm     # score a named scenario
  python3 ai/score.py scenarios.json stress
  python3 ai/score.py prices.json            # JSON file with {"prices": [...]}

Prints one JSON object: {"score": 0-100, "danger": bool, "features": {...}}.
Deterministic: same input always gives the same output.
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def features(prices):
    rets = [math.log(prices[i + 1] / prices[i]) for i in range(len(prices) - 1)]
    mean = sum(rets) / len(rets)
    var = sum((r - mean) ** 2 for r in rets) / len(rets)
    std = math.sqrt(var)
    z_last = (rets[-1] - mean) / std if std > 1e-12 else 0.0
    peak, dd = prices[0], 0.0
    for p in prices:
        peak = max(peak, p)
        dd = max(dd, (peak - p) / peak)
    momentum = prices[-1] / (sum(prices) / len(prices)) - 1.0
    return {
        "z_last_return": z_last,
        "volatility_x100": std * 100.0,
        "max_drawdown_x100": dd * 100.0,
        "momentum_x100": momentum * 100.0,
    }


def main():
    path = sys.argv[1]
    with open(path) as f:
        data = json.load(f)
    if len(sys.argv) > 2:
        prices = data[sys.argv[2]]
    else:
        prices = data["prices"]

    with open(os.path.join(HERE, "weights.json")) as f:
        m = json.load(f)

    feats = features(prices)
    xs = [(feats[k] - mu) / sd for k, mu, sd in zip(m["features"], m["means"], m["stds"])]
    logit = sum(wi * xi for wi, xi in zip(m["weights"], xs)) + m["bias"]
    prob = 1.0 / (1.0 + math.exp(-max(-30.0, min(30.0, logit))))
    score = int(round(prob * 100))
    print(json.dumps({
        "score": score,
        "danger": score >= m["threshold"],
        "threshold": m["threshold"],
        "features": {k: round(v, 4) for k, v in feats.items()},
    }))


if __name__ == "__main__":
    main()
