import { afterEach, describe, expect, it } from 'vitest';
import { buildApp } from '../src/app';
import { loadConfig } from '../src/config';

const apps: Awaited<ReturnType<typeof buildApp>>[] = [];

async function createApp() {
  const app = await buildApp(
    loadConfig({
      NODE_ENV: 'test',
      PROVIDER_MODE: 'mock',
      STATE_STORE: 'memory',
      MOCK_INVITE_CODE: 'GUANGSHAN-TEST',
      DEVICE_TOKEN_SECRET: 'test-secret-that-is-longer-than-32-characters',
    }),
    { now: () => new Date('2026-08-21T00:00:00Z') },
  );
  apps.push(app);
  return app;
}

async function redeem(app: Awaited<ReturnType<typeof buildApp>>, installationId = 'installation-id-12345') {
  const response = await app.inject({
    method: 'POST',
    url: '/v1/beta/redeem',
    payload: { invite_code: 'GUANGSHAN-TEST', installation_id: installationId, app_version: '0.1.0' },
  });
  return { response, auth: { authorization: `Bearer ${response.json().device_token as string}` } };
}

function contributionBody(sessionId: string): { boundary: string; payload: Buffer } {
  const boundary = 'dialect-assistant-test-boundary';
  const chunks: Buffer[] = [];
  const field = (name: string, value: string) => {
    chunks.push(Buffer.from(`--${boundary}\r\nContent-Disposition: form-data; name="${name}"\r\n\r\n${value}\r\n`));
  };
  field('session_id', sessionId);
  field('asr_text', '你弄啥嘞');
  field('mandarin_text', '你在做什么');
  field('consent_version', 'beta-privacy-v1');
  chunks.push(Buffer.from(`--${boundary}\r\nContent-Disposition: form-data; name="audio"; filename="sample.wav"\r\nContent-Type: audio/wav\r\n\r\n`));
  chunks.push(Buffer.alloc(44, 1));
  chunks.push(Buffer.from(`\r\n--${boundary}--\r\n`));
  return { boundary, payload: Buffer.concat(chunks) };
}

afterEach(async () => {
  await Promise.all(apps.splice(0).map((app) => app.close()));
});

describe('mock API flow', () => {
  it('redeems an invite and completes translation and TTS', async () => {
    const app = await createApp();
    const activation = await redeem(app);
    expect(activation.response.statusCode).toBe(200);
    const { auth } = activation;

    const session = await app.inject({ method: 'POST', url: '/v1/asr/sessions', headers: auth });
    expect(session.statusCode).toBe(200);
    expect(session.json().provider_mode).toBe('mock');

    const translation = await app.inject({
      method: 'POST',
      url: '/v1/translations',
      headers: auth,
      payload: { session_id: session.json().session_id, asr_text: '你弄啥嘞', glossary_version: 'v1' },
    });
    expect(translation.statusCode).toBe(200);
    expect(translation.json().mandarin_text).toBe('你在做什么');

    const tts = await app.inject({ method: 'POST', url: '/v1/tts', headers: auth, payload: { text: '你好' } });
    expect(tts.statusCode).toBe(200);
    expect(tts.headers['content-type']).toContain('audio/wav');
    expect(tts.rawPayload.length).toBeGreaterThan(44);
  });

  it('rejects protected routes without a device token', async () => {
    const app = await createApp();
    const response = await app.inject({ method: 'POST', url: '/v1/asr/sessions' });
    expect(response.statusCode).toBe(401);
  });

  it('allows an invite on only one installation', async () => {
    const app = await createApp();
    expect((await redeem(app, 'first-installation-id')).response.statusCode).toBe(200);
    const second = await redeem(app, 'second-installation-id');
    expect(second.response.statusCode).toBe(409);
    expect(second.response.json().error.code).toBe('INVITE_ALREADY_USED');
  });

  it('enforces the daily ASR session limit', async () => {
    const app = await buildApp(
      loadConfig({
        NODE_ENV: 'test',
        PROVIDER_MODE: 'mock',
        STATE_STORE: 'memory',
        MOCK_INVITE_CODE: 'GUANGSHAN-TEST',
        DEVICE_TOKEN_SECRET: 'test-secret-that-is-longer-than-32-characters',
        DAILY_TRANSLATION_LIMIT: 1,
      }),
      { now: () => new Date('2026-08-21T00:00:00Z') },
    );
    apps.push(app);
    const { auth } = await redeem(app);
    expect((await app.inject({ method: 'POST', url: '/v1/asr/sessions', headers: auth })).statusCode).toBe(200);
    const limited = await app.inject({ method: 'POST', url: '/v1/asr/sessions', headers: auth });
    expect(limited.statusCode).toBe(429);
    expect(limited.json().error.code).toBe('DAILY_LIMIT_EXCEEDED');
  });

  it('creates and deletes an explicitly consented contribution', async () => {
    const app = await createApp();
    const { auth } = await redeem(app);
    const session = await app.inject({ method: 'POST', url: '/v1/asr/sessions', headers: auth });
    const multipart = contributionBody(session.json().session_id as string);
    const created = await app.inject({
      method: 'POST',
      url: '/v1/contributions',
      headers: { ...auth, 'content-type': `multipart/form-data; boundary=${multipart.boundary}` },
      payload: multipart.payload,
    });
    expect(created.statusCode).toBe(201);
    const contributionId = created.json().contribution_id as string;
    expect(
      (await app.inject({ method: 'DELETE', url: `/v1/contributions/${contributionId}`, headers: auth })).statusCode,
    ).toBe(204);
    expect(
      (await app.inject({ method: 'DELETE', url: `/v1/contributions/${contributionId}`, headers: auth })).statusCode,
    ).toBe(404);
  });
});
