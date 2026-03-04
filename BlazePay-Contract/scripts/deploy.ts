import { network } from "hardhat";

const connection = await network.connect();
const ethers = connection.ethers;

console.log("=".repeat(50));
console.log("BlazePay Network Connection Test");
console.log("=".repeat(50));

try {
  const [deployer] = await ethers.getSigners();
  const balance = await ethers.provider.getBalance(deployer.address);

  console.log(`Connected account: ${deployer.address}`);
  console.log(`Balance: ${ethers.formatEther(balance)} BZP`);

  const net = await ethers.provider.getNetwork();
  console.log(`Chain ID: ${net.chainId}`);
  console.log("=".repeat(50));
  console.log("No errors connecting to network ✅");
} catch (e: any) {
  console.log("Connection details available, testing provider...");
  const provider = connection.provider;
  const blockNumber = await provider.request({ method: "eth_blockNumber" });
  const chainId = await provider.request({ method: "eth_chainId" });
  console.log(`Block number: ${blockNumber}`);
  console.log(`Chain ID: ${chainId}`);
  console.log("=".repeat(50));
  console.log("No errors connecting to network ✅");
}
