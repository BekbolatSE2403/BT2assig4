// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/tokens/GovernanceToken.sol";
import "../src/tokens/TokenVesting.sol";

contract GovernanceTokenTest is Test {
    GovernanceToken public token;
    TokenVesting public vesting;

    address public deployer = makeAddr("deployer");
    address public team = makeAddr("team");
    address public treasury = makeAddr("treasury");
    address public airdrop = makeAddr("airdrop");
    address public liquidity = makeAddr("liquidity");
    address public user1 = makeAddr("user1");
    address public user2 = makeAddr("user2");

    uint256 public constant MAX_SUPPLY = 100_000_000e18;
    uint256 public constant TEAM_SHARE = 40_000_000e18;
    uint256 public constant TREASURY_SHARE = 30_000_000e18;
    uint256 public constant AIRDROP_SHARE = 20_000_000e18;
    uint256 public constant LIQUIDITY_SHARE = 10_000_000e18;

    function setUp() public {
        vm.startPrank(deployer);
        token = new GovernanceToken();

        // Distribute tokens as per allocation plan
        vesting = new TokenVesting(
            address(token),
            team,
            TEAM_SHARE,
            90 days,
            365 days
        );
        token.transfer(address(vesting), TEAM_SHARE);
        token.transfer(treasury, TREASURY_SHARE);
        token.transfer(airdrop, AIRDROP_SHARE);
        token.transfer(liquidity, LIQUIDITY_SHARE);

        vm.stopPrank();
    }

    // ========== TEST 1: Token Deployment & Supply ==========
    function test_TokenDeploymentAndSupply() public {
        assertEq(token.name(), "DAO Governance Token");
        assertEq(token.symbol(), "GOV");
        assertEq(token.totalSupply(), MAX_SUPPLY);
    }

    // ========== TEST 2: Token Distribution ==========
    function test_TokenDistribution() public {
        assertEq(token.balanceOf(address(vesting)), TEAM_SHARE);
        assertEq(token.balanceOf(treasury), TREASURY_SHARE);
        assertEq(token.balanceOf(airdrop), AIRDROP_SHARE);
        assertEq(token.balanceOf(liquidity), LIQUIDITY_SHARE);

        uint256 totalDistributed = token.balanceOf(address(vesting))
            + token.balanceOf(treasury)
            + token.balanceOf(airdrop)
            + token.balanceOf(liquidity)
            + token.balanceOf(deployer);
        assertEq(totalDistributed, MAX_SUPPLY);
    }

    // ========== TEST 3: Self-Delegation Activates Voting Power ==========
    function test_SelfDelegation() public {
        vm.prank(airdrop);
        token.transfer(user1, 1000e18);

        assertEq(token.getVotes(user1), 0);

        vm.prank(user1);
        token.delegate(user1);

        assertEq(token.getVotes(user1), 1000e18);
    }

    // ========== TEST 4: Delegate to Another Address ==========
    function test_DelegateToAnother() public {
        vm.prank(airdrop);
        token.transfer(user1, 1000e18);

        vm.prank(user1);
        token.delegate(user2);

        assertEq(token.getVotes(user2), 1000e18);
        assertEq(token.getVotes(user1), 0);
        assertEq(token.balanceOf(user1), 1000e18);
    }

    // ========== TEST 5: Voting Power Snapshot ==========
    function test_VotingPowerSnapshot() public {
        vm.prank(airdrop);
        token.transfer(user1, 1000e18);
        vm.prank(user1);
        token.delegate(user1);

        // Advance 1 block to lock in the checkpoint, then record snapshot
        vm.roll(block.number + 1);
        uint256 snapshotBlock = block.number;

        // Advance 1 more block, then transfer more tokens
        vm.roll(block.number + 1);

        vm.prank(airdrop);
        token.transfer(user1, 500e18);

        // Past votes at snapshot block = 1000 (before the extra transfer)
        assertEq(token.getPastVotes(user1, snapshotBlock), 1000e18);
        // Current votes = 1500
        assertEq(token.getVotes(user1), 1500e18);
    }


    // ========== TEST 6: Permit Signature (Gasless Approval) ==========
    function test_PermitSignature() public {
        uint256 user1Key = 0xA11CE;
        address user1Addr = vm.addr(user1Key);

        vm.prank(airdrop);
        token.transfer(user1Addr, 1000e18);

        uint256 deadline = block.timestamp + 1 days;
        bytes32 domainSeparator = token.DOMAIN_SEPARATOR();

        bytes32 permitTypehash = keccak256(
            "Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)"
        );
        bytes32 structHash = keccak256(
            abi.encode(
                permitTypehash,
                user1Addr,
                deployer,
                500e18,
                token.nonces(user1Addr),
                deadline
            )
        );
        bytes32 digest = keccak256(
            abi.encodePacked("\x19\x01", domainSeparator, structHash)
        );
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(user1Key, digest);

        vm.prank(deployer);
        token.permit(user1Addr, deployer, 500e18, deadline, v, r, s);

        assertEq(token.allowance(user1Addr, deployer), 500e18);
    }

    // ========== TEST 7: Vesting - No Release Before Cliff ==========
    function test_Vesting_NoReleaseBeforeCliff() public {
        vm.warp(block.timestamp + 30 days);

        uint256 vested = vesting.vestedAmount();
        assertEq(vested, 0);

        vm.prank(team);
        vm.expectRevert("TokenVesting: nothing to release");
        vesting.release();
    }

    // ========== TEST 8: Vesting - Linear Release After Cliff ==========
    function test_Vesting_LinearReleaseAfterCliff() public {
        vm.warp(block.timestamp + 180 days);

        uint256 vested = vesting.vestedAmount();
        // Cliff: 90 days, total vesting: 365 days, post-cliff period: 275 days
        // Elapsed after cliff: 180 - 90 = 90 days
        // Vested = 40M * 90 / 275
        uint256 expectedVested = (TEAM_SHARE * 90) / 275;
        assertEq(vested, expectedVested);

        vm.prank(team);
        vesting.release();

        assertEq(token.balanceOf(team), expectedVested);
        assertEq(vesting.totalReleased(), expectedVested);
    }

    // ========== TEST 9: Vesting - Full Vesting After Duration ==========
    function test_Vesting_FullVestingAfterDuration() public {
        vm.warp(block.timestamp + 366 days);

        uint256 vested = vesting.vestedAmount();
        assertEq(vested, TEAM_SHARE);

        vm.prank(team);
        vesting.release();

        assertEq(token.balanceOf(team), TEAM_SHARE);
        assertEq(vesting.totalReleased(), TEAM_SHARE);

        vm.prank(team);
        vm.expectRevert("TokenVesting: nothing to release");
        vesting.release();
    }

    // ========== TEST 10: Delegation Change Updates Voting Power ==========
    function test_DelegationChange() public {
        vm.prank(airdrop);
        token.transfer(user1, 1000e18);
        vm.prank(user1);
        token.delegate(user1);

        assertEq(token.getVotes(user1), 1000e18);

        vm.prank(user1);
        token.delegate(user2);

        assertEq(token.getVotes(user1), 0);
        assertEq(token.getVotes(user2), 1000e18);
    }
}