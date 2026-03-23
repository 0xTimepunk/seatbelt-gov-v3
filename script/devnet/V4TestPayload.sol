// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

interface IOwnable2Step {
    function acceptOwnership() external;
}

interface IPositionManagerBase {
    function registerSpoke(address spoke, bool registered) external;
}

/// @title V4TestPayload
contract V4TestPayload {
    address public immutable GATEWAY;

    constructor(address gateway) {
        GATEWAY = gateway;
    }

    function execute() external {
        IOwnable2Step(GATEWAY).acceptOwnership();
        IPositionManagerBase(GATEWAY).registerSpoke(address(uint160(123)), true);
    }
}
