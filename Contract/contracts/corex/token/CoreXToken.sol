// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Burnable} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

import {CoreXErrors} from "../utils/CoreXErrors.sol";

/// @notice Simple project token with permit + burn + owner mint.
contract CoreXToken is ERC20, ERC20Burnable, ERC20Permit, Ownable {
    constructor(
        string memory name_,
        string memory symbol_,
        uint256 initialSupply,
        address initialRecipient,
        address initialOwner
    ) ERC20(name_, symbol_) ERC20Permit(name_) Ownable(initialOwner) {
        if (initialRecipient == address(0)) revert CoreXErrors.ZeroAddress();
        if (initialSupply > 0) _mint(initialRecipient, initialSupply);
    }

    function mint(address to, uint256 amount) external onlyOwner {
        if (to == address(0) || amount == 0) revert CoreXErrors.InvalidAmount();
        _mint(to, amount);
    }
}

