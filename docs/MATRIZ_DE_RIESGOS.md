# Matriz de Riesgos Consolidada — Etapa 1 (ArbiAgent Vault)

Fecha: 2026-12-22
Rama: `audit/etapa-1-estabilizacion`
Validación: **61/61 tests Foundry en verde** (Solc 0.8.24) · **Slither sin hallazgos reales** · **`tsc --noEmit` limpio**

| ID | Capa | Hallazgo | Severidad | Estado | Mitigación Aplicada |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **C-01** | Contratos | Cobro de performance fee sin rendimiento real / doble cobro | Crítica | Cerrado | High-Water Mark on-chain (`highWaterMarkPricePerShare`) en `ArbiAgentBaseVault.sol`. |
| **C-02** | Contratos | Exposición sin tope en Aave V3 y `supply + withdraw` simultáneos | Alta | Cerrado | `MAX_AAVE_EXPOSURE_BPS` por perfil (`60%` / `80%` / `95%`) + guarda mutua en `executeSignal`. |
| **C-03** | Contratos | Recursión infinita `maxWithdraw()` ↔ `maxRedeem()` | Alta | Cerrado | Cálculo directo con `availableLiquidity()` y `_convertToAssets`/`_convertToShares`. |
| **C-04** | Contratos | Riesgo de *inflation attack* ERC-4626 | Media | Cerrado | `_decimalsOffset() = 3` (virtual shares) validado en los 3 perfiles. |
| **C-05** | Contratos | Transferencia de ownership en 1 paso y aprobación insegura | Media | Cerrado | `Ownable2Step` + `SafeERC20.forceApprove` + `pragma solidity 0.8.24;`. |
| **C-06** | Slither | `reentrancy-balance`, `incorrect-equality`, `timestamp` | Baja | Aceptado | 2 falsos positivos (`nonReentrant` + guarda `supply == 0`) y 1 riesgo aceptado (cooldowns en horas). |
| **B-01** | Bridge / TS | `stellarBridgeService.ts` usaba endpoint Iris legacy (`pending_mock`) | Alta | Cerrado | `pollCircleAttestation` unificado a `fetchCctpAttestation` (Iris v2, `36 × 5 s`). |
| **B-02** | Bridge / TS | `while (status === 'NOT_FOUND')` infinito en servicios Stellar | Alta | Cerrado | Límite de `30` intentos (`× 2 s`) con error explícito por timeout. |
| **B-03** | Bridge / TS | Conversión `parseFloat` → `BigInt` en montos USDC (`1e7`) | Media | Cerrado | Parsing decimal exacto con validación `^\d+(\.\d{1,7})?$` y monto `> 0`. |
| **B-04** | Bridge / TS | `claimUsdcOnArbitrum` sin validación de red ni rechazo de attestation vacía | Media | Cerrado | Verificación de `chainId` de Arbitrum y rechazo si `attestation` falta o es `"0x"`. |

## Atribución de Shares

Confirmado en `client/src/services/web3Service.ts`:
- `deposit()` acredita shares al signer real (`vaultContract.deposit(parsedAmount, await signer.getAddress(), txOverrides)`).
- `withdraw()` envía los fondos a `(userAddress, userAddress)`.
