// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import "@openzeppelin/contracts/interfaces/IERC4626.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

// --- Mocks alineados a Aave V3 real (el aToken custodia el subyacente) ---

contract ModeMockUSDC is ERC20 {
    constructor() ERC20("Mock USDC", "mUSDC") {
        _mint(msg.sender, 1_000_000 * 10 ** 18);
    }
}

contract ModeMockAToken is ERC20 {
    address public pool;
    IERC20 public underlying;

    constructor(IERC20 _underlying) ERC20("Mock aToken", "maUSDC") {
        underlying = _underlying;
    }

    function setPool(address _pool) external {
        pool = _pool;
    }

    function mint(address to, uint256 amount) external {
        require(msg.sender == pool, "solo el pool puede mintear");
        _mint(to, amount);
    }

    function burn(address from, uint256 amount) external {
        require(msg.sender == pool, "solo el pool puede quemar");
        _burn(from, amount);
    }

    function transferUnderlyingTo(address target, uint256 amount) external {
        require(msg.sender == pool, "solo el pool puede transferir");
        require(underlying.transfer(target, amount), "transferencia fallida");
    }

    function simulateBorrow(address borrower, uint256 amount) external {
        require(underlying.transfer(borrower, amount), "borrow simulado fallido");
    }
}

contract ModeMockAavePool {
    IERC20 public underlying;
    ModeMockAToken public aToken;

    constructor(IERC20 _underlying, ModeMockAToken _aToken) {
        underlying = _underlying;
        aToken = _aToken;
    }

    function supply(address, uint256 amount, address onBehalfOf, uint16) external {
        require(underlying.transferFrom(msg.sender, address(aToken), amount), "supply transfer fallido");
        aToken.mint(onBehalfOf, amount);
    }

    function withdraw(address, uint256 amount, address to) external returns (uint256) {
        aToken.burn(msg.sender, amount);
        aToken.transferUnderlyingTo(to, amount);
        return amount;
    }
}

interface IModeVault {
    function executeSignal(
        uint256 amountToSupply,
        uint256 amountToWithdraw,
        uint256 profitGenerated,
        uint256 nonce,
        uint256 deadline,
        bytes calldata signature
    ) external;
    function REBALANCE_COOLDOWN() external view returns (uint256);
    function MAX_AAVE_EXPOSURE_BPS() external view returns (uint256);
    function highWaterMarkPricePerShare() external view returns (uint256);
    function lastExecutionTime() external view returns (uint256);
    function setPerformanceFee(uint256 newFee) external;
    function setTreasury(address newTreasury) external;
    function setAIAgent(address newAIAgent) external;
    function performanceFee() external view returns (uint256);
    function treasury() external view returns (address);
    function aiAgent() external view returns (address);
    function availableLiquidity() external view returns (uint256);
    function owner() external view returns (address);
    function pendingOwner() external view returns (address);
    function transferOwnership(address newOwner) external;
    function acceptOwnership() external;
}

abstract contract ModeVaultTestBase is Test {
    ModeMockUSDC public asset;
    ModeMockAToken public aToken;
    ModeMockAavePool public aavePool;

    address public owner = address(1);
    uint256 public aiAgentPrivateKey = 0xA11CE;
    address public aiAgent;
    address public treasury = address(3);
    address public user = address(4);

    bytes32 constant SIGNAL_TYPEHASH = keccak256(
        "RebalanceSignal(uint256 amountToSupply,uint256 amountToWithdraw,uint256 profitGenerated,uint256 nonce,uint256 deadline)"
    );

    string constant COOLDOWN_MSG = "Cooldown activo: espera antes de rebalancear de nuevo";

    function _deployMocks() internal {
        aiAgent = vm.addr(aiAgentPrivateKey);

        vm.startPrank(owner);
        asset = new ModeMockUSDC();
        aToken = new ModeMockAToken(IERC20(address(asset)));
        aavePool = new ModeMockAavePool(IERC20(address(asset)), aToken);
        aToken.setPool(address(aavePool));
        vm.stopPrank();
    }

    function _fundUser() internal {
        vm.prank(owner);
        asset.transfer(user, 1_000 * 10 ** 18);
    }

    function _signWithKey(
        uint256 privateKey,
        address vaultAddr,
        uint256 amountToSupply,
        uint256 amountToWithdraw,
        uint256 profitGenerated,
        uint256 nonce,
        uint256 deadline
    ) internal view returns (bytes memory) {
        bytes32 structHash = keccak256(
            abi.encode(SIGNAL_TYPEHASH, amountToSupply, amountToWithdraw, profitGenerated, nonce, deadline)
        );
        bytes32 domainSeparator = keccak256(
            abi.encode(
                keccak256("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"),
                keccak256(bytes("ArbiAgentVault")),
                keccak256(bytes("1")),
                block.chainid,
                vaultAddr
            )
        );
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", domainSeparator, structHash));
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(privateKey, digest);
        return abi.encodePacked(r, s, v);
    }

    function _sign(
        address vaultAddr,
        uint256 amountToSupply,
        uint256 amountToWithdraw,
        uint256 profitGenerated,
        uint256 nonce,
        uint256 deadline
    ) internal view returns (bytes memory) {
        return _signWithKey(
            aiAgentPrivateKey, vaultAddr, amountToSupply, amountToWithdraw, profitGenerated, nonce, deadline
        );
    }

    function _deposit(address vaultAddr, uint256 amount) internal {
        vm.startPrank(user);
        asset.approve(vaultAddr, amount);
        IERC4626(vaultAddr).deposit(amount, user);
        vm.stopPrank();
    }

    function _checkCooldown(address vaultAddr, uint256 cooldown) internal {
        IModeVault v = IModeVault(vaultAddr);
        _deposit(vaultAddr, 500 * 10 ** 18);

        uint256 deadline1 = block.timestamp + 1 hours;
        bytes memory sig1 = _sign(vaultAddr, 100 * 10 ** 18, 0, 0, 1, deadline1);
        v.executeSignal(100 * 10 ** 18, 0, 0, 1, deadline1, sig1);
        assertEq(v.lastExecutionTime(), block.timestamp);

        uint256 deadline2 = block.timestamp + cooldown + 1 hours;
        bytes memory sig2 = _sign(vaultAddr, 50 * 10 ** 18, 0, 0, 2, deadline2);

        vm.expectRevert(bytes(COOLDOWN_MSG));
        v.executeSignal(50 * 10 ** 18, 0, 0, 2, deadline2, sig2);

        vm.warp(block.timestamp + cooldown - 1);
        vm.expectRevert(bytes(COOLDOWN_MSG));
        v.executeSignal(50 * 10 ** 18, 0, 0, 2, deadline2, sig2);

        vm.warp(block.timestamp + 1);
        v.executeSignal(50 * 10 ** 18, 0, 0, 2, deadline2, sig2);

        assertEq(aToken.balanceOf(vaultAddr), 150 * 10 ** 18);
        assertEq(v.lastExecutionTime(), block.timestamp);
    }

    function _checkWithdrawPullsFromAave(address vaultAddr) internal {
        _deposit(vaultAddr, 500 * 10 ** 18);

        uint256 maxSupply = (500 * 10 ** 18 * IModeVault(vaultAddr).MAX_AAVE_EXPOSURE_BPS()) / 10000;
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = _sign(vaultAddr, maxSupply, 0, 0, 1, deadline);
        IModeVault(vaultAddr).executeSignal(maxSupply, 0, 0, 1, deadline, sig);

        assertEq(asset.balanceOf(vaultAddr), 500 * 10 ** 18 - maxSupply);
        assertEq(aToken.balanceOf(vaultAddr), maxSupply);

        vm.prank(user);
        IERC4626(vaultAddr).withdraw(400 * 10 ** 18, user, user);

        assertEq(asset.balanceOf(user), 900 * 10 ** 18);
        assertEq(asset.balanceOf(vaultAddr), 0);
        assertEq(aToken.balanceOf(vaultAddr), 100 * 10 ** 18);
    }

    function _checkInvalidSigner(address vaultAddr) internal {
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory badSig = _signWithKey(0xBAD, vaultAddr, 100 * 10 ** 18, 0, 0, 1, deadline);

        vm.expectRevert("Firma invalida");
        IModeVault(vaultAddr).executeSignal(100 * 10 ** 18, 0, 0, 1, deadline, badSig);
    }

    function _checkReusedNonce(address vaultAddr) internal {
        _deposit(vaultAddr, 500 * 10 ** 18);

        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = _sign(vaultAddr, 100 * 10 ** 18, 0, 0, 1, deadline);
        IModeVault(vaultAddr).executeSignal(100 * 10 ** 18, 0, 0, 1, deadline, sig);

        vm.expectRevert("Nonce ya usado");
        IModeVault(vaultAddr).executeSignal(100 * 10 ** 18, 0, 0, 1, deadline, sig);
    }

    function _checkDepositAndMint(address vaultAddr) internal {
        _deposit(vaultAddr, 500 * 10 ** 18);

        // Con _decimalsOffset() = 3, los shares tienen 21 decimales (factor 1000)
        assertEq(IERC20Metadata(vaultAddr).decimals(), 21);
        assertEq(IERC20(vaultAddr).balanceOf(user), 500 * 10 ** 21);
        assertEq(IERC4626(vaultAddr).totalAssets(), 500 * 10 ** 18);
    }

    function _checkSupplyToAave(address vaultAddr) internal {
        _deposit(vaultAddr, 500 * 10 ** 18);

        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = _sign(vaultAddr, 300 * 10 ** 18, 0, 0, 1, deadline);
        IModeVault(vaultAddr).executeSignal(300 * 10 ** 18, 0, 0, 1, deadline, sig);

        assertEq(aToken.balanceOf(vaultAddr), 300 * 10 ** 18);
        assertEq(IERC4626(vaultAddr).totalAssets(), 500 * 10 ** 18);
    }

    function _checkNonOwnerSetPerformanceFee(address vaultAddr) internal {
        vm.prank(user);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user));
        IModeVault(vaultAddr).setPerformanceFee(500);
    }

    function _checkFeeAboveMax(address vaultAddr) internal {
        vm.prank(owner);
        vm.expectRevert("Comision supera el maximo");
        IModeVault(vaultAddr).setPerformanceFee(2001);
    }

    function _checkNonOwnerSetTreasury(address vaultAddr) internal {
        vm.prank(user);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user));
        IModeVault(vaultAddr).setTreasury(address(0x999));
    }

    function _checkNonOwnerSetAIAgent(address vaultAddr) internal {
        vm.prank(user);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user));
        IModeVault(vaultAddr).setAIAgent(address(0x999));
    }

    function _checkOwnerCanUpdateAdminSettings(address vaultAddr) internal {
        IModeVault v = IModeVault(vaultAddr);

        vm.startPrank(owner);
        v.setPerformanceFee(1500);
        v.setTreasury(address(0x999));
        v.setAIAgent(address(0x888));
        vm.stopPrank();

        assertEq(v.performanceFee(), 1500);
        assertEq(v.treasury(), address(0x999));
        assertEq(v.aiAgent(), address(0x888));
    }

    function _checkPerformanceFeeCollection(address vaultAddr) internal {
        _deposit(vaultAddr, 1000 * 10 ** 18);

        vm.prank(owner);
        asset.transfer(vaultAddr, 100 * 10 ** 18);

        uint256 expectedFeeShares = IERC4626(vaultAddr).convertToShares(10 * 10 ** 18);

        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = _sign(vaultAddr, 0, 0, 100 * 10 ** 18, 1, deadline);
        IModeVault(vaultAddr).executeSignal(0, 0, 100 * 10 ** 18, 1, deadline, sig);

        assertEq(IERC20(vaultAddr).balanceOf(treasury), expectedFeeShares);
        assertEq(IModeVault(vaultAddr).highWaterMarkPricePerShare(), 11 * 10 ** 17);
    }

    function _checkRevertOnReportedProfitExceedsRealYield(address vaultAddr) internal {
        _deposit(vaultAddr, 1000 * 10 ** 18);

        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = _sign(vaultAddr, 0, 0, 100 * 10 ** 18, 1, deadline);

        vm.expectRevert("Ganancia reportada excede rendimiento real");
        IModeVault(vaultAddr).executeSignal(0, 0, 100 * 10 ** 18, 1, deadline, sig);
    }

    function _checkRevertOnDoublePerformanceFeeWithoutNewYield(address vaultAddr) internal {
        _deposit(vaultAddr, 1000 * 10 ** 18);

        vm.prank(owner);
        asset.transfer(vaultAddr, 100 * 10 ** 18);

        uint256 deadline1 = block.timestamp + 1 hours;
        bytes memory sig1 = _sign(vaultAddr, 0, 0, 100 * 10 ** 18, 1, deadline1);
        IModeVault(vaultAddr).executeSignal(0, 0, 100 * 10 ** 18, 1, deadline1, sig1);

        vm.warp(block.timestamp + IModeVault(vaultAddr).REBALANCE_COOLDOWN());
        uint256 deadline2 = block.timestamp + 1 hours;
        bytes memory sig2 = _sign(vaultAddr, 0, 0, 1 * 10 ** 18, 2, deadline2);

        vm.expectRevert("Ganancia reportada excede rendimiento real");
        IModeVault(vaultAddr).executeSignal(0, 0, 1 * 10 ** 18, 2, deadline2, sig2);
    }

    function _checkRevertOnExceedingMaxAaveExposure(address vaultAddr) internal {
        _deposit(vaultAddr, 500 * 10 ** 18);

        uint256 maxSupply = (500 * 10 ** 18 * IModeVault(vaultAddr).MAX_AAVE_EXPOSURE_BPS()) / 10000;
        uint256 overLimit = maxSupply + 1 * 10 ** 18;
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = _sign(vaultAddr, overLimit, 0, 0, 1, deadline);

        vm.expectRevert("Excede exposicion maxima en Aave");
        IModeVault(vaultAddr).executeSignal(overLimit, 0, 0, 1, deadline, sig);
    }

    function _checkRevertOnSimultaneousSupplyAndWithdraw(address vaultAddr) internal {
        _deposit(vaultAddr, 500 * 10 ** 18);

        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = _sign(vaultAddr, 100 * 10 ** 18, 50 * 10 ** 18, 0, 1, deadline);

        vm.expectRevert("No puede suministrar y retirar a la vez");
        IModeVault(vaultAddr).executeSignal(100 * 10 ** 18, 50 * 10 ** 18, 0, 1, deadline, sig);
    }

    function _checkOwnable2StepRequiresAcceptance(address vaultAddr) internal {
        IModeVault v = IModeVault(vaultAddr);
        address newOwner = address(0xBEEF);

        vm.prank(owner);
        v.transferOwnership(newOwner);

        assertEq(v.owner(), owner);
        assertEq(v.pendingOwner(), newOwner);

        vm.prank(newOwner);
        v.acceptOwnership();

        assertEq(v.owner(), newOwner);
        assertEq(v.pendingOwner(), address(0));
    }

    function _checkMaxWithdrawAndMaxRedeemCapToAaveLiquidity(address vaultAddr) internal {
        _deposit(vaultAddr, 500 * 10 ** 18);

        uint256 maxSupply = (500 * 10 ** 18 * IModeVault(vaultAddr).MAX_AAVE_EXPOSURE_BPS()) / 10000;
        uint256 deadline = block.timestamp + 1 hours;
        bytes memory sig = _sign(vaultAddr, maxSupply, 0, 0, 1, deadline);
        IModeVault(vaultAddr).executeSignal(maxSupply, 0, 0, 1, deadline, sig);

        uint256 borrowed = maxSupply / 2;
        aToken.simulateBorrow(address(0xCAFE), borrowed);

        uint256 expectedAvail = 500 * 10 ** 18 - borrowed;
        assertEq(IModeVault(vaultAddr).availableLiquidity(), expectedAvail);
        assertEq(IERC4626(vaultAddr).maxWithdraw(user), expectedAvail);
        assertEq(IERC4626(vaultAddr).maxRedeem(user), IERC4626(vaultAddr).convertToShares(expectedAvail));

        vm.prank(user);
        vm.expectRevert();
        IERC4626(vaultAddr).withdraw(expectedAvail + 1 * 10 ** 18, user, user);
    }

    function _checkDecimalsOffsetMitigatesInflationAttack(address vaultAddr) internal {
        address attacker = address(0xBAD1);
        address victim = address(0x600D);

        vm.startPrank(owner);
        asset.transfer(attacker, 10_001 * 10 ** 18);
        asset.transfer(victim, 1_000 * 10 ** 18);
        vm.stopPrank();

        vm.startPrank(attacker);
        asset.approve(vaultAddr, 1);
        IERC4626(vaultAddr).deposit(1, attacker);
        asset.transfer(vaultAddr, 10_000 * 10 ** 18);
        vm.stopPrank();

        vm.startPrank(victim);
        asset.approve(vaultAddr, 1_000 * 10 ** 18);
        uint256 victimShares = IERC4626(vaultAddr).deposit(1_000 * 10 ** 18, victim);
        vm.stopPrank();

        assertGt(victimShares, 0);
        uint256 victimRedeemable = IERC4626(vaultAddr).previewRedeem(victimShares);
        uint256 attackerRedeemable = IERC4626(vaultAddr).previewRedeem(IERC20(vaultAddr).balanceOf(attacker));
        assertGe(victimRedeemable, 995 * 10 ** 18);
        assertLt(attackerRedeemable, 5_100 * 10 ** 18);
    }
}
