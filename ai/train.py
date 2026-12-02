#!/usr/bin/env python3
"""Train the Aegis risk model and generate demo scenarios.

Model: logistic regression on 4 price-window features, trained on synthetic
labelled data (seeded RNG, fully reproducible, standard library only).
Features (24-price window):
  f1  z-score of the last log-return vs the window
  f2  rolling volatility (std of log-returns), scaled
  f3  max drawdown inside the window
  f4  momentum: last price / window mean - 1
Label: 1 if the window is a stress regime (drawdown > 5% or vol spike).

Outputs:
  ai/weights.json   -- {weights, bias, means, stds, threshold, train_accuracy}
  ai/scenarios.json -- {"calm": [...24 prices...], "stress": [...24 prices...]}
"""
import json
import math
import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))
WINDOW = 24
SEED = 42


def gen_window(rng, stress):
    """Random-walk price window. Stress regimes have high vol + sharp drops."""
    prices = [100.0]
    for _ in range(WINDOW - 1):
        if stress:
            drift = -0.012 if rng.random() < 0.45 else 0.002
            vol = 0.028
        else:
            drift = 0.001
            vol = 0.004
        shock = rng.gauss(0.0, 1.0)
        if stress and rng.random() < 0.08:
            shock -= 2.5  # sudden drop
        prices.append(prices[-1] * math.exp(drift + vol * shock))
    return prices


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
    return [z_last, std * 100.0, dd * 100.0, momentum * 100.0]


def sigmoid(x):
    return 1.0 / (1.0 + math.exp(-max(-30.0, min(30.0, x))))


def main():
    rng = random.Random(SEED)
    X, y = [], []
    for _ in range(4000):
        stress = rng.random() < 0.5
        w = gen_window(rng, stress)
        X.append(features(w))
        y.append(1 if stress else 0)

    n_feat = len(X[0])
    means = [sum(r[i] for r in X) / len(X) for i in range(n_feat)]
    stds = [
        math.sqrt(sum((r[i] - means[i]) ** 2 for r in X) / len(X)) or 1.0
        for i in range(n_feat)
    ]
    Xn = [[(r[i] - means[i]) / stds[i] for i in range(n_feat)] for r in X]

    w = [0.0] * n_feat
    b = 0.0
    lr = 0.1
    for _ in range(300):
        gw = [0.0] * n_feat
        gb = 0.0
        for xi, yi in zip(Xn, y):
            p = sigmoid(sum(wi * xi_ for wi, xi_ in zip(w, xi)) + b)
            err = p - yi
            for i in range(n_feat):
                gw[i] += err * xi[i]
            gb += err
        for i in range(n_feat):
            w[i] -= lr * gw[i] / len(Xn)
        b -= lr * gb / len(Xn)

    correct = sum(
        1 for xi, yi in zip(Xn, y)
        if (sigmoid(sum(wi * xi_ for wi, xi_ in zip(w, xi)) + b) >= 0.5) == bool(yi)
    )
    acc = correct / len(y)

    weights = {
        "weights": w,
        "bias": b,
        "means": means,
        "stds": stds,
        "threshold": 70,
        "train_accuracy": round(acc, 4),
        "window": WINDOW,
        "features": ["z_last_return", "volatility_x100", "max_drawdown_x100", "momentum_x100"],
    }
    with open(os.path.join(HERE, "weights.json"), "w") as f:
        json.dump(weights, f, indent=2)

    rng2 = random.Random(SEED + 1)
    scenarios = {
        "calm": [round(p, 4) for p in gen_window(rng2, False)],
        "stress": [round(p, 4) for p in gen_window(rng2, True)],
    }
    with open(os.path.join(HERE, "scenarios.json"), "w") as f:
        json.dump(scenarios, f, indent=2)

    print(f"train accuracy: {acc:.4f}")
    print(f"weights: {[round(v, 3) for v in w]}, bias: {b:.3f}")
    print("wrote ai/weights.json, ai/scenarios.json")


if __name__ == "__main__":
    main()
