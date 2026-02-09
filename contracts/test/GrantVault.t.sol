// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/GrantVault.sol";

contract GrantVaultTest is Test {
    GrantVault gv;
    address funder;
    address alice = makeAddr("alice");

    function setUp() public {
        funder = address(this);
        gv = new GrantVault();
        vm.deal(funder, 100 ether);
    }

    function _descs() internal pure returns (string[] memory d) {
        d = new string[](3);
        d[0] = "Design"; d[1] = "Build"; d[2] = "Audit";
    }
    function _amounts() internal pure returns (uint256[] memory a) {
        a = new uint256[](3);
        a[0] = 1 ether; a[1] = 3 ether; a[2] = 1 ether;
    }

    function _createGrant() internal returns (uint256) {
        return gv.createGrant{value: 5 ether}(alice, _descs(), _amounts());
    }

    // ─── Create ──────────────────────────────────────────────────────
    function test_create() public {
        uint256 id = _createGrant();
        assertEq(id, 0);
        (address f, address r, uint256 total, uint256 paid, uint256 mc, bool cancelled) = gv.getGrant(0);
        assertEq(f, funder);
        assertEq(r, alice);
        assertEq(total, 5 ether);
        assertEq(paid, 0);
        assertEq(mc, 3);
        assertFalse(cancelled);
    }

    function test_create_zeroRecipient() public {
        vm.expectRevert("zero recipient");
        gv.createGrant{value: 1 ether}(address(0), _descs(), _amounts());
    }

    function test_create_noMilestones() public {
        vm.expectRevert("no milestones");
        gv.createGrant{value: 0}(alice, new string[](0), new uint256[](0));
    }

    function test_create_lengthMismatch() public {
        string[] memory d = new string[](2); d[0] = "a"; d[1] = "b";
        vm.expectRevert("length mismatch");
        gv.createGrant{value: 2 ether}(alice, d, _amounts());
    }

    function test_create_wrongFunding() public {
        vm.expectRevert("wrong funding");
        gv.createGrant{value: 1 ether}(alice, _descs(), _amounts());
    }

    function test_create_zeroAmount() public {
        uint256[] memory a = new uint256[](3);
        a[0] = 1 ether; a[1] = 0; a[2] = 1 ether;
        vm.expectRevert("zero amount");
        gv.createGrant{value: 2 ether}(alice, _descs(), a);
    }

    // ─── Complete ────────────────────────────────────────────────────
    function test_complete() public {
        _createGrant();
        gv.completeMilestone(0, 0);
        (, uint256 amount, bool completed,) = gv.getMilestone(0, 0);
        assertEq(amount, 1 ether);
        assertTrue(completed);
    }

    function test_complete_notFunder() public { _createGrant(); vm.prank(alice); vm.expectRevert("not funder"); gv.completeMilestone(0, 0); }
    function test_complete_alreadyCompleted() public { _createGrant(); gv.completeMilestone(0, 0); vm.expectRevert("already completed"); gv.completeMilestone(0, 0); }
    function test_complete_invalidMilestone() public { _createGrant(); vm.expectRevert("invalid milestone"); gv.completeMilestone(0, 99); }

    // ─── Claim ───────────────────────────────────────────────────────
    function test_claim() public {
        _createGrant();
        gv.completeMilestone(0, 0);
        uint256 bal = alice.balance;
        vm.prank(alice); gv.claimMilestone(0, 0);
        assertEq(alice.balance, bal + 1 ether);
    }

    function test_claim_notRecipient() public { _createGrant(); gv.completeMilestone(0, 0); vm.expectRevert("not recipient"); gv.claimMilestone(0, 0); }
    function test_claim_notCompleted() public { _createGrant(); vm.prank(alice); vm.expectRevert("not completed"); gv.claimMilestone(0, 0); }
    function test_claim_alreadyPaid() public {
        _createGrant(); gv.completeMilestone(0, 0);
        vm.prank(alice); gv.claimMilestone(0, 0);
        vm.prank(alice); vm.expectRevert("already paid"); gv.claimMilestone(0, 0);
    }

    // ─── Cancel ──────────────────────────────────────────────────────
    function test_cancel() public {
        _createGrant();
        gv.completeMilestone(0, 0);
        vm.prank(alice); gv.claimMilestone(0, 0); // 1 ETH paid
        uint256 bal = funder.balance;
        gv.cancelGrant(0);
        assertEq(funder.balance, bal + 4 ether); // 5 - 1 refunded
    }

    function test_cancel_notFunder() public { _createGrant(); vm.prank(alice); vm.expectRevert("not funder"); gv.cancelGrant(0); }
    function test_cancel_alreadyCancelled() public { _createGrant(); gv.cancelGrant(0); vm.expectRevert("already cancelled"); gv.cancelGrant(0); }

    function test_cancel_blocks_complete() public {
        _createGrant(); gv.cancelGrant(0);
        vm.expectRevert("grant cancelled"); gv.completeMilestone(0, 0);
    }

    function test_cancel_blocks_claim() public {
        _createGrant(); gv.completeMilestone(0, 0); gv.cancelGrant(0);
        vm.prank(alice); vm.expectRevert("grant cancelled"); gv.claimMilestone(0, 0);
    }

    // ─── Views ───────────────────────────────────────────────────────
    function test_getMilestone() public {
        _createGrant();
        (string memory desc, uint256 amount,,) = gv.getMilestone(0, 1);
        assertEq(desc, "Build");
        assertEq(amount, 3 ether);
    }

    receive() external payable {}
}
