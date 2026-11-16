// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {ICoreXRouter} from "./interfaces/ICoreXRouter.sol";
import {ICoreXFactory} from "./interfaces/ICoreXFactory.sol";
import {ICoreXAMMPool} from "./interfaces/ICoreXAMMPool.sol";

import {CoreXAMMLibrary} from "./libraries/CoreXAMMLibrary.sol";
import {CoreXErrors} from "../utils/CoreXErrors.sol";

/// @notice Minimal router for single-hop swaps and liquidity management.
contract CoreXRouter is ICoreXRouter {
    using SafeERC20 for IERC20;

    address public immutable factory;

    constructor(address factory_) {
        if (factory_ == address(0)) revert CoreXErrors.ZeroAddress();
        factory = factory_;
    }

    function _addLiquidity(
        address tokenA,
        address tokenB,
        uint256 amountADesired,
        uint256 amountBDesired,
        uint256 amountAMin,
        uint256 amountBMin
    ) internal returns (uint256 amountA, uint256 amountB, address pool) {
        pool = ICoreXFactory(factory).getPool(tokenA, tokenB);
        if (pool == address(0)) {
            pool = ICoreXFactory(factory).createPool(tokenA, tokenB);
        }

        (uint256 reserveA, uint256 reserveB) = CoreXAMMLibrary.getReserves(factory, tokenA, tokenB);
        if (reserveA == 0 && reserveB == 0) {
            (amountA, amountB) = (amountADesired, amountBDesired);
        } else {
            uint256 amountBOptimal = CoreXAMMLibrary.quote(amountADesired, reserveA, reserveB);
            if (amountBOptimal <= amountBDesired) {
                if (amountBOptimal < amountBMin) revert CoreXErrors.InvalidAmount();
                (amountA, amountB) = (amountADesired, amountBOptimal);
            } else {
                uint256 amountAOptimal = CoreXAMMLibrary.quote(amountBDesired, reserveB, reserveA);
                if (amountAOptimal < amountAMin) revert CoreXErrors.InvalidAmount();
                (amountA, amountB) = (amountAOptimal, amountBDesired);
            }
        }
        if (amountA < amountAMin || amountB < amountBMin) revert CoreXErrors.InvalidAmount();
    }

    function addLiquidity(
        address tokenA,
        address tokenB,
        uint256 amountADesired,
        uint256 amountBDesired,
        uint256 amountAMin,
        uint256 amountBMin,
        address to
    ) external returns (uint256 amountA, uint256 amountB, uint256 liquidity) {
        if (to == address(0)) revert CoreXErrors.ZeroAddress();
        address pool;
        (amountA, amountB, pool) = _addLiquidity(tokenA, tokenB, amountADesired, amountBDesired, amountAMin, amountBMin);

        IERC20(tokenA).safeTransferFrom(msg.sender, pool, amountA);
        IERC20(tokenB).safeTransferFrom(msg.sender, pool, amountB);
        liquidity = ICoreXAMMPool(pool).mint(to);
    }

    function removeLiquidity(
        address tokenA,
        address tokenB,
        uint256 liquidity,
        uint256 amountAMin,
        uint256 amountBMin,
        address to
    ) external returns (uint256 amountA, uint256 amountB) {
        if (to == address(0)) revert CoreXErrors.ZeroAddress();
        address pool = CoreXAMMLibrary.poolFor(factory, tokenA, tokenB);

        IERC20(pool).safeTransferFrom(msg.sender, pool, liquidity);
        (uint256 amount0, uint256 amount1) = ICoreXAMMPool(pool).burn(to);

        (address token0,) = CoreXAMMLibrary.sortTokens(tokenA, tokenB);
        (amountA, amountB) = tokenA == token0 ? (amount0, amount1) : (amount1, amount0);
        if (amountA < amountAMin || amountB < amountBMin) revert CoreXErrors.InvalidAmount();
    }

    function swapExactTokensForTokens(uint256 amountIn, uint256 amountOutMin, address[] calldata path, address to)
        external
        returns (uint256 amountOut)
    {
        if (path.length != 2) revert CoreXErrors.InvalidAmount();
        if (to == address(0)) revert CoreXErrors.ZeroAddress();

        address tokenIn = path[0];
        address tokenOut = path[1];
        address pool = CoreXAMMLibrary.poolFor(factory, tokenIn, tokenOut);

        (uint256 reserveIn, uint256 reserveOut) = CoreXAMMLibrary.getReserves(factory, tokenIn, tokenOut);
        amountOut = CoreXAMMLibrary.getAmountOut(amountIn, reserveIn, reserveOut);
        if (amountOut < amountOutMin) revert CoreXErrors.InsufficientOutputAmount();

        IERC20(tokenIn).safeTransferFrom(msg.sender, pool, amountIn);

        (address token0,) = CoreXAMMLibrary.sortTokens(tokenIn, tokenOut);
        (uint256 amount0Out, uint256 amount1Out) = tokenOut == token0 ? (amountOut, uint256(0)) : (uint256(0), amountOut);
        ICoreXAMMPool(pool).swap(amount0Out, amount1Out, to);
    }
}

