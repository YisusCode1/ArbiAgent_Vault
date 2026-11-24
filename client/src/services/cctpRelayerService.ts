const IRIS_API_URL = import.meta.env.VITE_CIRCLE_IRIS_API_URL || 'https://iris-api-sandbox.circle.com';
const STELLAR_DOMAIN_ID = Number(import.meta.env.VITE_STELLAR_DOMAIN_ID || 27);

export interface CctpAttestationResult {
  status: 'complete' | 'pending' | 'error';
  attestation: string;
  message: string;
  messageHash: string;
}

export async function fetchCctpAttestation(
  txHash: string,
  maxAttempts = 36,
  intervalMs = 5000
): Promise<CctpAttestationResult> {
  const cleanHash = txHash.trim().replace(/^0x/i, '');
  const url = `${IRIS_API_URL}/v2/messages/${STELLAR_DOMAIN_ID}?transactionHash=${cleanHash}`;

  for (let attempt = 1; attempt <= maxAttempts; attempt += 1) {
    try {
      const response = await fetch(url);
      if (response.ok) {
        const data = await response.json();
        const msg = data?.messages?.[0];
        if (
          msg &&
          msg.status === 'complete' &&
          msg.attestation &&
          msg.attestation !== 'PENDING' &&
          msg.message
        ) {
          return {
            status: 'complete',
            attestation: msg.attestation,
            message: msg.message,
            messageHash: msg.eventNonce || cleanHash,
          };
        }
      }
    } catch {
      // Reintentar en caso de error transitorio de red
    }
    if (attempt < maxAttempts) {
      await new Promise((r) => window.setTimeout(r, intervalMs));
    }
  }

  return { status: 'pending', attestation: '0x', message: '0x', messageHash: cleanHash };
}
