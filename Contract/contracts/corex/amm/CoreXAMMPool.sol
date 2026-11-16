// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

import {CoreXErrors} from "../utils/CoreXErrors.sol";
import {ICoreXAMMPool} from "./interfaces/ICoreXAMMPool.sol";
import {UQ112x112} from "./libraries/UQ112x112.sol";

/// @notice Constant-product AMM pool for two ERC20 tokens (V2-style).
/// @dev Designed to be created by `CoreXFactory` via CREATE2 and initialized once.
contract CoreXAMMPool is ERC20, ReentrancyGuard, ICoreXAMMPool {
    using SafeERC20 for IERC20;
    using UQ112x112 for uint224;

    uint256 public constant MINIMUM_LIQUIDITY = 1000;
    /// @dev OZ ERC20 disallows minting to address(0); use a dead address instead.
    address private constant BURN_ADDRESS = 0x000000000000000000000000000000000000dEaD;

    address public immutable factory;
    address public token0;
    address public token1;

    uint112 private reserve0;
    uint112 private reserve1;
    uint32 private _blockTimestampLast;

    uint256 public price0CumulativeLast;
    uint256 public price1CumulativeLast;

    uint256 private unlocked = 1;
    modifier lock() {
        require(unlocked == 1, "LOCKED");
        unlocked = 0;
        _;
        unlocked = 1;
    }

    constructor() ERC20("CoreX LP Token", "COREX-LP") {
        factory = msg.sender;
    }

    function initialize(address token0_, address token1_) external {
        if (msg.sender != factory) revert CoreXErrors.Forbidden();
        if (token0 != address(0) || token1 != address(0)) revert CoreXErrors.AlreadyInitialized();
        if (token0_ == address(0) || token1_ == address(0)) revert CoreXErrors.ZeroAddress();
        if (token0_ == token1_) revert CoreXErrors.IdenticalTokens();
        (address a0, address a1) = token0_ < token1_ ? (token0_, token1_) : (token1_, token0_);
        token0 = a0;
        token1 = a1;
    }

    function getReserves() public view returns (uint112, uint112, uint32) {
        return (reserve0, reserve1, _blockTimestampLast);
    }

    function _safeTransfer(address token, address to, uint256 value) private {
        IERC20(token).safeTransfer(to, value);
    }

    function _update(uint256 balance0, uint256 balance1, uint112 _reserve0, uint112 _reserve1) private {
        if (balance0 > type(uint112).max || balance1 > type(uint112).max) revert CoreXErrors.InvalidAmount();

        uint32 blockTimestamp = uint32(block.timestamp % 2 ** 32);
        unchecked {
            uint32 timeElapsed = blockTimestamp - _blockTimestampLast;
            if (timeElapsed > 0 && _reserve0 != 0 && _reserve1 != 0) {
                price0CumulativeLast += uint256(UQ112x112.encode(_reserve1).uqdiv(_reserve0)) * timeElapsed;
                price1CumulativeLast += uint256(UQ112x112.encode(_reserve0).uqdiv(_reserve1)) * timeElapsed;
            }
        }

        reserve0 = uint112(balance0);
        reserve1 = uint112(balance1);
        _blockTimestampLast = blockTimestamp;

        emit Sync(reserve0, reserve1);
    }

    function _mintFee(uint112 _reserve0, uint112 _reserve1) private returns (bool feeOn) {
        _reserve0;
        _reserve1;
        feeOn = false;
    }

    function mint(address to) external lock nonReentrant returns (uint256 liquidity) {
        if (to == address(0)) revert CoreXErrors.ZeroAddress();

        (uint112 _reserve0, uint112 _reserve1,) = getReserves();
        uint256 balance0 = IERC20(token0).balanceOf(address(this));
        uint256 balance1 = IERC20(token1).balanceOf(address(this));
        uint256 amount0 = balance0 - _reserve0;
        uint256 amount1 = balance1 - _reserve1;

        bool feeOn = _mintFee(_reserve0, _reserve1);
        uint256 _totalSupply = totalSupply();

        if (_totalSupply == 0) {
            liquidity = Math.sqrt(amount0 * amount1) - MINIMUM_LIQUIDITY;
            _mint(BURN_ADDRESS, MINIMUM_LIQUIDITY);
        } else {
            liquidity = Math.min((amount0 * _totalSupply) / _reserve0, (amount1 * _totalSupply) / _reserve1);
        }

        if (liquidity == 0) revert CoreXErrors.InsufficientLiquidityMinted();
        _mint(to, liquidity);

        _update(balance0, balance1, _reserve0, _reserve1);
        if (feeOn) {
            // no-op for now
        }

        emit Mint(msg.sender, amount0, amount1);
    }

    function burn(address to) external lock nonReentrant returns (uint256 amount0, uint256 amount1) {
        if (to == address(0)) revert CoreXErrors.ZeroAddress();

        (uint112 _reserve0, uint112 _reserve1,) = getReserves();
        address _token0 = token0;
        address _token1 = token1;

        uint256 balance0 = IERC20(_token0).balanceOf(address(this));
        uint256 balance1 = IERC20(_token1).balanceOf(address(this));

        uint256 liquidity = balanceOf(address(this));
        bool feeOn = _mintFee(_reserve0, _reserve1);
        uint256 _totalSupply = totalSupply();

        amount0 = (liquidity * balance0) / _totalSupply;
        amount1 = (liquidity * balance1) / _totalSupply;
        if (amount0 == 0 || amount1 == 0) revert CoreXErrors.InsufficientLiquidityBurned();

        _burn(address(this), liquidity);
        _safeTransfer(_token0, to, amount0);
        _safeTransfer(_token1, to, amount1);

        balance0 = IERC20(_token0).balanceOf(address(this));
        balance1 = IERC20(_token1).balanceOf(address(this));

        _update(balance0, balance1, _reserve0, _reserve1);
        if (feeOn) {
            // no-op for now
        }

        emit Burn(msg.sender, amount0, amount1, to);
    }

    function swap(uint256 amount0Out, uint256 amount1Out, address to) external lock nonReentrant {
        if (amount0Out == 0 && amount1Out == 0) revert CoreXErrors.InsufficientOutputAmount();
        (uint112 _reserve0, uint112 _reserve1,) = getReserves();
        if (amount0Out >= _reserve0 || amount1Out >= _reserve1) revert CoreXErrors.InsufficientLiquidity();
        if (to == token0 || to == token1 || to == address(0)) revert CoreXErrors.InvalidToken();

        if (amount0Out > 0) _safeTransfer(token0, to, amount0Out);
        if (amount1Out > 0) _safeTransfer(token1, to, amount1Out);

        uint256 balance0 = IERC20(token0).balanceOf(address(this));
        uint256 balance1 = IERC20(token1).balanceOf(address(this));

        uint256 amount0In = balance0 > (_reserve0 - amount0Out) ? balance0 - (_reserve0 - amount0Out) : 0;
        uint256 amount1In = balance1 > (_reserve1 - amount1Out) ? balance1 - (_reserve1 - amount1Out) : 0;
        if (amount0In == 0 && amount1In == 0) revert CoreXErrors.InsufficientInputAmount();

        uint256 balance0Adjusted = (balance0 * 10_000) - (amount0In * 30);
        uint256 balance1Adjusted = (balance1 * 10_000) - (amount1In * 30);
        if (balance0Adjusted * balance1Adjusted < uint256(_reserve0) * uint256(_reserve1) * (10_000 ** 2)) {
            revert CoreXErrors.InsufficientLiquidity();
        }

        _update(balance0, balance1, _reserve0, _reserve1);
        emit Swap(msg.sender, amount0In, amount1In, amount0Out, amount1Out, to);
    }

    function skim(address to) external lock nonReentrant {
        if (to == address(0)) revert CoreXErrors.ZeroAddress();
        (uint112 _reserve0, uint112 _reserve1,) = getReserves();
        _safeTransfer(token0, to, IERC20(token0).balanceOf(address(this)) - _reserve0);
        _safeTransfer(token1, to, IERC20(token1).balanceOf(address(this)) - _reserve1);
    }

    function sync() external lock nonReentrant {
        (uint112 _reserve0, uint112 _reserve1,) = getReserves();
        _update(IERC20(token0).balanceOf(address(this)), IERC20(token1).balanceOf(address(this)), _reserve0, _reserve1);
    }
}

