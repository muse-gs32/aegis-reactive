# DoraHacks submission draft — Reactive Omni Buildathon

> DO NOT submit this from here. Submission needs the DoraHacks account
> login (email code, read by the user). This file is the copy-paste draft
> for the parent agent to submit before **Dec 6, 2026 04:00 CST**
> (Dec 5, 20:00 UTC). Track: **Reactive Meets AI**.

## Project title

**Aegis — AI anomaly circuit-breaker on Reactive Omni**

## Tagline

An AI risk model watches the market; a Reactive contract turns its verdict
into a cross-chain circuit breaker that locks a vault before anyone has to.

## Description (for the DoraHacks form)

Aegis is a cross-chain circuit breaker with a machine-learning model in the
loop. A small logistic-regression anomaly scorer (4 features, trained on
synthetic data, 99.6% train accuracy) scores price windows and publishes
its verdict to a RiskOracle on Ethereum Sepolia. A reactive contract on
Reactive Lasna subscribes to the RiskSignal event: on danger it requests a
callback that puts a vault on Sepolia into defensive mode and blocks
withdrawals; on all-clear it requests a callback that stands the vault
down. No bot, no keeper, no human in the loop — the model is part of the
running system, not just the coding tool.

The reactive contract is written against the public Reactive Omni docs
with hand-written minimal system interfaces (zero third-party reactive
library): `subscribe` in the constructor, `react()` guarded by
`onlySystem`, callbacks via `requestCallbackV_1_0`, both callback guards
enforced on the vault (proxy + injected sender). 16 Foundry tests cover
the full loop locally with mock system/proxy contracts; the live demo
(`npm run demo`) proves the loop end to end on testnet and writes
`demo/evidence.json` with every transaction hash and timing.

## Links

- Repo: https://github.com/muse-gs32/aegis-reactive
- Demo video (< 3 min): _TBD — record with VIDEO_SCRIPT.md after the live demo run_

## Deployed contracts (testnet)

| Contract | Chain | Address |
| --- | --- | --- |
| RiskOracle | Ethereum Sepolia (11155111) | _TBD — run `npm run deploy`_ |
| AegisReactive | Reactive Lasna (5318007) | _TBD_ |
| AegisVault | Ethereum Sepolia (11155111) | _TBD_ |

## Full-loop transaction hashes

_TBD — filled from `demo/evidence.json` after `npm run demo`._

- Origin event (STRESS RiskSignal on Sepolia): _TBD_
- Reactive reaction on Lasna (callback requested): _TBD_
- Callback delivery (vault defensive on Sepolia): _TBD_
- All-clear + stand-down: _TBD_

## Track

Reactive Meets AI — the model must be part of the running system: here the
model's verdict is the only thing that can lock or unlock the vault.

## Team

Solo — muse-gs32 (Tianyu Hua). Built during the event (Dec 2, 2026).
Testnet only; no real funds.
