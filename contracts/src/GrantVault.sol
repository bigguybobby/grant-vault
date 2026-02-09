// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title GrantVault — Milestone-based grant payouts
contract GrantVault {
    struct Milestone {
        string description;
        uint256 amount;
        bool completed;
        bool paid;
    }

    struct Grant {
        address funder;
        address recipient;
        uint256 totalFunding;
        uint256 totalPaid;
        uint256 milestoneCount;
        bool cancelled;
    }

    uint256 public grantCount;
    mapping(uint256 => Grant) public grants;
    mapping(uint256 => mapping(uint256 => Milestone)) public milestones;

    event GrantCreated(uint256 indexed id, address indexed funder, address indexed recipient, uint256 total);
    event MilestoneCompleted(uint256 indexed grantId, uint256 indexed milestoneId);
    event MilestonePaid(uint256 indexed grantId, uint256 indexed milestoneId, uint256 amount);
    event GrantCancelled(uint256 indexed id, uint256 refunded);

    function createGrant(address _recipient, string[] calldata _descriptions, uint256[] calldata _amounts) external payable returns (uint256 id) {
        require(_recipient != address(0), "zero recipient");
        require(_descriptions.length > 0, "no milestones");
        require(_descriptions.length == _amounts.length, "length mismatch");

        uint256 total;
        for (uint256 i; i < _amounts.length; i++) {
            require(_amounts[i] > 0, "zero amount");
            total += _amounts[i];
        }
        require(msg.value == total, "wrong funding");

        id = grantCount++;
        grants[id] = Grant(msg.sender, _recipient, total, 0, _descriptions.length, false);

        for (uint256 i; i < _descriptions.length; i++) {
            milestones[id][i] = Milestone(_descriptions[i], _amounts[i], false, false);
        }
        emit GrantCreated(id, msg.sender, _recipient, total);
    }

    function completeMilestone(uint256 _grantId, uint256 _milestoneId) external {
        Grant storage g = grants[_grantId];
        require(!g.cancelled, "grant cancelled");
        require(msg.sender == g.funder, "not funder");
        require(_milestoneId < g.milestoneCount, "invalid milestone");

        Milestone storage m = milestones[_grantId][_milestoneId];
        require(!m.completed, "already completed");
        m.completed = true;
        emit MilestoneCompleted(_grantId, _milestoneId);
    }

    function claimMilestone(uint256 _grantId, uint256 _milestoneId) external {
        Grant storage g = grants[_grantId];
        require(!g.cancelled, "grant cancelled");
        require(msg.sender == g.recipient, "not recipient");
        require(_milestoneId < g.milestoneCount, "invalid milestone");

        Milestone storage m = milestones[_grantId][_milestoneId];
        require(m.completed, "not completed");
        require(!m.paid, "already paid");

        m.paid = true;
        g.totalPaid += m.amount;

        (bool ok,) = g.recipient.call{value: m.amount}("");
        require(ok, "transfer failed");
        emit MilestonePaid(_grantId, _milestoneId, m.amount);
    }

    function cancelGrant(uint256 _grantId) external {
        Grant storage g = grants[_grantId];
        require(msg.sender == g.funder, "not funder");
        require(!g.cancelled, "already cancelled");

        g.cancelled = true;
        uint256 refund = g.totalFunding - g.totalPaid;

        if (refund > 0) {
            (bool ok,) = g.funder.call{value: refund}("");
            require(ok, "refund failed");
        }
        emit GrantCancelled(_grantId, refund);
    }

    function getGrant(uint256 _id) external view returns (
        address funder, address recipient, uint256 totalFunding, uint256 totalPaid, uint256 milestoneCount_, bool cancelled
    ) {
        Grant storage g = grants[_id];
        return (g.funder, g.recipient, g.totalFunding, g.totalPaid, g.milestoneCount, g.cancelled);
    }

    function getMilestone(uint256 _grantId, uint256 _milestoneId) external view returns (
        string memory description, uint256 amount, bool completed, bool paid
    ) {
        Milestone storage m = milestones[_grantId][_milestoneId];
        return (m.description, m.amount, m.completed, m.paid);
    }
}
