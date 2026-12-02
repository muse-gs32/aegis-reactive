// Publish one AI risk signal to the RiskOracle.
//   node scripts/publish.mjs stress   -> score the stress scenario, publish it
//   node scripts/publish.mjs calm     -> score the calm scenario, publish it
// The score comes from the trained model (ai/score.py); the script only
// relays the model's verdict on-chain.
import { ethers } from "ethers";
import {
  SEPOLIA_RPC, SEPOLIA_CHAIN_ID,
  loadEnv, loadArtifact, loadDeployments, scoreScenario, sepoliaTxUrl,
} from "./common.mjs";

async function main() {
  const scenario = process.argv[2] || "stress";
  if (!["calm", "stress"].includes(scenario)) throw new Error("scenario must be calm|stress");
  const result = scoreScenario(scenario);
  console.log(`model verdict (${scenario}):`, JSON.stringify(result));

  const env = loadEnv();
  const provider = new ethers.JsonRpcProvider(SEPOLIA_RPC, SEPOLIA_CHAIN_ID);
  const wallet = new ethers.Wallet(env.PRIVATE_KEY, provider);
  const d = loadDeployments();
  const art = loadArtifact("RiskOracle");
  const oracle = new ethers.Contract(d.risk_oracle, art.abi, wallet);
  const tx = await oracle.publishRisk(result.score, result.danger);
  console.log("publishRisk tx:", sepoliaTxUrl(tx.hash));
  const receipt = await tx.wait();
  console.log("mined in block", receipt.blockNumber);
}

main().catch((e) => {
  console.error("publish failed:", e.shortMessage || e.message);
  process.exit(1);
});
