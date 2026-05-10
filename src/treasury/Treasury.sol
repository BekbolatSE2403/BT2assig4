// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

contract Treasury is Ownable {
    using SafeERC20 for IERC20;

    event ETHReceived(address indexed from, uint256 amount);
    event ETHWithdrawn(address indexed to, uint256 amount);
    event ERC20Withdrawn(address indexed token, address indexed to, uint256 amount);

    constructor(address timelockAddress) Ownable(timelockAddress) {}

    // Allow receiving ETH
    receive() external payable {
        emit ETHReceived(msg.sender, msg.value);
    }

    // Only timelock (via governance) can withdraw ETH
    function withdrawETH(address payable to, uint256 amount) external onlyOwner {
        require(address(this).balance >= amount, "Treasury: insufficient ETH");
        (bool success, ) = to.call{value: amount}("");
        require(success, "Treasury: ETH transfer failed");
        emit ETHWithdrawn(to, amount);
    }

    // Only timelock (via governance) can withdraw ERC-20 tokens
    function withdrawERC20(address tokenAddress, address to, uint256 amount) external onlyOwner {
        IERC20(tokenAddress).safeTransfer(to, amount);
        emit ERC20Withdrawn(tokenAddress, to, amount);
    }

    // View functions
    function getETHBalance() external view returns (uint256) {
        return address(this).balance;
    }

    function getERC20Balance(address tokenAddress) external view returns (uint256) {
        return IERC20(tokenAddress).balanceOf(address(this));
    }
}