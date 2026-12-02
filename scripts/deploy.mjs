// Deploy Aegis to testnet and wire the full loop.
// Order (forced by the auth cycle): RiskOracle (Sepolia) -> AegisReactive
// (Lasna) -> AegisVault (Sepolia, needs reactive address) -> setVault on
// the reactive contract -> fund both sides via depositTo -> seed the vault.
//
// Funding needed before running (throwaway deployer wallet in .env):
//   Sepolia ETH ~0.35  (deploys + vault funding + callback reserves)
//   lREACT     ~2      (reactive contract reserves; 0.1 Sepolia ETH -> 10 lREACT
//                       via the faucet contract 0x9b9B...Cf434, request(address))
// Writes deployments/testnet.json.
import { ethers } from "ethers";
import {
  ROOT, SEPOLIA_RPC, LASNA_RPC, SEPOLIA_CHAIN_ID, LASNA_CHAIN_ID,
  SEPOLIA_CALLBACK_PROXY, SYSTEM_CONTRACT,
  loadEnv, loadArtifact, saveDeployments, sepoliaTxUrl, lasnaTxUrl,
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
  const wallet = new ethers.Wallet(env.PRIVATE_KEY);
  console.log("deployer:", wallet.address);

  const sepolia = new ethers.JsonRpcProvider(SEPOLIA_RPC, SEPOLIA_CHAIN_ID);
  const lasna = new ethers.JsonRpcProvider(LASNA_RPC, LASNA_CHAIN_ID);
  const sepoliaSigner = wallet.connect(sepolia);
  const lasnaSigner = wallet.connect(lasna);

  const sepoliaEth = await sepolia.getBalance(wallet.address);
  const lasnaReact = await lasna.getBalance(wallet.address);
  console.log("Sepolia ETH:", ethers.formatEther(sepoliaEth));
  console.log("Lasna lREACT:", ethers.formatEther(lasnaReact));
  if (sepoliaEth < ethers.parseEther("0.25")) {
    throw new Error("Need >= 0.25 Sepolia ETH (deploys + vault funding). Get some from a Sepolia faucet first.");
  }
  if (lasnaReact < ethers.parseEther("1")) {
    throw new Error("Need >= 1 lREACT. Send Sepolia ETH to the Reactive faucet contract (see README).");
  }

  // 1. RiskOracle on Sepolia.
  const oracleArt = loadArtifact("RiskOracle");
  const Oracle = new ethers.ContractFactory(oracleArt.abi, oracleArt.bytecode.object, sepoliaSigner);
  const oracle = await Oracle.deploy();
  await oracle.waitForDeployment();
  const oracleAddr = await oracle.getAddress();
  console.log("RiskOracle:", oracleAddr, sepoliaTxUrl((await oracle.deploymentTransaction()).hash));

  // 2. AegisReactive on Lasna (vault set later).
  const reactiveArt = loadArtifact("AegisReactive");
  const Reactive = new ethers.ContractFactory(reactiveArt.abi, reactiveArt.bytecode.object, lasnaSigner);
  const reactive = await Reactive.deploy(SEPOLIA_CHAIN_ID, oracleAddr, ethers.ZeroAddress, SEPOLIA_CHAIN_ID, {
    value: ethers.parseEther("0.5"), // starting balance; reserves topped up via depositTo below
  });
  await reactive.waitForDeployment();
  const reactiveAddr = await reactive.getAddress();
  console.log("AegisReactive:", reactiveAddr, lasnaTxUrl((await reactive.deploymentTransaction()).hash));

  // 3. AegisVault on Sepolia (needs reactive address + proxy).
  const vaultArt = loadArtifact("AegisVault");
  const Vault = new ethers.ContractFactory(vaultArt.abi, vaultArt.bytecode.object, sepoliaSigner);
  const vault = await Vault.deploy(SEPOLIA_CALLBACK_PROXY, reactiveAddr, {
    value: ethers.parseEther("0.05"), // starting balance for callback fees
  });
  await vault.waitForDeployment();
  const vaultAddr = await vault.getAddress();
  console.log("AegisVault:", vaultAddr, sepoliaTxUrl((await vault.deploymentTransaction()).hash));

  // 4. Wire the vault into the reactive contract.
  const setTx = await reactive.setVault(vaultAddr);
  await setTx.wait();
  console.log("setVault:", lasnaTxUrl(setTx.hash));

  // 5. Fund reserves via depositTo (charges draw on reserves first).
  const system = new ethers.Contract(SYSTEM_CONTRACT, SYSTEM_ABI, lasnaSigner);
  const depReactive = await system.depositTo(reactiveAddr, { value: ethers.parseEther("1.5") });
  await depReactive.wait();
  console.log("depositTo reactive (1.5 lREACT):", lasnaTxUrl(depReactive.hash));

  const proxy = new ethers.Contract(SEPOLIA_CALLBACK_PROXY, PROXY_ABI, sepoliaSigner);
  const depVault = await proxy.depositTo(vaultAddr, { value: ethers.parseEther("0.05") });
  await depVault.wait();
  console.log("depositTo vault (0.05 ETH):", sepoliaTxUrl(depVault.hash));

  // 6. Seed the vault with mock protected funds.
  const seedTx = await vault.deposit({ value: ethers.parseEther("0.05") });
  await seedTx.wait();
  console.log("vault seeded with 0.05 ETH protected funds:", sepoliaTxUrl(seedTx.hash));

  const out = {
    network: "testnet",
    deployed_at: new Date().toISOString(),
    deployer: wallet.address,
    sepolia_chain_id: SEPOLIA_CHAIN_ID,
    lasna_chain_id: LASNA_CHAIN_ID,
    risk_oracle: oracleAddr,
    aegis_reactive: reactiveAddr,
    aegis_vault: vaultAddr,
    callback_proxy_sepolia: SEPOLIA_CALLBACK_PROXY,
    system_contract: SYSTEM_CONTRACT,
    transactions: {
      oracle_deploy: (await oracle.deploymentTransaction()).hash,
      reactive_deploy: (await reactive.deploymentTransaction()).hash,
      vault_deploy: (await vault.deploymentTransaction()).hash,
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
  console.error("deploy failed:", e.shortMessage || e.message);
  process.exit(1);
});
