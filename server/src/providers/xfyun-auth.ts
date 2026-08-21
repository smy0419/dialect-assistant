import { createHmac } from 'node:crypto';

export interface SignedUrlInput {
  url: string;
  apiKey: string;
  apiSecret: string;
  date?: Date;
}

export function createXfyunSignedUrl(input: SignedUrlInput): string {
  const target = new URL(input.url);
  const date = (input.date ?? new Date()).toUTCString();
  const signatureOrigin = `host: ${target.host}\ndate: ${date}\nGET ${target.pathname} HTTP/1.1`;
  const signature = createHmac('sha256', input.apiSecret)
    .update(signatureOrigin)
    .digest('base64');
  const authorizationOrigin =
    `api_key="${input.apiKey}", algorithm="hmac-sha256", ` +
    `headers="host date request-line", signature="${signature}"`;
  target.searchParams.set('authorization', Buffer.from(authorizationOrigin).toString('base64'));
  target.searchParams.set('date', date);
  target.searchParams.set('host', target.host);
  return target.toString();
}

