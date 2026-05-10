// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/tokens/GovernanceToken.sol";
import "../src/governance/MyGovernor.sol";
import "../src/treasury/Treasury.sol";
import "../src/controlled/Box.sol";
import "@openzeppelin/contracts/governance/IGovernor.sol";
import "@openzeppelin/contracts/governance/TimelockController.sol";

contract TreasuryTest is Test {
    GovernanceToken public token;
    TimelockController public timelock;
    MyGovernor public governor;
    Treasury public treasury;
    Box public box;

    address public deployer = makeAddr("deployer");
    address public proposer = makeAddr("proposer");
    address public voter1 = makeAddr("voter1");
    address public voter2 = makeAddr("voter2");
    address public recipient = makeAddr("recipient");

    uint256 public constant PROPOSAL_THRESHOLD = 100_000e18;

    function setUp() public {
        vm.prank(deployer);
        token = new GovernanceToken();

        address[] memory proposers = new address[](0);
        address[] memory executors = new address[](0);
        address admin = deployer;

        vm.prank(deployer);
        timelock = new TimelockController(2 days, proposers, executors, admin);

        vm.prank(deployer);
        governor = new MyGovernor(IVotes(address(token)), timelock);

        // Deploy treasury and box owned by timelock
        vm.prank(deployer);
        treasury = new Treasury(address(timelock));

        vm.prank(deployer);
        box = new Box(address(timelock));

        bytes32 proposerRole = timelock.PROPOSER_ROLE();
        bytes32 executorRole = timelock.EXECUTOR_ROLE();
        bytes32 cancellerRole = timelock.CANCELLER_ROLE();

        vm.startPrank(deployer);
        timelock.grantRole(proposerRole, address(governor));
        timelock.grantRole(executorRole, address(governor));
        timelock.grantRole(cancellerRole, address(governor));
        timelock.grantRole(executorRole, address(0));
        timelock.renounceRole(timelock.DEFAULT_ADMIN_ROLE(), deployer);
        vm.stopPrank();

        vm.startPrank(deployer);
        token.transfer(proposer, PROPOSAL_THRESHOLD + 1_000e18);
        token.transfer(voter1, 10_000_000e18);
        token.transfer(voter2, 5_000_000e18);
        vm.stopPrank();

        vm.prank(proposer);
        token.delegate(proposer);
        vm.prank(voter1);
        token.delegate(voter1);
        vm.prank(voter2);
        token.delegate(voter2);

        vm.roll(block.number + 1);
    }

    // ========== TEST 1: Box - Governance Controlled Store ==========
    function test_BoxGovernanceStore() public {
        // Initial value should be 0
        assertEq(box.retrieve(), 0);

        // Create proposal to set Box value to 42
        address[] memory targets = new address[](1);
        targets[0] = address(box);
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = abi.encodeWithSignature("store(uint256)", uint256(42));

        vm.prank(proposer);
        uint256 proposalId = governor.propose(targets, values, calldatas, "Set Box to 42");

        // Advance past voting delay
        vm.roll(block.number + governor.votingDelay() + 1);

        // Vote
        vm.prank(voter1);
        governor.castVote(proposalId, 1);
        vm.prank(voter2);
        governor.castVote(proposalId, 1);

        // Advance past voting period
        vm.roll(block.number + governor.votingPeriod() + 1);
        assertEq(uint256(governor.state(proposalId)), 4); // Succeeded

        // Queue
        bytes32 descHash = keccak256(bytes("Set Box to 42"));
        governor.queue(targets, values, calldatas, descHash);
        assertEq(uint256(governor.state(proposalId)), 5); // Queued

        // Advance past timelock delay
        vm.warp(block.timestamp + timelock.getMinDelay() + 1);

        // Execute
        governor.execute(targets, values, calldatas, descHash);
        assertEq(uint256(governor.state(proposalId)), 7); // Executed

        // Verify Box value changed
        assertEq(box.retrieve(), 42);
    }

    // ========== TEST 2: Box - Only Timelock Can Store ==========
    function test_BoxOnlyTimelockCanStore() public {
        vm.prank(deployer);
        vm.expectRevert(abi.encodeWithSignature("OwnableUnauthorizedAccount(address)", deployer));
        box.store(99);
    }

    // ========== TEST 3: Treasury - Receive ETH ==========
    function test_TreasuryReceiveETH() public {
        uint256 sendAmount = 10 ether;
        vm.deal(deployer, sendAmount);
        vm.prank(deployer);
        (bool success, ) = address(treasury).call{value: sendAmount}("");
        assertTrue(success);
        assertEq(address(treasury).balance, sendAmount);
        assertEq(treasury.getETHBalance(), sendAmount);
    }

    // ========== TEST 4: Treasury - Governance Withdraw ETH ==========
    function test_TreasuryGovernanceWithdrawETH() public {
        // Fund treasury
        uint256 sendAmount = 10 ether;
        vm.deal(deployer, sendAmount);
        vm.prank(deployer);
        (bool success, ) = address(treasury).call{value: sendAmount}("");
        assertTrue(success);

        uint256 recipientBalanceBefore = recipient.balance;

        // Create proposal to withdraw ETH
        address[] memory targets = new address[](1);
        targets[0] = address(treasury);
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = abi.encodeWithSignature(
            "withdrawETH(address,uint256)",
            recipient,
            1 ether
        );

        vm.prank(proposer);
        uint256 proposalId = governor.propose(
            targets, values, calldatas, "Withdraw 1 ETH"
        );

        vm.roll(block.number + governor.votingDelay() + 1);

        vm.prank(voter1);
        governor.castVote(proposalId, 1);
        vm.prank(voter2);
        governor.castVote(proposalId, 1);

        vm.roll(block.number + governor.votingPeriod() + 1);

        bytes32 descHash = keccak256(bytes("Withdraw 1 ETH"));
        governor.queue(targets, values, calldatas, descHash);

        vm.warp(block.timestamp + timelock.getMinDelay() + 1);

        governor.execute(targets, values, calldatas, descHash);

        assertEq(address(treasury).balance, 9 ether);
        assertEq(recipient.balance, recipientBalanceBefore + 1 ether);
    }

    // ========== TEST 5: Treasury - Governance Withdraw ERC20 ==========
    function test_TreasuryGovernanceWithdrawERC20() public {
        // Fund treasury with tokens
        vm.prank(deployer);
        token.transfer(address(treasury), 1000e18);

        // Create proposal to withdraw ERC20 tokens
        address[] memory targets = new address[](1);
        targets[0] = address(treasury);
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = abi.encodeWithSignature(
            "withdrawERC20(address,address,uint256)",
            address(token),
            recipient,
            100e18
        );

        vm.prank(proposer);
        uint256 proposalId = governor.propose(
            targets, values, calldatas, "Withdraw 100 GOV"
        );

        vm.roll(block.number + governor.votingDelay() + 1);

        vm.prank(voter1);
        governor.castVote(proposalId, 1);
        vm.prank(voter2);
        governor.castVote(proposalId, 1);

        vm.roll(block.number + governor.votingPeriod() + 1);

        bytes32 descHash = keccak256(bytes("Withdraw 100 GOV"));
        governor.queue(targets, values, calldatas, descHash);

        vm.warp(block.timestamp + timelock.getMinDelay() + 1);

        governor.execute(targets, values, calldatas, descHash);

        assertEq(token.balanceOf(recipient), 100e18);
        assertEq(token.balanceOf(address(treasury)), 900e18);
    }

    // ========== TEST 6: Governance Proposal Fails Without Quorum for Treasury ==========
    function test_TreasuryProposalFailsWithoutQuorum() public {
        address[] memory targets = new address[](1);
        targets[0] = address(box);
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = abi.encodeWithSignature("store(uint256)", uint256(99));

        vm.prank(proposer);
        uint256 proposalId = governor.propose(targets, values, calldatas, "Set Box to 99");

        vm.roll(block.number + governor.votingDelay() + 1);

        // Nobody votes -> quorum not met

        vm.roll(block.number + governor.votingPeriod() + 1);
        assertEq(uint256(governor.state(proposalId)), 3); // Defeated

        // Box value unchanged
        assertEq(box.retrieve(), 0);
    }
}