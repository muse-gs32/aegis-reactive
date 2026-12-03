# Aegis — AI anomaly circuit-breaker on Reactive Omni

**Reactive Omni Buildathon · Track: Reactive Meets AI · DoraHacks, Dec 2026**

A cross-chain circuit breaker: a small machine-learning model watches price
data, publishes a risk verdict on-chain, a reactive contract on Reactive
Lasna catches the event, and a callback flips a vault on Ethereum Sepolia
into defensive mode — no bot, no keeper, no human in the loop. When the
model says the danger has passed, the vault stands down again.

```
                 AI anomaly scorer (ai/)
                 logistic regression, 4 features
                          |
                          | publishRisk(score, danger)
                          v
   Ethereum Sepolia   RiskOracle  --RiskSignal event-->
                          |
                          | Reactive Lasna subscribes
                          v
   Reactive Lasna     AegisReactive.react()
                          |  danger? request callback
                          v
   Ethereum Sepolia   AegisVault.enterDefensive()   <- withdrawals BLOCKED
                          |  all-clear? request callback
                          v
   Ethereum Sepolia   AegisVault.exitDefensive()    <- withdrawals work again
```

## Why this is "Reactive Meets AI"

The model is part of the running system, not just the coding tool: every
loop starts with the model scoring a fresh price window (`ai/score.py`) and
only the model's verdict decides whether the vault locks. The reactive
contract never sees prices — it reacts to the model's on-chain verdict.

## Contracts (testnet)

| Contract | Chain | Address |
| --- | --- | --- |
| `RiskOracle` | Ethereum Sepolia (11155111) | `0xe680651Bc085f2DA1AAf0b0D5058A72640F97BeD` |
| `AegisReactive` | Reactive Lasna (5318007) | `0xE12b8b2260A70fFE9C7f55f0d4d8e3cc6659aC2c` |
| `AegisVault` | Ethereum Sepolia (11155111) | `0x4B27F6CE95B465Df806CB1AE88D3a0E004921357` |

Callback proxy (Sepolia): `0xAa14d9Cd0f788Ca23d11805986C1d8bd035D23b4`
System contract (Lasna): `0x8888888888888888888888888888888888888888`

Deployed addresses and the full-loop transaction hashes are recorded in
[`deployments/testnet.json`](deployments/testnet.json) and
[`demo/evidence.json`](demo/evidence.json) after the demo run.

## The AI model

`ai/train.py` generates synthetic labelled price windows (seeded RNG,
reproducible) and fits a logistic regression on 4 features — z-score of the
last log-return, rolling volatility, max drawdown, momentum — using only the
Python standard library. Train accuracy **99.58%** on 4,000 synthetic
windows. `ai/score.py` loads `ai/weights.json` and scores any 24-price
window deterministically: score 0–100, `danger` at ≥ 70.

Demo scenarios in `ai/scenarios.json`: `calm` scores **3** (safe),
`stress` scores **100** (danger).

## The reactive contract (no library import)

`AegisReactive` is written against the public Reactive Omni docs only.
The protocol is defined by the system contract ABI, so the repo carries
hand-written minimal interfaces (`src/ReactiveTypes.sol`: `subscribe`,
`requestCallbackV_1_0`, `LogRecord`, `depositTo`) instead of importing a
third-party reactive library. This keeps the dependency surface at zero
and makes every system interaction auditable in one file.

Key behaviours, all covered by Foundry tests (`forge test`, 16 tests):

- Subscribes to `RiskSignal` in the constructor; `react()` is `onlySystem`.
- Danger + not yet defensive → callback `enterDefensive(address,uint256)`.
- All-clear + defensive → callback `exitDefensive(address)`.
- Duplicate danger signals do not re-request; unrelated logs fall through
  silently (a reverting `react()` is still billed, so it never reverts).
- The vault enforces both callback guards: caller must be the callback
  proxy, and the injected sender must be the authorized reactive contract.
- Withdrawals revert while defensive and work again after stand-down.
- Both contracts are funded via `depositTo()` reserves; `pay(uint256)` is
  implemented as a safety net for the case reserves run dry.

## Reproduce

### 0. Prerequisites

Foundry (`forge`, `cast`), Node 18+, Python 3. No accounts, no payments:
everything below is testnet-only.

```sh
forge build
forge test        # 16 tests, all passing
python3 ai/train.py
python3 ai/score.py ai/scenarios.json calm    # {"score": 3, "danger": false}
python3 ai/score.py ai/scenarios.json stress  # {"score": 100, "danger": true}
```

### 1. Fund a throwaway deployer wallet

```sh
cast wallet new --json   # save address + private key into .env (gitignored)
```

- **Sepolia ETH (~0.35):** any Sepolia faucet, e.g. the PoW faucet at
  https://sepolia-faucet.pk910.de/ (no account, solve the captcha, mine a
  little) or the Google Cloud Web3 faucet.
- **lREACT (~2):** send Sepolia ETH to the Reactive faucet contract
  `0x9b9BB25f1A81078C544C829c5EB7822d747Cf434` — 1 ETH → 100 lREACT
  (or `cast send <faucet> "request(address)" <your-addr> --value 0.1ether`).
  Never send more than 5 ETH in one transaction.

### 2. Deploy + wire + fund

```sh
npm install
npm run deploy   # writes deployments/testnet.json
```

### 3. Run the full-loop demo

```sh
npm run demo     # writes demo/evidence.json
```

It publishes the STRESS signal, waits for the reactive contract to react
and the vault to go defensive, proves a withdrawal reverts, publishes the
CALM signal, waits for stand-down, and proves the withdrawal succeeds.

## Honest caveats

- **Demo latency:** Ethereum Sepolia has ~12s blocks, so one full loop
  takes roughly 1–3 minutes end to end (event → reaction → callback).
  Base Sepolia (200ms blocks) would be faster; Sepolia was chosen so the
  whole demo needs funding from a single faucet chain.
- **The model is small on purpose:** a 4-feature logistic regression on
  synthetic data. It is a real, running, deterministic model — not a
  placeholder — but it is not a production risk engine and the demo prices
  are mock data, not a live feed.
- **Testnet only.** No real funds anywhere in this repo. The deployer key
  in `.env` is a throwaway that must never hold mainnet assets.

## Repo layout

```
src/
  RiskOracle.sol        origin-chain publisher of AI risk signals
  AegisReactive.sol     reactive contract on Lasna
  AegisVault.sol        destination-chain vault with circuit breaker
  ReactiveTypes.sol     hand-written minimal Reactive system interfaces
test/                   Foundry tests + mock system contract / mock proxy
ai/                     train.py, score.py, weights.json, scenarios.json
scripts/                deploy.mjs, publish.mjs, demo.mjs (ethers v6)
deployments/testnet.json  live addresses + deploy tx hashes
demo/evidence.json        full-loop demo evidence (tx hashes, timings)
```

## License

MIT
