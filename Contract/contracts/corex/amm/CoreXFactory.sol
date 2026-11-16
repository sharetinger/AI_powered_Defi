// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ICoreXFactory} from "./interfaces/ICoreXFactory.sol";
import {CoreXErrors} from "../utils/CoreXErrors.sol";
import {CoreXAMMPool} from "./CoreXAMMPool.sol";

/// @notice Factory that creates and indexes CoreX pools.
contract CoreXFactory is ICoreXFactory {
    address public feeTo;
    address public feeToSetter;

    mapping(address => mapping(address => address)) public getPool;
    address[] public allPools;

    constructor(address feeToSetter_) {
        if (feeToSetter_ == address(0)) revert CoreXErrors.ZeroAddress();
        feeToSetter = feeToSetter_;
    }

    function allPoolsLength() external view returns (uint256) {
        return allPools.length;
    }

    function createPool(address tokenA, address tokenB) external returns (address pool) {
        if (tokenA == tokenB) revert CoreXErrors.IdenticalTokens();
        if (tokenA == address(0) || tokenB == address(0)) revert CoreXErrors.ZeroAddress();
        (address token0, address token1) = tokenA < tokenB ? (tokenA, tokenB) : (tokenB, tokenA);
        if (getPool[token0][token1] != address(0)) revert CoreXErrors.InvalidAmount();

        bytes32 salt = keccak256(abi.encodePacked(token0, token1));
        pool = address(new CoreXAMMPool{salt: salt}());
        CoreXAMMPool(pool).initialize(token0, token1);

        getPool[token0][token1] = pool;
        getPool[token1][token0] = pool;
        allPools.push(pool);

        emit PoolCreated(token0, token1, pool, allPools.length);
    }

    function setFeeTo(address feeTo_) external {
        if (msg.sender != feeToSetter) revert CoreXErrors.Forbidden();
        feeTo = feeTo_;
    }

    function setFeeToSetter(address feeToSetter_) external {
        if (msg.sender != feeToSetter) revert CoreXErrors.Forbidden();
        if (feeToSetter_ == address(0)) revert CoreXErrors.ZeroAddress();
        feeToSetter = feeToSetter_;
    }
}

