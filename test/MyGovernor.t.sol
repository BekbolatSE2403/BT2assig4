// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/tokens/GovernanceToken.sol";
import "../src/governance/MyGovernor.sol";
import "@openzeppelin/contracts/governance/IGovernor.sol";
import "@openzeppelin/contracts/governance/TimelockController.sol";

contract MyGovernorTest is Test {
    GovernanceToken public token;
    TimelockController public timelock;
    MyGovernor public governor;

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
        timelock = new TimelockController(
            2 days,
            proposers,
            executors,
            admin
        );

        vm.prank(deployer);
        governor = new MyGovernor(
            IVotes(address(token)),
            timelock
        );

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
        // Fund treasury so governance can transfer tokens
        token.transfer(address(timelock), 1_000_000e18);
        vm.stopPrank();

        vm.prank(proposer);
        token.delegate(proposer);
        vm.prank(voter1);
        token.delegate(voter1);
        vm.prank(voter2);
        token.delegate(voter2);

        vm.roll(block.number + 1);
    }

    // ========== TEST 1: Governor Parameters ==========
    function test_GovernorParameters() public {
        assertEq(governor.votingDelay(), 7200);
        assertEq(governor.votingPeriod(), 50400);
        assertEq(governor.proposalThreshold(), PROPOSAL_THRESHOLD);
        assertEq(governor.quorum(block.number - 1), 4_000_000e18);
        assertEq(address(governor.token()), address(token));
        assertEq(address(governor.timelock()), address(timelock));
    }

    // ========== TEST 2: Cannot Propose Below Threshold ==========
    function test_CannotProposeBelowThreshold() public {
        // Create user with tokens below threshold
        address poorUser = makeAddr("poorUser");
        vm.prank(deployer);
        token.transfer(poorUser, 50_000e18); // below 100K threshold
        vm.prank(poorUser);
        token.delegate(poorUser);
        vm.roll(block.number + 1);

        address[] memory targets = new address[](1);
        targets[0] = address(token);
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = abi.encodeWithSignature("transfer(address,uint256)", recipient, 100e18);

        vm.prank(poorUser);
        vm.expectRevert();
        governor.propose(targets, values, calldatas, "Test Proposal");
    }

    // ========== TEST 3: Create Proposal ==========
    function test_CreateProposal() public {
        address[] memory targets = new address[](1);
        targets[0] = address(token);
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = abi.encodeWithSignature("transfer(address,uint256)", recipient, 100e18);

        vm.prank(proposer);
        uint256 proposalId = governor.propose(targets, values, calldatas, "Proposal: Transfer 100 GOV");

        assertEq(uint256(governor.state(proposalId)), uint256(IGovernor.ProposalState.Pending));
        assertGt(proposalId, 0);
    }

    // ========== TEST 4: Full Proposal Lifecycle - Succeeded ==========
    function test_FullProposalLifecycle() public {
        address[] memory targets = new address[](1);
        targets[0] = address(token);
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = abi.encodeWithSignature("transfer(address,uint256)", recipient, 100e18);

        vm.prank(proposer);
        uint256 proposalId = governor.propose(targets, values, calldatas, "Transfer 100 GOV");
        assertEq(uint256(governor.state(proposalId)), 0);

        vm.roll(block.number + governor.votingDelay() + 1);
        assertEq(uint256(governor.state(proposalId)), 1);

        vm.prank(voter1);
        governor.castVote(proposalId, 1);
        vm.prank(voter2);
        governor.castVote(proposalId, 1);

        vm.roll(block.number + governor.votingPeriod() + 1);
        assertEq(uint256(governor.state(proposalId)), 4);

        bytes32 descHash = keccak256(bytes("Transfer 100 GOV"));
        governor.queue(targets, values, calldatas, descHash);
        assertEq(uint256(governor.state(proposalId)), 5);

        vm.warp(block.timestamp + timelock.getMinDelay() + 1);

        governor.execute(targets, values, calldatas, descHash);
        assertEq(uint256(governor.state(proposalId)), 7);

        assertEq(token.balanceOf(recipient), 100e18);
    }

    // ========== TEST 5: Proposal Defeated ==========
    function test_ProposalDefeated() public {
        address[] memory targets = new address[](1);
        targets[0] = address(token);
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = abi.encodeWithSignature("transfer(address,uint256)", recipient, 100e18);

        vm.prank(proposer);
        uint256 proposalId = governor.propose(targets, values, calldatas, "Bad Proposal");

        vm.roll(block.number + governor.votingDelay() + 1);

        vm.prank(voter1);
        governor.castVote(proposalId, 0);

        vm.roll(block.number + governor.votingPeriod() + 1);
        assertEq(uint256(governor.state(proposalId)), 3);
    }

    // ========== TEST 6: Quorum Not Met ==========
    function test_QuorumNotMet() public {
        address smallVoter = makeAddr("smallVoter");
        vm.prank(deployer);
        token.transfer(smallVoter, 100_000e18);
        vm.prank(smallVoter);
        token.delegate(smallVoter);
        vm.roll(block.number + 1);

        address[] memory targets = new address[](1);
        targets[0] = address(token);
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = abi.encodeWithSignature("transfer(address,uint256)", recipient, 100e18);

        vm.prank(proposer);
        uint256 proposalId = governor.propose(targets, values, calldatas, "Low Turnout Proposal");

        vm.roll(block.number + governor.votingDelay() + 1);

        vm.prank(smallVoter);
        governor.castVote(proposalId, 1);

        vm.roll(block.number + governor.votingPeriod() + 1);
        assertEq(uint256(governor.state(proposalId)), 3);
    }

    // ========== TEST 7: Vote With Delegated Power ==========
    function test_VoteWithDelegatedPower() public {
        address delegator = makeAddr("delegator");
        address delegate = makeAddr("delegate");

        vm.prank(deployer);
        token.transfer(delegator, 2_000_000e18);
        vm.prank(delegator);
        token.delegate(delegate);
        vm.roll(block.number + 1);

        assertEq(token.getVotes(delegate), 2_000_000e18);

        address[] memory targets = new address[](1);
        targets[0] = address(token);
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = abi.encodeWithSignature("transfer(address,uint256)", recipient, 100e18);

        vm.prank(proposer);
        uint256 proposalId = governor.propose(targets, values, calldatas, "Delegation Vote Test");

        vm.roll(block.number + governor.votingDelay() + 1);

        vm.prank(delegate);
        governor.castVote(proposalId, 1);

        vm.prank(voter1);
        governor.castVote(proposalId, 1);

        vm.roll(block.number + governor.votingPeriod() + 1);
        assertEq(uint256(governor.state(proposalId)), 4);
    }

    // ========== TEST 8: Cannot Vote Twice ==========
    function test_CannotVoteTwice() public {
        address[] memory targets = new address[](1);
        targets[0] = address(token);
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = abi.encodeWithSignature("transfer(address,uint256)", recipient, 100e18);

        vm.prank(proposer);
        uint256 proposalId = governor.propose(targets, values, calldatas, "No Double Vote");

        vm.roll(block.number + governor.votingDelay() + 1);

        vm.prank(voter1);
        governor.castVote(proposalId, 1);

        vm.prank(voter1);
        vm.expectRevert();
        governor.castVote(proposalId, 1);
    }

    // ========== TEST 9: Cannot Execute Before Timelock Delay ==========
    function test_CannotExecuteBeforeTimelockDelay() public {
        address[] memory targets = new address[](1);
        targets[0] = address(token);
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = abi.encodeWithSignature("transfer(address,uint256)", recipient, 100e18);

        vm.prank(proposer);
        uint256 proposalId = governor.propose(targets, values, calldatas, "Early Execute Test");

        vm.roll(block.number + governor.votingDelay() + 1);

        vm.prank(voter1);
        governor.castVote(proposalId, 1);
        vm.prank(voter2);
        governor.castVote(proposalId, 1);

        vm.roll(block.number + governor.votingPeriod() + 1);

        bytes32 descHash = keccak256(bytes("Early Execute Test"));
        governor.queue(targets, values, calldatas, descHash);

        // Timelock delay has NOT passed, execution should revert
        vm.expectRevert();
        governor.execute(targets, values, calldatas, descHash);
    }

    // ========== TEST 10: Cancel Proposal ==========
    function test_CancelProposal() public {
        address[] memory targets = new address[](1);
        targets[0] = address(token);
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = abi.encodeWithSignature("transfer(address,uint256)", recipient, 100e18);

        vm.prank(proposer);
        uint256 proposalId = governor.propose(targets, values, calldatas, "Cancel Me");

        vm.prank(proposer);
        governor.cancel(targets, values, calldatas, keccak256(bytes("Cancel Me")));

        assertEq(uint256(governor.state(proposalId)), 2);
    }

    // ========== TEST 11: Cannot Propose Without Delegation ==========
    function test_CannotProposeWithoutDelegation() public {
        address noDelegator = makeAddr("noDelegator");
        vm.prank(deployer);
        token.transfer(noDelegator, PROPOSAL_THRESHOLD + 1_000e18);
        vm.roll(block.number + 1);

        address[] memory targets = new address[](1);
        targets[0] = address(token);
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = abi.encodeWithSignature("transfer(address,uint256)", recipient, 100e18);

        vm.prank(noDelegator);
        vm.expectRevert();
        governor.propose(targets, values, calldatas, "No Delegation");
    }

    // ========== TEST 12: Abstain Vote ==========
    function test_AbstainVote() public {
        address[] memory targets = new address[](1);
        targets[0] = address(token);
        uint256[] memory values = new uint256[](1);
        values[0] = 0;
        bytes[] memory calldatas = new bytes[](1);
        calldatas[0] = abi.encodeWithSignature("transfer(address,uint256)", recipient, 100e18);

        vm.prank(proposer);
        uint256 proposalId = governor.propose(targets, values, calldatas, "Abstain Test");

        vm.roll(block.number + governor.votingDelay() + 1);

        vm.prank(voter1);
        governor.castVote(proposalId, 1);
        vm.prank(voter2);
        governor.castVote(proposalId, 2);

        vm.roll(block.number + governor.votingPeriod() + 1);

        assertEq(uint256(governor.state(proposalId)), 4);

        (uint256 againstVotes, uint256 forVotes, uint256 abstainVotes) =
            governor.proposalVotes(proposalId);
        assertEq(forVotes, 10_000_000e18);
        assertEq(againstVotes, 0);
        assertEq(abstainVotes, 5_000_000e18);
    }
}