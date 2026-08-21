import { describe, expect, it } from 'vitest';
import { signDeviceToken, verifyDeviceToken } from '../src/security';

describe('device token', () => {
  const secret = 'a-very-long-test-secret-with-32-characters';

  it('round trips valid claims', () => {
    const claims = { deviceId: 'device-1', issuedAt: 1000, expiresAt: 5000 };
    expect(verifyDeviceToken(signDeviceToken(claims, secret), secret, 2000)).toEqual(claims);
  });

  it('rejects expired or modified tokens', () => {
    const token = signDeviceToken({ deviceId: 'd', issuedAt: 1, expiresAt: 2 }, secret);
    expect(() => verifyDeviceToken(token, secret, 3)).toThrow();
    expect(() => verifyDeviceToken(`${token}x`, secret, 1)).toThrow();
  });
});

