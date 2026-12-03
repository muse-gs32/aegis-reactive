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
| RiskOracle | Ethereum Sepolia (11155111) | `0xe680651Bc085f2DA1AAf0b0D5058A72640F97BeD` |
| AegisReactive | Reactive Lasna (5318007) | `0xE12b8b2260A70fFE9C7f55f0d4d8e3cc6659aC2c` |
| AegisVault | Ethereum Sepolia (11155111) | `0x4B27F6CE95B465Df806CB1AE88D3a0E004921357` |

## Full-loop transaction hashes

Full loop verified 2026-12-03 20:13 CST (demo run #5, after CALLBACK_GAS_LIMIT 500k → 2M redeploy). Evidence: `demo/evidence.json`.

- STRESS signal (origin): https://sepolia.etherscan.io/tx/0x0d0406c668da9025c8c9937ccc393210e05fd451886ef76d008d89b4f7ba5794 (block 12262988)
- Vault entered defensive (callback delivered in ~11 s, full loop 38.7 s)
- CALM signal (origin): https://sepolia.etherscan.io/tx/0x391b181ada928f160f4f94b8a56e8578336035bba1fd80e4621c40195b8b1311 (block 12262991)
- Vault left defensive (~11 s); withdrawal works again: https://sepolia.etherscan.io/tx/0x2b2ebb459075b418eaee1a996e23b4b0818915c2275ce67bf40f4916df71b929 (block 12262993)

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
