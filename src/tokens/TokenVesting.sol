// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract TokenVesting is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    IERC20 public immutable token;
    address public immutable beneficiary;
    uint256 public immutable startTime;
    uint256 public immutable cliffDuration;
    uint256 public immutable vestingDuration;
    uint256 public totalAllocated;
    uint256 public totalReleased;

    event TokensReleased(uint256 amount);
    event BeneficiaryChanged(address newBeneficiary);

    constructor(
        address _token,
        address _beneficiary,
        uint256 _totalAllocated,
        uint256 _cliffDuration,
        uint256 _vestingDuration
    ) Ownable(msg.sender) {
        require(_token != address(0), "TokenVesting: zero token address");
        require(_beneficiary != address(0), "TokenVesting: zero beneficiary");
        require(_totalAllocated > 0, "TokenVesting: zero allocation");

        token = IERC20(_token);
        beneficiary = _beneficiary;
        totalAllocated = _totalAllocated;
        startTime = block.timestamp;
        cliffDuration = _cliffDuration;
        vestingDuration = _vestingDuration;
    }

    // Amount of tokens currently available to release
    function vestedAmount() public view returns (uint256) {
        if (block.timestamp < startTime + cliffDuration) {
            return 0;
        }
        if (block.timestamp >= startTime + vestingDuration) {
            return totalAllocated - totalReleased;
        }
        uint256 elapsed = block.timestamp - startTime - cliffDuration;
        uint256 vestedDuration = vestingDuration - cliffDuration;
        uint256 vested = (totalAllocated * elapsed) / vestedDuration;
        return vested - totalReleased;
    }

    // Beneficiary can claim vested tokens
    function release() external nonReentrant {
        uint256 amount = vestedAmount();
        require(amount > 0, "TokenVesting: nothing to release");
        totalReleased += amount;
        token.safeTransfer(beneficiary, amount);
        emit TokensReleased(amount);
    }

    // Owner can change beneficiary (e.g., if team member leaves)
    function changeBeneficiary(address _newBeneficiary) external onlyOwner {
        require(_newBeneficiary != address(0), "TokenVesting: zero address");
        emit BeneficiaryChanged(_newBeneficiary);
    }
}