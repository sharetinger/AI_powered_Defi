// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ICoreXFactory} from "../interfaces/ICoreXFactory.sol";
import {ICoreXAMMPool} from "../interfaces/ICoreXAMMPool.sol";

import {CoreXErrors} from "../../utils/CoreXErrors.sol";

library CoreXAMMLibrary {
    uint256 internal constant BPS_DENOM = 10_000;
    uint256 internal constant DEFAULT_FEE_BPS = 30; // 0.30%

    function sortTokens(address tokenA, address tokenB) internal pure returns (address token0, address token1) {
        if (tokenA == tokenB) revert CoreXErrors.IdenticalTokens();
        if (tokenA == address(0) || tokenB == address(0)) revert CoreXErrors.ZeroAddress();
        (token0, token1) = tokenA < tokenB ? (tokenA, tokenB) : (tokenB, tokenA);
    }

    function poolFor(address factory, address tokenA, address tokenB) internal view returns (address pool) {
        pool = ICoreXFactory(factory).getPool(tokenA, tokenB);
        if (pool == address(0)) revert CoreXErrors.InsufficientLiquidity();
    }

    function getReserves(address factory, address tokenA, address tokenB)
        internal
        view
        returns (uint256 reserveA, uint256 reserveB)
    {
        (address token0,) = sortTokens(tokenA, tokenB);
        address pool = ICoreXFactory(factory).getPool(tokenA, tokenB);
        if (pool == address(0)) revert CoreXErrors.InsufficientLiquidity();
        (uint112 reserve0, uint112 reserve1,) = ICoreXAMMPool(pool).getReserves();
        (reserveA, reserveB) = tokenA == token0 ? (reserve0, reserve1) : (reserve1, reserve0);
    }

    function quote(uint256 amountA, uint256 reserveA, uint256 reserveB) internal pure returns (uint256 amountB) {
        if (amountA == 0) revert CoreXErrors.InvalidAmount();
        if (reserveA == 0 || reserveB == 0) revert CoreXErrors.InsufficientLiquidity();
        amountB = (amountA * reserveB) / reserveA;
    }

    function getAmountOut(uint256 amountIn, uint256 reserveIn, uint256 reserveOut)
        internal
        pure
        returns (uint256 amountOut)
    {
        if (amountIn == 0) revert CoreXErrors.InsufficientInputAmount();
        if (reserveIn == 0 || reserveOut == 0) revert CoreXErrors.InsufficientLiquidity();
        uint256 amountInWithFee = (amountIn * (BPS_DENOM - DEFAULT_FEE_BPS)) / BPS_DENOM;
        uint256 numerator = amountInWithFee * reserveOut;
        uint256 denominator = reserveIn + amountInWithFee;
        amountOut = numerator / denominator;
    }
}

