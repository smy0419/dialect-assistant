import { createHash, createHmac, timingSafeEqual } from 'node:crypto';
import type { DeviceClaims } from './types';

function base64Url(value: Buffer | string): string {
  return Buffer.from(value).toString('base64url');
}

export function sha256(value: string): string {
  return createHash('sha256').update(value, 'utf8').digest('hex');
}

export function signDeviceToken(claims: DeviceClaims, secret: string): string {
  const payload = base64Url(JSON.stringify(claims));
  const signature = createHmac('sha256', secret).update(payload).digest();
  return `${payload}.${base64Url(signature)}`;
}

export function verifyDeviceToken(token: string, secret: string, now = Date.now()): DeviceClaims {
  const [payload, signatureText, extra] = token.split('.');
  if (!payload || !signatureText || extra) throw new Error('Malformed token');
  const expected = createHmac('sha256', secret).update(payload).digest();
  const actual = Buffer.from(signatureText, 'base64url');
  if (actual.length !== expected.length || !timingSafeEqual(actual, expected)) {
    throw new Error('Invalid token signature');
  }
  const claims = JSON.parse(Buffer.from(payload, 'base64url').toString('utf8')) as DeviceClaims;
  if (!claims.deviceId || claims.expiresAt <= now) throw new Error('Expired token');
  return claims;
}

