import { ethers } from "hardhat";

async function main() {
  const [deployer] = await ethers.getSigners();

  const Token = await ethers.getContractFactory("CoreXToken");
  const oneMillion = ethers.parseUnits("1000000", 18);

  const tokenA = await Token.deploy(
    "CoreX Token A",
    "CXA",
    oneMillion,
    deployer.address,
    deployer.address
  );
  await tokenA.waitForDeployment();

  const tokenB = await Token.deploy(
    "CoreX Token B",
    "CXB",
    oneMillion,
    deployer.address,
    deployer.address
  );
  await tokenB.waitForDeployment();

  const Factory = await ethers.getContractFactory("CoreXFactory");
  const factory = await Factory.deploy(deployer.address);
  await factory.waitForDeployment();

  const Router = await ethers.getContractFactory("CoreXRouter");
  const router = await Router.deploy(await factory.getAddress());
  await router.waitForDeployment();

  // Create pool + seed liquidity via router
  const amountA = ethers.parseUnits("10000", 18);
  const amountB = ethers.parseUnits("20000", 18);
  await (await tokenA.approve(await router.getAddress(), amountA)).wait();
  await (await tokenB.approve(await router.getAddress(), amountB)).wait();

  const addTx = await router.addLiquidity(
    await tokenA.getAddress(),
    await tokenB.getAddress(),
    amountA,
    amountB,
    0,
    0,
    deployer.address
  );
  await addTx.wait();

  const poolAddress = await factory.getPool(await tokenA.getAddress(), await tokenB.getAddress());

  console.log("Deployer:", deployer.address);
  console.log("TokenA:", await tokenA.getAddress());
  console.log("TokenB:", await tokenB.getAddress());
  console.log("Factory:", await factory.getAddress());
  console.log("Router :", await router.getAddress());
  console.log("Pool   :", poolAddress);
}

main().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});

