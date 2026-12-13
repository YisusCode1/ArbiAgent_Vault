// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./ArbiAgentBaseVault.sol";

/// @title ArbiAgentConservativeVault (Modo CONSERVADOR: cooldown 24h, exposicion maxima Aave 60%)
contract ArbiAgentConservativeVault is ArbiAgentBaseVault {
    constructor(
        IERC20 assetToken,
        address _aiAgent,
        address _treasury,
        address _aavePool,
        address _aToken
    )
        ArbiAgentBaseVault(
            assetToken,
            "ArbiAgent Conservative Vault Share",
            "aACons",
            _aiAgent,
            _treasury,
            _aavePool,
            _aToken,
            24 hours,
            6000
        )
    {}
}
