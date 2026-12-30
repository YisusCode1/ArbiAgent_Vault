// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import "@openzeppelin/contracts/token/ERC20/extensions/ERC4626.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable2Step.sol";
import "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/math/Math.sol";

/// @notice Interfaz minima del Pool de Aave V3
interface IAavePool {
    function supply(address asset, uint256 amount, address onBehalfOf, uint16 referralCode) external;
    function withdraw(address asset, uint256 amount, address to) external returns (uint256);
}

/**
 * @title ArbiAgentBaseVault
 * @notice Contrato base ERC-4626 para los 3 perfiles de riesgo de ArbiAgent.
 *         Aplica on-chain:
 *         - Verificacion EIP-712 del agente IA + anti-replay por nonce
 *         - Cooldown inmutable por perfil (REBALANCE_COOLDOWN)
 *         - Limite maximo de exposicion a Aave por perfil (MAX_AAVE_EXPOSURE_BPS)
 *         - High-Water Mark on-chain para impedir cobro de comisiones sin rendimiento real
 *         - Proteccion contra inflation attack (_decimalsOffset) y Ownable2Step
 *         - maxWithdraw/maxRedeem acotados a la liquidez real disponible en caja + Aave V3
 */
abstract contract ArbiAgentBaseVault is ERC4626, Ownable2Step, EIP712, ReentrancyGuard {
    using ECDSA for bytes32;
    using SafeERC20 for IERC20;

    // --- Direcciones clave ---
    address public aiAgent;
    address public treasury;
    IAavePool public immutable aavePool;
    address public immutable aToken;

    // --- Comisiones y High-Water Mark ---
    uint256 public performanceFee = 1000; // 10% (base 10000)
    uint256 public constant MAX_BPS = 10000;
    uint256 public constant PRICE_SCALE = 1e18;
    uint256 public highWaterMarkPricePerShare;

    // --- Anti-replay ---
    mapping(uint256 => bool) public usedNonces;

    // --- Parametros inmutables por perfil de riesgo ---
    uint256 public immutable REBALANCE_COOLDOWN;
    uint256 public immutable MAX_AAVE_EXPOSURE_BPS;
    uint256 public lastExecutionTime;

    bytes32 private constant SIGNAL_TYPEHASH =
        keccak256("RebalanceSignal(uint256 amountToSupply,uint256 amountToWithdraw,uint256 profitGenerated,uint256 nonce,uint256 deadline)");

    event SignalExecuted(uint256 amountToSupply, uint256 amountToWithdraw, uint256 profitGenerated, uint256 nonce);
    event FeeCollected(address indexed treasury, uint256 amount);
    event HighWaterMarkUpdated(uint256 newHighWaterMark);
    event AIAgentUpdated(address indexed newAIAgent);
    event TreasuryUpdated(address indexed newTreasury);
    event PerformanceFeeUpdated(uint256 newFee);

    constructor(
        IERC20 assetToken,
        string memory shareName,
        string memory shareSymbol,
        address _aiAgent,
        address _treasury,
        address _aavePool,
        address _aToken,
        uint256 _rebalanceCooldown,
        uint256 _maxAaveExposureBps
    )
        ERC20(shareName, shareSymbol)
        ERC4626(assetToken)
        Ownable(msg.sender)
        EIP712("ArbiAgentVault", "1")
    {
        require(_aiAgent != address(0), "Agente IA invalido");
        require(_treasury != address(0), "Tesoreria invalida");
        require(_aavePool != address(0), "Pool Aave invalido");
        require(_aToken != address(0), "aToken invalido");
        require(_maxAaveExposureBps > 0 && _maxAaveExposureBps <= MAX_BPS, "Exposicion maxima invalida");

        aiAgent = _aiAgent;
        treasury = _treasury;
        aavePool = IAavePool(_aavePool);
        aToken = _aToken;
        REBALANCE_COOLDOWN = _rebalanceCooldown;
        MAX_AAVE_EXPOSURE_BPS = _maxAaveExposureBps;
        highWaterMarkPricePerShare = PRICE_SCALE;

        IERC20(address(assetToken)).forceApprove(_aavePool, type(uint256).max);
    }

    function executeSignal(
        uint256 amountToSupply,
        uint256 amountToWithdraw,
        uint256 profitGenerated,
        uint256 nonce,
        uint256 deadline,
        bytes calldata signature
    ) external nonReentrant {
        require(block.timestamp <= deadline, "Senal expirada");
        require(!usedNonces[nonce], "Nonce ya usado");
        require(
            lastExecutionTime == 0 || block.timestamp >= lastExecutionTime + REBALANCE_COOLDOWN,
            "Cooldown activo: espera antes de rebalancear de nuevo"
        );
        require(!(amountToSupply > 0 && amountToWithdraw > 0), "No puede suministrar y retirar a la vez");

        bytes32 structHash = keccak256(
            abi.encode(SIGNAL_TYPEHASH, amountToSupply, amountToWithdraw, profitGenerated, nonce, deadline)
        );
        bytes32 digest = _hashTypedDataV4(structHash);
        address signer = digest.recover(signature);
        require(signer == aiAgent, "Firma invalida");

        usedNonces[nonce] = true;
        lastExecutionTime = block.timestamp;

        if (profitGenerated > 0) {
            _collectPerformanceFee(profitGenerated);
        }

        if (amountToSupply > 0) {
            uint256 vaultTotalAssets = totalAssets();
            uint256 currentDeployed = IERC20(aToken).balanceOf(address(this));
            uint256 newDeployed = currentDeployed + amountToSupply;
            require(
                newDeployed * MAX_BPS <= vaultTotalAssets * MAX_AAVE_EXPOSURE_BPS,
                "Excede exposicion maxima en Aave"
            );
        }

        emit SignalExecuted(amountToSupply, amountToWithdraw, profitGenerated, nonce);

        if (amountToSupply > 0) {
            aavePool.supply(asset(), amountToSupply, address(this), 0);
        }

        if (amountToWithdraw > 0) {
            uint256 withdrawn = aavePool.withdraw(asset(), amountToWithdraw, address(this));
            require(withdrawn >= amountToWithdraw, "Retiro de Aave incompleto");
        }
    }

    /// @notice Offset virtual de 3 decimales para mitigar ERC-4626 inflation attack
    function _decimalsOffset() internal pure override returns (uint8) {
        return 3;
    }

    /// @notice Precio actual por share escalado a PRICE_SCALE (compatible con _decimalsOffset)
    function currentPricePerShare() public view returns (uint256) {
        uint256 supply = totalSupply();
        if (supply == 0) {
            return PRICE_SCALE;
        }
        return Math.mulDiv(totalAssets(), PRICE_SCALE * (10 ** _decimalsOffset()), supply);
    }

    /// @notice Ganancia real acumulada por encima del High-Water Mark (en unidades del activo base)
    function realizedProfitAboveHWM() public view returns (uint256) {
        uint256 currentPrice = currentPricePerShare();
        if (currentPrice <= highWaterMarkPricePerShare) {
            return 0;
        }
        return Math.mulDiv(
            currentPrice - highWaterMarkPricePerShare,
            totalSupply(),
            PRICE_SCALE * (10 ** _decimalsOffset())
        );
    }

    function _collectPerformanceFee(uint256 reportedProfit) internal {
        uint256 currentPrice = currentPricePerShare();
        uint256 maxRealProfit = realizedProfitAboveHWM();
        require(reportedProfit <= maxRealProfit, "Ganancia reportada excede rendimiento real");

        if (performanceFee > 0) {
            uint256 feeAmount = (reportedProfit * performanceFee) / MAX_BPS;
            if (feeAmount > 0) {
                _mint(treasury, convertToShares(feeAmount));
                emit FeeCollected(treasury, feeAmount);
            }
        }

        highWaterMarkPricePerShare = currentPrice;
        emit HighWaterMarkUpdated(currentPrice);
    }

    // --- Configuracion Admin ---

    function setPerformanceFee(uint256 _newFee) external onlyOwner {
        require(_newFee <= 2000, "Comision supera el maximo");
        performanceFee = _newFee;
        emit PerformanceFeeUpdated(_newFee);
    }

    function setTreasury(address _newTreasury) external onlyOwner {
        require(_newTreasury != address(0), "Direccion invalida");
        treasury = _newTreasury;
        emit TreasuryUpdated(_newTreasury);
    }

    function setAIAgent(address _newAIAgent) external onlyOwner {
        require(_newAIAgent != address(0), "Direccion invalida");
        aiAgent = _newAIAgent;
        emit AIAgentUpdated(_newAIAgent);
    }

    // --- Contabilidad y Liquidez ERC-4626 ---

    function totalAssets() public view override returns (uint256) {
        uint256 liquid = IERC20(asset()).balanceOf(address(this));
        uint256 deployed = IERC20(aToken).balanceOf(address(this));
        return liquid + deployed;
    }

    /// @notice Liquidez realmente disponible para retiros inmediatos (caja del vault + liquidez en Aave V3)
    function availableLiquidity() public view returns (uint256) {
        uint256 liquid = IERC20(asset()).balanceOf(address(this));
        uint256 deployed = IERC20(aToken).balanceOf(address(this));
        uint256 aavePoolLiquidity = IERC20(asset()).balanceOf(aToken);
        uint256 withdrawableFromAave = Math.min(deployed, aavePoolLiquidity);
        return liquid + withdrawableFromAave;
    }

    function maxWithdraw(address shareOwner) public view override returns (uint256) {
        uint256 ownerAssets = _convertToAssets(balanceOf(shareOwner), Math.Rounding.Floor);
        return Math.min(ownerAssets, availableLiquidity());
    }

    function maxRedeem(address shareOwner) public view override returns (uint256) {
        uint256 ownerShares = balanceOf(shareOwner);
        uint256 liquidShares = _convertToShares(availableLiquidity(), Math.Rounding.Floor);
        return Math.min(ownerShares, liquidShares);
    }

    function _withdraw(
        address caller,
        address receiver,
        address shareOwner,
        uint256 assets,
        uint256 shares
    ) internal override nonReentrant {
        uint256 liquid = IERC20(asset()).balanceOf(address(this));

        if (liquid < assets) {
            uint256 shortfall = assets - liquid;
            uint256 withdrawnFromAave = aavePool.withdraw(asset(), shortfall, address(this));
            require(withdrawnFromAave >= shortfall, "Retiro de Aave incompleto");
        }

        super._withdraw(caller, receiver, shareOwner, assets, shares);
    }
}
