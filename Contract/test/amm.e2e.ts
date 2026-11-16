import { expect } from "chai";
import { ethers } from "hardhat";

describe("CoreX AMM (factory/pool/router)", function () {
  it("adds liquidity and swaps single-hop", async function () {
    const [deployer, trader] = await ethers.getSigners();

    const Token = await ethers.getContractFactory("CoreXToken");
    const oneMillion = ethers.parseUnits("1000000", 18);
    const tokenA = await Token.deploy("CoreX Token A", "CXA", oneMillion, deployer.address, deployer.address);
    const tokenB = await Token.deploy("CoreX Token B", "CXB", oneMillion, deployer.address, deployer.address);
    await tokenA.waitForDeployment();
    await tokenB.waitForDeployment();

    const Factory = await ethers.getContractFactory("CoreXFactory");
    const factory = await Factory.deploy(deployer.address);
    await factory.waitForDeployment();

    const Router = await ethers.getContractFactory("CoreXRouter");
    const router = await Router.deploy(await factory.getAddress());
    await router.waitForDeployment();

    const amountA = ethers.parseUnits("10000", 18);
    const amountB = ethers.parseUnits("20000", 18);
    await (await tokenA.approve(await router.getAddress(), amountA)).wait();
    await (await tokenB.approve(await router.getAddress(), amountB)).wait();

    await (
      await router.addLiquidity(
        await tokenA.getAddress(),
        await tokenB.getAddress(),
        amountA,
        amountB,
        0,
        0,
        deployer.address
      )
    ).wait();

    const poolAddress = await factory.getPool(await tokenA.getAddress(), await tokenB.getAddress());
    expect(poolAddress).to.properAddress;

    // send trader some tokenA
    const tradeIn = ethers.parseUnits("100", 18);
    await (await tokenA.transfer(trader.address, tradeIn)).wait();
    await (await tokenA.connect(trader).approve(await router.getAddress(), tradeIn)).wait();

    const balBefore = await tokenB.balanceOf(trader.address);
    await (
      await router.connect(trader).swapExactTokensForTokens(
        tradeIn,
        0,
        [await tokenA.getAddress(), await tokenB.getAddress()],
        trader.address
      )
    ).wait();
    const balAfter = await tokenB.balanceOf(trader.address);
    expect(balAfter).to.be.gt(balBefore);
  });
});

