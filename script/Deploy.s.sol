// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import "../src/tokens/GovernanceToken.sol";
import "../src/tokens/TokenVesting.sol";
import "../src/governance/MyGovernor.sol";
import "../src/treasury/Treasury.sol";
import "../src/controlled/Box.sol";
import "@openzeppelin/contracts/governance/TimelockController.sol";

contract DeployDAO is Script {
    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerKey);

        vm.startBroadcast(deployerKey);

        // 1. Deploy GovernanceToken
        GovernanceToken token = new GovernanceToken();
        console.log("Token:", address(token));

        // 2. Deploy TimelockController (2-day delay)
        address[] memory proposers = new address[](0);
        address[] memory executors = new address[](0);
        TimelockController timelock = new TimelockController(
            2 days,
            proposers,
            executors,
            deployer
        );
        console.log("Timelock:", address(timelock));

        // 3. Deploy Governor
        MyGovernor governor = new MyGovernor(
            IVotes(address(token)),
            timelock
        );
        console.log("Governor:", address(governor));

        // 4. Deploy Treasury and Box (owned by timelock)
        Treasury treasury = new Treasury(address(timelock));
        console.log("Treasury:", address(treasury));

        Box box = new Box(address(timelock));
        console.log("Box:", address(box));

        // 5. Grant roles to Governor
        bytes32 proposerRole = timelock.PROPOSER_ROLE();
        bytes32 executorRole = timelock.EXECUTOR_ROLE();
        bytes32 cancellerRole = timelock.CANCELLER_ROLE();

        timelock.grantRole(proposerRole, address(governor));
        timelock.grantRole(executorRole, address(governor));
        timelock.grantRole(cancellerRole, address(governor));
        timelock.grantRole(executorRole, address(0)); // permissionless execution

        // 6. Revoke deployer admin role
        timelock.renounceRole(timelock.DEFAULT_ADMIN_ROLE(), deployer);

        // 7. Distribute tokens (example for Sepolia testnet)
        // 30% Treasury
        token.transfer(address(timelock), 30_000_000e18);

        // These addresses should be set before deployment:
        // 40% Team vesting
        // 20% Community airdrop
        // 10% Liquidity mining

        console.log("=== Deployment Complete ===");
        console.log("Verify with:");
        console.log("forge verify-contract", address(token), "GovernanceToken --chain sepolia");
        console.log("forge verify-contract", address(timelock), "TimelockController --chain sepolia");

        vm.stopBroadcast();
    }
}