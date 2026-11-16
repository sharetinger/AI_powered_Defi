// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @notice Shared custom errors used across CoreX contracts.
library CoreXErrors {
    error ZeroAddress();
    error IdenticalTokens();
    error InvalidToken();
    error InvalidAmount();
    error InsufficientLiquidity();
    error InsufficientInputAmount();
    error InsufficientOutputAmount();
    error InsufficientLiquidityMinted();
    error InsufficientLiquidityBurned();
    error Forbidden();
    error AlreadyInitialized();
}

