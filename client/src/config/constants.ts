export const ARBITRUM_SEPOLIA_CHAIN_ID = 421614;
export const ARBITRUM_SEPOLIA_HEX_CHAIN_ID = '0x66eee';
export const ARBITRUM_SEPOLIA_RPC = 'https://sepolia-rollup.arbitrum.io/rpc';
export const ARBITRUM_SEPOLIA_EXPLORER = 'https://sepolia.arbiscan.io';

export const VAULT_CONTRACT_ADDRESS = '0xAeE50E30E85bAc6aB85887291824D517C52F8609';
export const USDC_CONTRACT_ADDRESS = '0x75faf114eafb1BDbe2F0316DF893fd58CE46AA4d';

export const VAULT_ABI = [
  'function deposit(uint256 assets, address receiver) external returns (uint256 shares)',
  'function withdraw(uint256 assets, address receiver, address owner) external returns (uint256 shares)',
  'function redeem(uint256 shares, address receiver, address owner) external returns (uint256 assets)',
  'function totalAssets() external view returns (uint256)',
  'function balanceOf(address user) external view returns (uint256)',
  'function convertToAssets(uint256 shares) external view returns (uint256)',
  'function convertToShares(uint256 assets) external view returns (uint256)',
  'function executeSignal(uint256 amountToSupply, uint256 amountToWithdraw, uint256 profitGenerated, uint256 nonce, uint256 deadline, bytes calldata signature) external',
  'event SignalExecuted(uint256 amountToSupply, uint256 amountToWithdraw, uint256 profitGenerated, uint256 nonce)',
  'event FeeCollected(address indexed treasury, uint256 amount)',
  'event Deposit(address indexed sender, address indexed owner, uint256 assets, uint256 shares)',
  'event Withdraw(address indexed sender, address indexed receiver, address indexed owner, uint256 assets, uint256 shares)'
];

export const ERC20_ABI = [
  'function approve(address spender, uint256 amount) external returns (bool)',
  'function allowance(address owner, address spender) external view returns (uint256)',
  'function balanceOf(address account) external view returns (uint256)',
  'function decimals() external view returns (uint8)',
  'function symbol() external view returns (string)'
];
// --- Un vault independiente por modo de operacion ---
export const VAULT_ADDRESSES: Record<string, string> = {
  conservador: '0x05626ef0D0972845060f43dDaeC1B98655ed37ED',
  moderado: VAULT_CONTRACT_ADDRESS,
  agresivo: '0x291F1b582450384EDfC84DBA4a83E07151d826ba'
};

// Bloque de despliegue de cada vault: desde ahi se leen sus eventos
export const VAULT_DEPLOY_BLOCKS: Record<string, number> = {
  conservador: 342380841,
  moderado: 342380928,
  agresivo: 342381017
};

export const vaultForMode = (mode: string): string => VAULT_ADDRESSES[mode] ?? VAULT_CONTRACT_ADDRESS;
export const deployBlockForMode = (mode: string): number => VAULT_DEPLOY_BLOCKS[mode] ?? VAULT_DEPLOY_BLOCKS.moderado;
