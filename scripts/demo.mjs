// Full-loop demo: origin event -> Reactive -> callback -> vault state change.
//   1. Score the STRESS scenario with the AI model, publish it on Sepolia.
//   2. Wait for AegisReactive (Lasna) to react and request the callback.
//   3. Wait for AegisVault (Sepolia) to go defensive.
//   4. Prove withdrawals are blocked while defensive.
//   5. Publish the CALM scenario, wait for the vault to stand down.
//   6. Prove withdrawals work again.
// Writes demo/evidence.json with every tx hash, block and timing.
import { ethers } from "ethers";
import { writeFileSync } from "node:fs";
import path from "node:path";
import {
  ROOT, SEPOLIA_RPC, LASNA_RPC, SEPOLIA_CHAIN_ID, LASNA_CHAIN_ID,
  loadEnv, loadArtifact, loadDeployments, scoreScenario, waitFor,
  sepoliaTxUrl, lasnaTxUrl,
} from "./common.mjs";

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function main() {
  const env = loadEnv();
  const d = loadDeployments();
  const sepolia = new ethers.JsonRpcProvider(SEPOLIA_RPC, SEPOLIA_CHAIN_ID);
  const lasna = new ethers.JsonRpcProvider(LASNA_RPC, LASNA_CHAIN_ID);
  const wallet = new ethers.Wallet(env.PRIVATE_KEY);
  const evidence = { started_at: new Date().toISOString(), steps: [] };
  const step = (name, data) => {
    console.log(`\n== ${name} ==`, JSON.stringify(data, null, 2));
    evidence.steps.push({ name, at: new Date().toISOString(), ...data });
  };

  const oracle = new ethers.Contract(d.risk_oracle, loadArtifact("RiskOracle").abi, wallet.connect(sepolia));
  const reactive = new ethers.Contract(d.aegis_reactive, loadArtifact("AegisReactive").abi, lasna);
  const vault = new ethers.Contract(d.aegis_vault, loadArtifact("AegisVault").abi, wallet.connect(sepolia));
  const vaultReader = new ethers.Contract(d.aegis_vault, loadArtifact("AegisVault").abi, sepolia);

  // 0. Sanity: vault funded?
  const protected0 = await vaultReader.balances(wallet.address);
  console.log("protected balance before demo:", ethers.formatEther(protected0), "ETH");
  if (protected0 < ethers.parseEther("0.01")) {
    const dep = await vault.deposit({ value: ethers.parseEther("0.05") });
    await dep.wait();
    step("seed vault", { tx: dep.hash, url: sepoliaTxUrl(dep.hash) });
  }

  // 1. STRESS signal.
  const stress = scoreScenario("stress");
  const t0 = Date.now();
  const tx1 = await oracle.publishRisk(stress.score, stress.danger);
  const rc1 = await tx1.wait();
  step("publish STRESS signal (origin event)", {
    model: stress, tx: tx1.hash, block: rc1.blockNumber, url: sepoliaTxUrl(tx1.hash),
  });

  // 2. Wait for the reactive contract to react.
  const r2 = await waitFor(async () => (await reactive.callbackCount()) >= 1, {
    timeoutMs: 600_000, label: "reactive callback request",
  });
  const reactState = {
    callback_count: Number(await reactive.callbackCount()),
    defensive: await reactive.defensive(),
    last_score: Number(await reactive.lastScore()),
  };
  step("reactive contract reacted (Lasna)", { ...reactState, waited_ms: r2.waitedMs, ok: r2.ok });
  if (!r2.ok) throw new Error("reactive contract did not react within 10 minutes");

  // 3. Wait for the vault to go defensive via callback.
  const r3 = await waitFor(async () => await vaultReader.defensive(), {
    timeoutMs: 600_000, label: "vault defensive",
  });
  step("vault entered defensive mode (callback delivered)", {
    defensive: await vaultReader.defensive(),
    last_score: Number(await vaultReader.lastScore()),
    waited_ms: r3.waitedMs, ok: r3.ok,
    loop_ms: Date.now() - t0,
  });
  if (!r3.ok) throw new Error("vault did not go defensive within 10 minutes");

  // 4. Withdrawal must fail while defensive.
  let withdrawBlocked = false;
  try {
    const tx = await vault.withdraw(ethers.parseEther("0.01"));
    await tx.wait();
  } catch (e) {
    withdrawBlocked = true;
    step("withdrawal blocked while defensive", { error: e.shortMessage || e.message });
  }
  if (!withdrawBlocked) throw new Error("BUG: withdrawal succeeded while defensive");

  // 5. CALM signal.
  const calm = scoreScenario("calm");
  const tx5 = await oracle.publishRisk(calm.score, calm.danger);
  const rc5 = await tx5.wait();
  step("publish CALM signal (origin event)", {
    model: calm, tx: tx5.hash, block: rc5.blockNumber, url: sepoliaTxUrl(tx5.hash),
  });

  // 6. Wait for stand-down.
  const r6 = await waitFor(async () => !(await vaultReader.defensive()), {
    timeoutMs: 600_000, label: "vault stand-down",
  });
  step("vault left defensive mode", { defensive: await vaultReader.defensive(), waited_ms: r6.waitedMs, ok: r6.ok });
  if (!r6.ok) throw new Error("vault did not stand down within 10 minutes");

  // 7. Withdrawal works again.
  const balBefore = await vaultReader.balances(wallet.address);
  const tx7 = await vault.withdraw(ethers.parseEther("0.01"));
  const rc7 = await tx7.wait();
  const balAfter = await vaultReader.balances(wallet.address);
  step("withdrawal works again", {
    tx: tx7.hash, block: rc7.blockNumber, url: sepoliaTxUrl(tx7.hash),
    balance_before: ethers.formatEther(balBefore), balance_after: ethers.formatEther(balAfter),
  });

  evidence.finished_at = new Date().toISOString();
  evidence.contracts = d;
  evidence.total_loop_ms = Date.now() - t0;
  const outPath = path.join(ROOT, "demo", "evidence.json");
  writeFileSync(outPath, JSON.stringify(evidence, null, 2) + "\n");
  console.log("\nDEMO COMPLETE — full loop verified on testnet.");
  console.log("evidence:", outPath);
  console.log("origin event:", sepoliaTxUrl(tx1.hash));
  console.log("vault defensive proof: see evidence.json");
}

main().catch((e) => {
  console.error("demo failed:", e.shortMessage || e.message);
  process.exit(1);
});
