🌐 [English](README.md) | **Español**

# ArbiAgent — Vaults DeFi impulsados por IA en Arbitrum

> Tres vaults ERC-4626 independientes en Arbitrum (Conservador, Moderado,
> Agresivo) que combinan rendimiento DeFi real (Aave V3) con decisiones
> de rebalanceo guiadas por IA verificadas on-chain mediante firmas
> criptográficas (EIP-712), ahora integrados con **Vault Stellar Bridge**
> para el ingreso nativo de USDC desde Stellar mediante **Circle CCTP V2**.

Originalmente construido para la **EthLima Hackathon 2026** (categoría
**AI - Blockchain**) y expandido con un grant **Stellar Instaward** para
conectar la liquidez ociosa de USDC en Stellar (LatAm) directamente con
el ecosistema DeFi de Arbitrum.

## Demo en Vivo

* **Frontend**: https://arbi-agent-vault.vercel.app
* **Backend / API**: https://arbiagent-vault-ziq4.onrender.com
* **Repositorio del Puente Soroban**: https://github.com/YisusCode1/stellar-yield-bridge

⚠️ El backend corre en un plan gratuito que entra en reposo tras un
periodo de inactividad — la primera petición después de estar inactivo
puede tardar hasta 50 segundos mientras el servicio despierta.

## El Problema

Gestionar rendimiento DeFi manualmente implica monitorear tasas de forma
constante, mover fondos entre protocolos y reaccionar a cambios del
mercado — algo poco práctico para la mayoría de los usuarios. Además,
millones de usuarios retail y en Latinoamérica mantienen USDC nativo
ocioso en redes de pagos como Stellar, enfrentando alta fricción
(múltiples wallets, riesgos de tokens *wrapped* en puentes tradicionales
y necesidad de tener ETH para gas) para acceder a rendimiento DeFi
maduro en Arbitrum.

## Público Objetivo

Usuarios que ya tienen stablecoins ociosas (en Arbitrum o Stellar) y
quieren que generen rendimiento sin convertirse en gestores DeFi activos
revisando tasas y protocolos todos los días — buscan una experiencia de
"depositar y confiar", con la capacidad de verificar on-chain en
cualquier momento que el sistema actúa exactamente como promete.

## La Solución

Un conjunto de vaults no custodiales, uno por perfil de riesgo, junto con
un puente nativo de entrada de liquidez entre cadenas:

1. El usuario elige un modo de riesgo y deposita USDC nativo en el vault
   correspondiente (directamente en Arbitrum, o transferido de forma
   nativa 1:1 desde Stellar vía **Circle CCTP V2**) para recibir
   participaciones (*shares*) bajo el estándar ERC-4626.
2. Un **agente de IA** analiza datos del mercado y decide cómo asignar
   el capital de ese vault, dentro de los límites de su perfil de riesgo.
3. Esa decisión se **firma criptográficamente** off-chain (EIP-712) y
   solo se ejecuta on-chain si la firma es válida — el contrato nunca
   confía ciegamente en quién envía la transacción, sino en quién la
   firmó.
4. Los fondos se despliegan en **Aave V3** (Arbitrum) para generar
   rendimiento real.
5. El usuario puede retirar en cualquier momento; el vault recupera
   liquidez automáticamente si los fondos están desplegados.

## Modos de Riesgo y Vaults

Cada modo de riesgo es su propio contrato inteligente, con su propio pool
de fondos, sus propias *shares*, su propio cooldown de rebalanceo y sus
propios límites de exposición. Los fondos **no se comparten entre modos**:
depositar en Moderado no coloca dinero en Conservador ni en Agresivo.

| Modo | Cooldown de rebalanceo | Contrato (Arbitrum Sepolia) |
| --- | --- | --- |
| Conservador | 24 horas | [`0xc4e031259cA7d2390408F10608fAE03982a47F39`](https://sepolia.arbiscan.io/address/0xc4e031259cA7d2390408F10608fAE03982a47F39) |
| Moderado | 8 horas | [`0x6Ab1F75e863730de07b68fF87B67717d36cA0Df8`](https://sepolia.arbiscan.io/address/0x6Ab1F75e863730de07b68fF87B67717d36cA0Df8) |
| Agresivo | 2 horas | [`0x1D48956912c301C0Da67A10F3bC47BB2c8dEad0d`](https://sepolia.arbiscan.io/address/0x1D48956912c301C0Da67A10F3bC47BB2c8dEad0d) |

Mover una posición de un modo a otro implica retirar de un vault y
depositar en el otro (dos transacciones separadas, más la aprobación de
USDC). Nada impide que un usuario mantenga posiciones en varios modos al
mismo tiempo.

Dentro de un vault, la IA rebalancea el **vault completo**, no a cada
usuario por separado. Un rebalanceo solo mueve fondos entre "USDC
líquido" y "depositado en Aave" dentro del contrato: nunca toca las
*shares* de nadie, y un retiro únicamente quema las *shares* de la wallet
que lo solicita.

## Ingreso de Liquidez Cross-Chain (Vault Stellar Bridge)

Para traer nueva liquidez en stablecoins al ecosistema DeFi de Arbitrum
sin tokens *wrapped* ni pools de custodia vulnerables, ArbiAgent integra
[**Vault Stellar Bridge**](https://github.com/YisusCode1/stellar-yield-bridge)
impulsado por **Circle CCTP V2** (*Burn-and-Mint*):

1. **Quema en Stellar (Soroban):** El usuario aprueba USDC nativo y
   llama a `deposit_for_burn` en nuestro contrato gateway en Soroban,
   que invoca al contrato `TokenMessengerMinter` de Circle en Stellar
   Testnet.
2. **Atestación (Circle Iris API V2):** El frontend consulta la API
   Iris V2 de Circle para obtener la firma criptográfica de la quema.
3. **Acuñación nativa en Arbitrum:** `MessageTransmitterV2`
   (`0xE737e5cEBEEBa77EFE34D4aa090756590b1CE275`) acuña exactamente 1:1
   USDC nativo en Arbitrum Sepolia (~13 segundos de punta a punta).
4. **Depósito al Vault:** El USDC recién acuñado se deposita en el vault
   ERC-4626 de ArbiAgent elegido para comenzar a generar rendimiento en
   Aave V3.

## Arquitectura

```text
┌─────────────────────┐   Circle CCTP V2 (Burn → Iris V2 → Mint ~13s)
│  Stellar Testnet    │ ──────────────────────────────────────────────┐
│  (Soroban Gateway)  │                                               ▼
└─────────────────────┘                                    ┌──────────────────────┐
                                                           │  Vault del modo      │
┌─────────────┐      Firma EIP-712                         │  elegido (ERC-4626)  │
│ Agente IA   │ ──────────────────────────────────────────▶│  (Arbitrum Sepolia)  │
│  (Python)   │      (domain = ese vault)                  └──────────┬───────────┘
└─────────────┘                                                       │ supply/withdraw
      ▲                                                               ▼
      │ datos de mercado (de ese vault)                    ┌──────────────────┐
┌─────────────┐                                            │   Aave V3 Pool   │
│ API/Server  │                                            │   (Arbitrum)     │
│  (FastAPI)  │                                            └──────────────────┘
└─────────────┘
      ▲
      │ REST (protegido por API key interna)
┌─────────────┐
│  Frontend   │  un modo global → un vault (+ MetaMask Stellar Snap)
│  (React)    │
└─────────────┘
```

Diagrama detallado (Mermaid, interactivo en GitHub): [`docs/ARQUITECTURA.md`](docs/ARQUITECTURA.md)

**Por qué firmas en lugar de solo un rol con permisos:** cualquiera puede
enviar la transacción de ejecución, pero el contrato solo la procesa si
la firma coincide con la llave privada del agente de IA — esto permite
verificar criptográficamente on-chain que la señal provino realmente de
la IA y no fue alterada ni falsificada.

**Una firma por vault:** el dominio EIP-712 incluye la dirección del
vault destino (`verifyingContract`), por lo que una señal firmada para un
modo no puede reutilizarse en otro. La misma dirección del agente de IA
está autorizada (`aiAgent`) en los tres contratos. El backend decide para
qué vault firmar según el modo solicitado y rechaza cualquier
`vault_address` que no corresponda a ese modo.

## Estructura del Repositorio

```text
ArbiAgent/
├── client/            # Frontend (React + Vite + TypeScript + CCTP V2 & Stellar Snap)
├── contracts/         # Contratos inteligentes (Foundry)
│   ├── src/           # ArbiAgentVault.sol (Moderado),
│   │                  # ArbiAgentConservativeVault.sol,
│   │                  # ArbiAgentAggressiveVault.sol
│   ├── script/        # Un script de despliegue por vault
│   └── test/          # Tests en Foundry (por vault + aislamiento de modos)
├── server/            # Backend / Agente de IA (Python)
├── docs/              # Documentación de integración entre equipos
│   ├── ARQUITECTURA.md
│   ├── INTEGRACION_IA.md
│   ├── INTEGRACION_FRONTEND.md
│   └── SLITHER_REPORT.txt
└── compose.yml        # Orquestación de servicios con Docker
```

## Stack Tecnológico

| Capa | Tecnología |
| --- | --- |
| Contratos Inteligentes (EVM) | Solidity ^0.8.20, Foundry, OpenZeppelin (ERC-4626, EIP-712) |
| Puente Cross-Chain | Circle CCTP V2 (Iris API V2, `MessageTransmitterV2`), Soroban (Stellar) |
| Redes | Arbitrum Sepolia y Stellar Testnet (Pre-mainnet) |
| Protocolo DeFi Integrado | Aave V3 |
| Backend / Agente de IA | Python, FastAPI, Gemini |
| Frontend | React, TypeScript, Vite |
| Wallets | Wagmi, RainbowKit, MetaMask Stellar Snap |
| Infraestructura | Docker Compose, Vercel (frontend), Render (backend) |

## Cómo Ejecutar el Proyecto

### Contratos Inteligentes

```bash
cd contracts
forge install       # instala dependencias (OpenZeppelin, forge-std)
forge build
forge test -vv
```

### Backend / Servidor

```bash
cd server
pip install -r requirements.txt
uvicorn app.main:app --reload
```

Variables requeridas en `server/.env` (ver `server/.env.example`):

| Variable | Propósito |
| --- | --- |
| `AI_AGENT_ADDRESS` / `AI_AGENT_PRIVATE_KEY` | Agente que firma las señales (debe ser el `aiAgent` de los tres vaults) |
| `VAULT_CONTRACT_ADDRESS` | Vault Moderado |
| `VAULT_ADDRESS_CONSERVADOR` | Vault Conservador |
| `VAULT_ADDRESS_AGRESIVO` | Vault Agresivo |
| `INTERNAL_API_KEY` | Clave esperada en el header `X-API-Key` de `/api/v1/rebalance` |
| `GEMINI_API_KEYS` | Pool de llaves de Gemini (separadas por comas) |

Si el vault del modo solicitado no está configurado, `/api/v1/rebalance`
responde `503`; si la petición incluye un `vault_address` que no coincide
con el modo, responde `400`. El resto de los endpoints son públicos (solo
lectura).

### Frontend

```bash
cd client
npm install
npm run dev
```

### Todo junto con Docker

```bash
docker compose up
```

## Contratos Desplegados

| Componente / Modo | Red | Dirección |
| --- | --- | --- |
| Vault Moderado | Arbitrum Sepolia | [`0x6Ab1F75e863730de07b68fF87B67717d36cA0Df8`](https://sepolia.arbiscan.io/address/0x6Ab1F75e863730de07b68fF87B67717d36cA0Df8) |
| Vault Conservador | Arbitrum Sepolia | [`0xc4e031259cA7d2390408F10608fAE03982a47F39`](https://sepolia.arbiscan.io/address/0xc4e031259cA7d2390408F10608fAE03982a47F39) |
| Vault Agresivo | Arbitrum Sepolia | [`0x1D48956912c301C0Da67A10F3bC47BB2c8dEad0d`](https://sepolia.arbiscan.io/address/0x1D48956912c301C0Da67A10F3bC47BB2c8dEad0d) |
| Circle `MessageTransmitterV2` | Arbitrum Sepolia | [`0xE737e5cEBEEBa77EFE34D4aa090756590b1CE275`](https://sepolia.arbiscan.io/address/0xE737e5cEBEEBa77EFE34D4aa090756590b1CE275) |
| USDC Nativo | Arbitrum Sepolia | [`0x75faf114eafb1BDbe2F0316DF893fd58CE46AA4d`](https://sepolia.arbiscan.io/token/0x75faf114eafb1BDbe2F0316DF893fd58CE46AA4d) |

Transacción de despliegue del Vault Moderado: [`0x70fa62c8...df833802`](https://sepolia.arbiscan.io/tx/0x70fa62c8ca687b0c181447f0e807e0aa7e22a66e59e6268323eab5a0df833802)

El Vault Moderado es la versión desplegada para la entrega de la
hackathon, incluyendo el cooldown de rebalanceo on-chain y las
correcciones identificadas por el análisis estático (ver [Seguridad y
Pruebas](#seguridad-y-pruebas)). Los vaults Conservador y Agresivo se
desplegaron posteriormente con la misma lógica y sus propios parámetros
de cooldown y exposición.

## Seguridad y Pruebas

* **Tests unitarios con Foundry** (`forge test -vv`) para cada uno de los
  tres vaults, cubriendo depósitos, ejecución de señales de IA,
  validación de firmas, protección contra replay de nonces, control de
  acceso administrativo, cobro de performance fee, recuperación de
  liquidez *just-in-time* en retiros y el cooldown de rebalanceo
  (probado explícitamente: bloquea justo tras la ejecución, sigue
  bloqueando un segundo antes de terminar y permite ejecutar exactamente
  al cumplirse). Una suite dedicada (`ArbiAgentModeIsolation.t.sol`)
  verifica el aislamiento entre vaults.
* **Análisis estático con [Slither](https://github.com/crytic/slither)**
  ejecutado sobre el contrato Moderado; los hallazgos aplicables a
  nuestro código (valores de retorno sin usar, sombreado de variables
  locales, evento faltante en un setter) fueron corregidos. Los
  hallazgos restantes son informativos (uso de `timestamp` en `require`
  para deadlines/cooldowns) o pertenecen a código auditado de
  OpenZeppelin. Reporte completo: [`docs/SLITHER_REPORT.txt`](docs/SLITHER_REPORT.txt)
* **Direcciones de integración de Aave V3 verificadas** contra el
  registro oficial [`aave-address-book`](https://github.com/aave-dao/aave-address-book)
  para Arbitrum Sepolia antes del despliegue (Pool, activo subyacente
  USDC y aToken).
* El endpoint `/api/v1/rebalance` requiere una API key interna
  (*fail-closed*: queda inutilizable si la clave no está configurada)
  para reducir abuso o spam sobre el pipeline de firmas de IA. Es una
  protección ligera acorde al alcance de testnet/hackathon, no un
  reemplazo de un sistema de autenticación de producción.
* El backend nunca firma para una dirección de contrato arbitraria: el
  vault se deriva en el servidor según el modo solicitado.

## Evidencia On-Chain (Pruebas de Punta a Punta)

### 1. Flujo del Vault en Arbitrum (Depósito → Rebalanceo IA → Retiro JIT)

Ejecutado con transacciones reales en Arbitrum Sepolia contra el Vault
Moderado ([`0x6Ab1F75e...A0Df8`](https://sepolia.arbiscan.io/address/0x6Ab1F75e863730de07b68fF87B67717d36cA0Df8)),
disparado desde el frontend en vivo:

| Paso | Qué demuestra | Transacción |
| --- | --- | --- |
| 1. Depósito (12 USDC) | El usuario deposita USDC y recibe *shares* del vault (ERC-4626) | [`0x7b9edfc1...bef6481`](https://sepolia.arbiscan.io/tx/0x7b9edfc1486833e769da82009b2a589b6ab6a8cea624ac2e90fbe24dfbef6481) |
| 2. Señal de IA ejecutada | La firma EIP-712 del agente de IA se verifica on-chain y el vault deposita 4.8 USDC en Aave V3 (`SignalExecuted`: supply 4,800,000, withdraw 0) | [`0x9849ff5f...a962dbb1`](https://sepolia.arbiscan.io/tx/0x9849ff5f2b33ff02926339a4185c0983e12705777393edfd071a07b2a962dbb1) |
| 3. Retiro con liquidez *just-in-time* | Se retiran 30 USDC cuando solo había ~27.2 USDC líquidos: el vault recuperó automáticamente los ~2.8 USDC faltantes desde Aave (quema de aToken) en la misma transacción | [`0x6de83200...742d9a8`](https://sepolia.arbiscan.io/tx/0x6de832002ebad1376f9274dfcfef2bc297bf293a93303eb394bea22ab742d9a8) |

Tras el paso 2, el vault entra en su cooldown de rebalanceo de 8 horas:
una segunda señal enviada de inmediato es rechazada on-chain con
`Cooldown activo`, tal como está diseñado.

### 2. Flujo Cross-Chain (Stellar Testnet → Arbitrum Sepolia, ~13s)

Ejecutado de punta a punta usando Circle CCTP V2 (*burn-and-mint* nativo
1:1) directamente desde el frontend de ArbiAgent:

| Paso | Qué demuestra | Transacción |
| --- | --- | --- |
| 1. Quema de USDC Nativo (1.00 USDC) | El contrato gateway en Soroban ejecuta `deposit_for_burn` vía `TokenMessengerMinter` de Circle en Stellar Testnet (05:49:12 UTC) | [`3425dc8a...45727d`](https://stellar.expert/explorer/testnet/tx/3425dc8afe7651693eca1841221d98cdf7253830a1576ee00aa5ead3d045727d) |
| 2. Acuñación de USDC Nativo (1.00 USDC) | `MessageTransmitterV2` de Circle acuña 1.00 USDC nativo en Arbitrum Sepolia 13 segundos después (05:49:25 UTC), acreditado en el Vault Moderado | [`0x91d0f33e...c6e36f`](https://sepolia.arbiscan.io/tx/0x91d0f33e372fb3e363d1f467cfd243c212599140f82fe643eab0772378c6e36f) |

## Decisiones de Diseño Relevantes

* **ERC-4626**: estándar de la industria para vaults tokenizados,
  compatible con cualquier herramienta o librería del ecosistema.
* **Un solo protocolo (Aave V3)**: decisión deliberada para la fase
  inicial — una integración real y sólida con un protocolo supera una
  simulación superficial de varios. El agente de IA está diseñado para
  evaluar múltiples fuentes de rendimiento en el futuro.
* **Un vault independiente por modo de riesgo**: Conservador (cooldown
  de 24 h), Moderado (8 h) y Agresivo (2 h) son tres contratos separados
  con pools, *shares* y límites aislados.
* **El modo es una elección de vault, no un ajuste sobre tu posición**:
  cambiar de modo en la interfaz cambia qué vault leen y al que envían
  transacciones las pestañas Vault, AI Strategy y Activity.
* **Liquidez *just-in-time***: el vault recupera fondos de Aave
  automáticamente al momento de retirar, evitando que una transacción
  falle porque el capital esté "trabajando".
* **Performance fee**: 10% sobre ganancias generadas (ajustable por el
  owner hasta un máximo de 20%), pagado en *shares* del propio vault a
  la tesorería del proyecto. Actualmente `profit_generated` está fijado
  en `0` en el backend a la espera de un cálculo de ganancia verificado
  on-chain.
* **Verificación EIP-712**: cada señal de rebalanceo se firma off-chain
  y se verifica on-chain, evitando depender únicamente de `msg.sender`.
* **Cooldown de rebalanceo on-chain**: impuesto por el propio contrato
  (24 h / 8 h / 2 h según el vault) y compartido por todo el vault.
* **Consultas de eventos por rangos de bloques**: el RPC público de
  Arbitrum Sepolia rechaza consultas `eth_getLogs` mayores a 10M de
  bloques, por lo que el frontend consulta los eventos en fragmentos
  desde el bloque de despliegue de cada vault.
* **Rendimiento mostrado (PnL)**: calculado como el valor actual menos
  el principal neto (depósitos menos retiros de la wallet conectada en
  ese vault).

## Hoja de Ruta (Roadmap)

* [x] **Fase 1 (Completada — EthLima y Stellar Instaward):** Tres vaults ERC-4626 aislados en Arbitrum Sepolia, integración con Aave V3, rebalanceo IA con EIP-712, análisis estático con Slither y puente real Circle CCTP V2 desde Stellar Testnet (~13s de liquidación).
* [ ] **Fase 2 (UX sin gas y automatización):** Integración con **ZeroDev Paymaster** para transacciones sin gas patrocinadas (*batching* de `approve` + `deposit` vía Kernel / EIP-7702) y relayer CCTP automatizado 24/7.
* [ ] **Fase 3 (Puente bidireccional y Mainnet):** Retiros inversos Arbitrum → Stellar, auditorías completas de seguridad y despliegue en **Arbitrum One**.

## Equipo y Roles

| Rol | Responsable |
| --- | --- |
| Contratos inteligentes / Integración on-chain | Jesús Alfaro |
| Agente de IA / Middleware | Dante Olivas |
| Frontend / UX / Wallets | Geraldin Nuñez / Dante Olivas |
| Producto / API de backend | Jesús Alfaro |

## Nota sobre el Modo Demo

Este proyecto opera actualmente en **testnets (Arbitrum Sepolia y Stellar
Testnet)** con fondos de prueba (el TVL en Mainnet es `0`). No se manejan
activos reales. Todas las operaciones mostradas en la interfaz son
verificables on-chain en Arbiscan y Stellar Expert, pero no tienen valor
monetario real.