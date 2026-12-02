// Shared config + helpers for the Aegis scripts.
// Reads the throwaway deployer key from .env (gitignored, never commit).
import { readFileSync, writeFileSync, existsSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { execFileSync } from "node:child_process";
import path from "node:path";
import { ethers } from "ethers";

export const ROOT = path.dirname(path.dirname(fileURLToPath(import.meta.url)));

export const SEPOLIA_RPC = "https://ethereum-sepolia-rpc.publicnode.com";
export const LASNA_RPC = "https://lasna-rpc.rnk.dev/";
export const SEPOLIA_CHAIN_ID = 11155111;
export const LASNA_CHAIN_ID = 5318007;
export const SEPOLIA_CALLBACK_PROXY = "0xAa14d9Cd0f788Ca23d11805986C1d8bd035D23b4";
export const SYSTEM_CONTRACT = "0x8888888888888888888888888888888888888888";
export const SEPOLIA_FAUCET = "0x9b9BB25f1A81078C544C829c5EB7822d747Cf434"; // 1 ETH -> 100 lREACT

export const SEPOLIA_EXPLORER = "https://sepolia.etherscan.io";
export const LASNA_EXPLORER = "https://lasna.reactscan.net";

export function loadEnv() {
  const env = {};
  for (const line of readFileSync(path.join(ROOT, ".env"), "utf8").split("\n")) {
    const m = line.match(/^([A-Z_]+)=(.*)$/);
    if (m) env[m[1]] = m[2].trim();
  }
  return env;
}

export function loadArtifact(name) {
  const p = path.join(ROOT, "out", `${name}.sol`, `${name}.json`);
  return JSON.parse(readFileSync(p, "utf8"));
}

export function loadDeployments() {
  const p = path.join(ROOT, "deployments", "testnet.json");
  if (!existsSync(p)) throw new Error("deployments/testnet.json not found — run `npm run deploy` first");
  return JSON.parse(readFileSync(p, "utf8"));
}

export function saveDeployments(d) {
  const dir = path.join(ROOT, "deployments");
  const p = path.join(dir, "testnet.json");
  writeFileSync(p, JSON.stringify(d, null, 2) + "\n");
  return p;
}

export function sepoliaTxUrl(hash) {
  return `${SEPOLIA_EXPLORER}/tx/${hash}`;
}
export function lasnaTxUrl(hash) {
  return `${LASNA_EXPLORER}/tx/${hash}`;
}

export async function waitFor(predicate, { timeoutMs = 600_000, intervalMs = 5_000, label = "condition" } = {}) {
  const start = Date.now();
  for (;;) {
    const got = await predicate();
    if (got) return { ok: true, waitedMs: Date.now() - start };
    if (Date.now() - start > timeoutMs) return { ok: false, waitedMs: Date.now() - start };
    await new Promise((r) => setTimeout(r, intervalMs));
  }
}

export function scoreScenario(scenario) {
  const out = execFileSync(
    "python3",
    [path.join(ROOT, "ai", "score.py"), path.join(ROOT, "ai", "scenarios.json"), scenario],
    { encoding: "utf8" }
  );
  return JSON.parse(out);
}
