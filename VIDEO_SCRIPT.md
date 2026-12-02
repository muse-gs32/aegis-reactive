# Demo video script — Aegis (target < 3:00)

Record after `npm run demo` has produced `demo/evidence.json`, so every
transaction hash shown on screen is real. Screen-record the terminal +
explorer pages; no face cam needed. Narration (English, calm pace):

## 0:00–0:20 — The problem
"DeFi vaults can't react to market stress by themselves. Someone — a bot,
a keeper, a human — has to notice and act. Aegis removes the someone: an
AI risk model watches the market, and a Reactive contract turns its verdict
into an on-chain circuit breaker, with no off-chain service in the loop."

## 0:20–0:50 — The loop (diagram)
Show the README diagram. "The model scores a price window. The score is
published to the RiskOracle on Sepolia. AegisReactive on Reactive Lasna
subscribes to that event. On danger it requests a callback; the vault on
Sepolia goes defensive and withdrawals stop. On all-clear it stands down."

## 0:50–1:20 — The model
Terminal: `python3 ai/score.py ai/scenarios.json calm` → score 3, safe.
Then `... stress` → score 100, danger. "A four-feature logistic regression,
trained on synthetic data, 99.6% train accuracy. Small, deterministic, and
it runs before every loop — the model is part of the system, not the
tooling."

## 1:20–2:20 — The live loop
Terminal: `npm run demo` (or replay the recorded run). Show:
- STRESS signal tx on Sepolia Etherscan (RiskSignal event).
- Reactive contract reacting on Lasna Reactscan (callback requested).
- Vault `defensive() == true` on Sepolia, and the failed withdrawal
  (revert `VaultDefensive`).
- CALM signal, vault standing down, withdrawal succeeding.
Read out the timings from `demo/evidence.json`.

## 2:20–2:50 — Code + close
Show the repo: three contracts, 16 Foundry tests passing, `forge test`.
"Everything is testnet-only, open source, and reproducible from the README.
Aegis: the vault that locks itself before you have to."
End card: repo URL + deployed addresses.
