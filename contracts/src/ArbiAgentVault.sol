// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./ArbiAgentBaseVault.sol";

/// @title ArbiAgentVault (Modo MODERADO: cooldown 8h, exposicion maxima Aave 80%)
contract ArbiAgentVault is ArbiAgentBaseVault {
    constructor(
        IERC20 assetToken,
        address _aiAgent,
        address _treasury,
        address _aavePool,
        address _aToken
    )
        ArbiAgentBaseVault(
            assetToken,
            "ArbiAgent Vault Share",
            "aAVault",
            _aiAgent,
            _treasury,
            _aavePool,
            _aToken,
            8 hours,
            8000
        )
    {}
}
