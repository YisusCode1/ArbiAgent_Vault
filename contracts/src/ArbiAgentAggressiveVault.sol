// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./ArbiAgentBaseVault.sol";

/// @title ArbiAgentAggressiveVault (Modo AGRESIVO: cooldown 2h, exposicion maxima Aave 95%)
contract ArbiAgentAggressiveVault is ArbiAgentBaseVault {
    constructor(
        IERC20 assetToken,
        address _aiAgent,
        address _treasury,
        address _aavePool,
        address _aToken
    )
        ArbiAgentBaseVault(
            assetToken,
            "ArbiAgent Aggressive Vault Share",
            "aAAgg",
            _aiAgent,
            _treasury,
            _aavePool,
            _aToken,
            2 hours,
            9500
        )
    {}
}
