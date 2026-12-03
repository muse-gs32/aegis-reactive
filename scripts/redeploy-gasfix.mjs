// Redeploy after the CALLBACK_GAS_LIMIT fix (500k -> 2M).
// Reuses the existing RiskOracle on Sepolia; redeploys only
// AegisReactive (Lasna) + AegisVault (Sepolia), rewires them,
// funds reserves and seeds the vault. Updates deployments/testnet.json
// (old addresses preserved under previous_deployment).
import { ethers } from "ethers";
import { copyFileSync } from "node:fs";
import path from "node:path";
import {
  ROOT, SEPOLIA_RPC, LASNA_RPC, SEPOLIA_CHAIN_ID, LASNA_CHAIN_ID,
  SEPOLIA_CALLBACK_PROXY, SYSTEM_CONTRACT,
  loadEnv, loadArtifact, loadDeployments, saveDeployments, sepoliaTxUrl, lasnaTxUrl,
} from "./common.mjs";

const SYSTEM_ABI = [
  "function depositTo(address recipient_) external payable",
  "function debt(address account_) external view returns (uint256)",
  "function reserves(address account_) external view returns (uint256)",
];
const PROXY_ABI = [
  "function depositTo(address recipient_) external payable",
  "function debt(address account_) external view returns (uint256)",
  "function reserves(address account_) external view returns (uint256)",
];

async function main() {
  const env = loadEnv();
  const prev = loadDeployments();
  const wallet = new ethers.Wallet(env.PRIVATE_KEY);
  console.log("deployer:", wallet.address);
  console.log("reusing RiskOracle:", prev.risk_oracle);

  const sepolia = new ethers.JsonRpcProvider(SEPOLIA_RPC, SEPOLIA_CHAIN_ID);
  const lasna = new ethers.JsonRpcProvider(LASNA_RPC, LASNA_CHAIN_ID);
  const sepoliaSigner = wallet.connect(sepolia);
  const lasnaSigner = wallet.connect(lasna);

  const sepoliaEth = await sepolia.getBalance(wallet.address);
  const lasnaReact = await lasna.getBalance(wallet.address);
  console.log("Sepolia ETH:", ethers.formatEther(sepoliaEth));
  console.log("Lasna lREACT:", ethers.formatEther(lasnaReact));
  if (sepoliaEth < ethers.parseEther("0.25")) throw new Error("Need >= 0.25 Sepolia ETH");
  if (lasnaReact < ethers.parseEther("1")) throw new Error("Need >= 1 lREACT");

  // 1. AegisReactive on Lasna (vault set later).
  const reactiveArt = loadArtifact("AegisReactive");
  const Reactive = new ethers.ContractFactory(reactiveArt.abi, reactiveArt.bytecode.object, lasnaSigner);
  const reactive = await Reactive.deploy(SEPOLIA_CHAIN_ID, prev.risk_oracle, ethers.ZeroAddress, SEPOLIA_CHAIN_ID, {
    value: ethers.parseEther("0.5"),
  });
  await reactive.waitForDeployment();
  const reactiveAddr = await reactive.getAddress();
  const reactiveDeployTx = (await reactive.deploymentTransaction()).hash;
  console.log("AegisReactive:", reactiveAddr, lasnaTxUrl(reactiveDeployTx));

  // 2. AegisVault on Sepolia (needs reactive address + proxy).
  const vaultArt = loadArtifact("AegisVault");
  const Vault = new ethers.ContractFactory(vaultArt.abi, vaultArt.bytecode.object, sepoliaSigner);
  const vault = await Vault.deploy(SEPOLIA_CALLBACK_PROXY, reactiveAddr, {
    value: ethers.parseEther("0.05"),
  });
  await vault.waitForDeployment();
  const vaultAddr = await vault.getAddress();
  const vaultDeployTx = (await vault.deploymentTransaction()).hash;
  console.log("AegisVault:", vaultAddr, sepoliaTxUrl(vaultDeployTx));

  // 3. Wire the vault into the reactive contract.
  const setTx = await reactive.setVault(vaultAddr);
  await setTx.wait();
  console.log("setVault:", lasnaTxUrl(setTx.hash));

  // 4. Fund reserves via depositTo.
  const system = new ethers.Contract(SYSTEM_CONTRACT, SYSTEM_ABI, lasnaSigner);
  const depReactive = await system.depositTo(reactiveAddr, { value: ethers.parseEther("1.5") });
  await depReactive.wait();
  console.log("depositTo reactive (1.5 lREACT):", lasnaTxUrl(depReactive.hash));

  const proxy = new ethers.Contract(SEPOLIA_CALLBACK_PROXY, PROXY_ABI, sepoliaSigner);
  const depVault = await proxy.depositTo(vaultAddr, { value: ethers.parseEther("0.05") });
  await depVault.wait();
  console.log("depositTo vault (0.05 ETH):", sepoliaTxUrl(depVault.hash));

  // 5. Seed the vault with mock protected funds.
  const seedTx = await vault.deposit({ value: ethers.parseEther("0.05") });
  await seedTx.wait();
  console.log("vault seeded with 0.05 ETH protected funds:", sepoliaTxUrl(seedTx.hash));

  // 6. Save deployments, preserving the old addresses.
  copyFileSync(path.join(ROOT, "deployments", "testnet.json"), path.join(ROOT, "deployments", "testnet.2026-12-02.json"));
  const out = {
    network: "testnet",
    deployed_at: new Date().toISOString(),
    deployer: wallet.address,
    sepolia_chain_id: SEPOLIA_CHAIN_ID,
    lasna_chain_id: LASNA_CHAIN_ID,
    risk_oracle: prev.risk_oracle,
    aegis_reactive: reactiveAddr,
    aegis_vault: vaultAddr,
    callback_proxy_sepolia: SEPOLIA_CALLBACK_PROXY,
    system_contract: SYSTEM_CONTRACT,
    callback_gas_limit: 2_000_000,
    note: "Redeploy 2026-12-03: CALLBACK_GAS_LIMIT 500k -> 2M (enterDefensive OOG at 500k). RiskOracle reused.",
    previous_deployment: {
      deployed_at: prev.deployed_at,
      risk_oracle: prev.risk_oracle,
      aegis_reactive: prev.aegis_reactive,
      aegis_vault: prev.aegis_vault,
    },
    transactions: {
      oracle_deploy: prev.transactions.oracle_deploy,
      reactive_deploy: reactiveDeployTx,
      vault_deploy: vaultDeployTx,
      set_vault: setTx.hash,
      deposit_reactive: depReactive.hash,
      deposit_vault: depVault.hash,
      vault_seed: seedTx.hash,
    },
  };
  console.log("wrote", saveDeployments(out));
  console.log(JSON.stringify(out, null, 2));
}

main().catch((e) => {
  console.error("redeploy failed:", e.shortMessage || e.message);
  process.exit(1);
});
