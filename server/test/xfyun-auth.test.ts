import { createHmac } from 'node:crypto';
import { describe, expect, it } from 'vitest';
import { createXfyunSignedUrl } from '../src/providers/xfyun-auth';

describe('iFlytek signed URLs', () => {
  it('uses the documented HMAC input', () => {
    const date = new Date('2024-05-14T08:46:48Z');
    const url = new URL(
      createXfyunSignedUrl({
        url: 'wss://iat.cn-huabei-1.xf-yun.com/v1',
        apiKey: 'key',
        apiSecret: 'secret',
        date,
      }),
    );
    const expectedSignature = createHmac('sha256', 'secret')
      .update(`host: iat.cn-huabei-1.xf-yun.com\ndate: ${date.toUTCString()}\nGET /v1 HTTP/1.1`)
      .digest('base64');
    const authorization = Buffer.from(url.searchParams.get('authorization')!, 'base64').toString();
    expect(authorization).toContain('api_key="key"');
    expect(authorization).toContain(`signature="${expectedSignature}"`);
    expect(url.searchParams.get('date')).toBe(date.toUTCString());
  });
});

