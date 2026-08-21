import { randomBytes, randomUUID } from 'node:crypto';
import cors from '@fastify/cors';
import multipart from '@fastify/multipart';
import Fastify, { type FastifyInstance, type FastifyReply, type FastifyRequest } from 'fastify';
import { z, ZodError } from 'zod';
import type { AppConfig } from './config';
import { assertXfyunConfig } from './config';
import { MockNormalizer, MockSpeechSynthesizer } from './providers/mock';
import { SparkNormalizer } from './providers/spark';
import { XfyunSpeechSynthesizer } from './providers/tts';
import { createXfyunSignedUrl } from './providers/xfyun-auth';
import { sha256, signDeviceToken, verifyDeviceToken } from './security';
import { CloudBaseStateStore } from './stores/cloudbase';
import { MemoryStateStore } from './stores/memory';
import type { DeviceClaims, DeviceRecord, Normalizer, SpeechSynthesizer, StateStore } from './types';

declare module 'fastify' {
  interface FastifyRequest {
    device?: DeviceClaims;
  }
}

interface AppDependencies {
  store?: StateStore;
  normalizer?: Normalizer;
  synthesizer?: SpeechSynthesizer;
  now?: () => Date;
}

const concurrentRequests = new Map<string, number>();

function apiError(reply: FastifyReply, statusCode: number, code: string, message: string): FastifyReply {
  return reply.code(statusCode).send({
    error: { code, message },
    request_id: reply.request.id,
  });
}

function utcDate(date: Date): string {
  return date.toISOString().slice(0, 10);
}

async function parseContribution(request: FastifyRequest): Promise<{
  audio: Buffer;
  sessionId: string;
  asrText: string;
  mandarinText: string;
  consentVersion: string;
}> {
  const fields: Record<string, string> = {};
  let audio: Buffer | null = null;
  for await (const part of request.parts()) {
    if (part.type === 'file') {
      if (part.fieldname !== 'audio') {
        part.file.resume();
        continue;
      }
      const chunks: Buffer[] = [];
      for await (const chunk of part.file) chunks.push(Buffer.from(chunk));
      audio = Buffer.concat(chunks);
    } else {
      fields[part.fieldname] = String(part.value ?? '');
    }
  }
  if (!audio || audio.length < 44) throw new Error('INVALID_AUDIO');
  if (fields.consent_version !== 'beta-privacy-v1') throw new Error('INVALID_CONSENT');
  return {
    audio,
    sessionId: z.string().uuid().parse(fields.session_id),
    asrText: z.string().min(1).max(1000).parse(fields.asr_text),
    mandarinText: z.string().min(1).max(1000).parse(fields.mandarin_text),
    consentVersion: fields.consent_version,
  };
}

export async function buildApp(config: AppConfig, dependencies: AppDependencies = {}): Promise<FastifyInstance> {
  assertXfyunConfig(config);
  const now = dependencies.now ?? (() => new Date());
  const store =
    dependencies.store ??
    (config.STATE_STORE === 'cloudbase'
      ? new CloudBaseStateStore(config.CLOUDBASE_ENV_ID!)
      : new MemoryStateStore());
  const normalizer =
    dependencies.normalizer ??
    (config.PROVIDER_MODE === 'xfyun' ? new SparkNormalizer(config) : new MockNormalizer());
  const synthesizer =
    dependencies.synthesizer ??
    (config.PROVIDER_MODE === 'xfyun'
      ? new XfyunSpeechSynthesizer(config)
      : new MockSpeechSynthesizer());

  if (store instanceof MemoryStateStore) {
    await store.createInvite(sha256(config.MOCK_INVITE_CODE.trim().toUpperCase()), now().toISOString());
  }

  const app = Fastify({
    logger: config.NODE_ENV !== 'test' ? { redact: ['req.headers.authorization'] } : false,
    bodyLimit: 2_500_000,
    requestIdHeader: 'x-request-id',
  });
  await app.register(cors, { origin: false });
  await app.register(multipart, {
    limits: { fileSize: 2_000_000, files: 1, fields: 5, parts: 6 },
  });

  app.setErrorHandler((error, request, reply) => {
    request.log.error({ err: error, requestId: request.id }, 'request failed');
    if (error instanceof ZodError) return apiError(reply, 400, 'INVALID_REQUEST', '请求参数不正确');
    const message = error instanceof Error ? error.message : '';
    if (message === 'DAILY_LIMIT_EXCEEDED') return apiError(reply, 429, 'DAILY_LIMIT_EXCEEDED', '今日使用次数已达上限');
    if (message === 'INVALID_AUDIO') return apiError(reply, 400, 'INVALID_AUDIO', '录音文件无效');
    if (message === 'INVALID_CONSENT') return apiError(reply, 400, 'INVALID_CONSENT', '需要明确同意语料贡献');
    return apiError(reply, 500, 'INTERNAL_ERROR', '服务暂时不可用，请稍后重试');
  });

  app.get('/health', async () => ({ status: 'ok', provider: config.PROVIDER_MODE }));

  app.post('/v1/beta/redeem', async (request, reply) => {
    const input = z
      .object({
        invite_code: z.string().min(6).max(64),
        installation_id: z.string().min(16).max(128),
        app_version: z.string().min(1).max(32),
      })
      .parse(request.body);
    const current = now();
    const expires = new Date(current.getTime() + 90 * 24 * 60 * 60 * 1000);
    const deviceId = sha256(input.installation_id).slice(0, 32);
    const device: DeviceRecord = {
      deviceId,
      installationId: sha256(input.installation_id),
      appVersion: input.app_version,
      createdAt: current.toISOString(),
      expiresAt: expires.toISOString(),
    };
    const status = await store.redeemInvite(
      sha256(input.invite_code.trim().toUpperCase()),
      device,
    );
    if (status === 'invalid') return apiError(reply, 403, 'INVALID_INVITE', '邀请码无效');
    if (status === 'already_used') return apiError(reply, 409, 'INVITE_ALREADY_USED', '邀请码已被使用');
    const token = signDeviceToken(
      { deviceId, issuedAt: current.getTime(), expiresAt: expires.getTime() },
      config.DEVICE_TOKEN_SECRET,
    );
    return { device_token: token, expires_at: expires.toISOString(), device_id: deviceId };
  });

  app.addHook('preHandler', async (request, reply) => {
    if (!request.url.startsWith('/v1/') || request.url === '/v1/beta/redeem') return;
    const authorization = request.headers.authorization;
    if (!authorization?.startsWith('Bearer ')) {
      return apiError(reply, 401, 'UNAUTHORIZED', '缺少内测设备凭证');
    }
    try {
      const claims = verifyDeviceToken(authorization.slice(7), config.DEVICE_TOKEN_SECRET, now().getTime());
      const device = await store.getDevice(claims.deviceId);
      if (!device || device.revokedAt) return apiError(reply, 401, 'DEVICE_REVOKED', '该设备的内测资格已失效');
      request.device = claims;
      const active = concurrentRequests.get(claims.deviceId) ?? 0;
      if (active >= config.MAX_DEVICE_CONCURRENCY) {
        return apiError(reply, 429, 'TOO_MANY_REQUESTS', '同时请求过多，请稍后重试');
      }
      concurrentRequests.set(claims.deviceId, active + 1);
    } catch {
      return apiError(reply, 401, 'UNAUTHORIZED', '设备凭证无效或已过期');
    }
  });

  app.addHook('onResponse', async (request) => {
    const deviceId = request.device?.deviceId;
    if (!deviceId) return;
    const active = concurrentRequests.get(deviceId) ?? 1;
    if (active <= 1) concurrentRequests.delete(deviceId);
    else concurrentRequests.set(deviceId, active - 1);
  });

  app.post('/v1/asr/sessions', async (request) => {
    await store.consumeDailyUsage(request.device!.deviceId, utcDate(now()), config.DAILY_TRANSLATION_LIMIT);
    const sessionId = randomUUID();
    const expiresAt = new Date(now().getTime() + 4 * 60 * 1000);
    const signedUrl =
      config.PROVIDER_MODE === 'mock'
        ? `mock://asr/${sessionId}`
        : createXfyunSignedUrl({
            url: 'wss://iat.cn-huabei-1.xf-yun.com/v1',
            apiKey: config.XF_ASR_API_KEY!,
            apiSecret: config.XF_ASR_API_SECRET!,
            date: now(),
          });
    return {
      session_id: sessionId,
      websocket_url: signedUrl,
      app_id: config.PROVIDER_MODE === 'xfyun' ? config.XF_ASR_APP_ID : 'mock-app',
      expires_at: expiresAt.toISOString(),
      provider_mode: config.PROVIDER_MODE,
      audio: { sample_rate: 16000, bit_depth: 16, channels: 1, frame_bytes: 1280, frame_interval_ms: 40, max_duration_seconds: 30 },
    };
  });

  app.post('/v1/translations', async (request) => {
    const input = z
      .object({
        session_id: z.string().uuid(),
        asr_text: z.string().min(1).max(1000),
        glossary_version: z.string().min(1).max(32).default('v1'),
      })
      .parse(request.body);
    const result = await normalizer.normalize(input.asr_text, input.glossary_version);
    return {
      session_id: input.session_id,
      mandarin_text: result.mandarinText,
      uncertain: result.uncertain,
      uncertainty_reason: result.uncertaintyReason,
      normalization_version: result.normalizationVersion,
    };
  });

  app.post('/v1/tts', async (request, reply) => {
    const { text } = z.object({ text: z.string().min(1).max(1000) }).parse(request.body);
    const result = await synthesizer.synthesize(text);
    return reply
      .header('content-type', result.contentType)
      .header('cache-control', 'private, max-age=0, no-store')
      .send(result.audio);
  });

  app.post('/v1/contributions', async (request, reply) => {
    const parsed = await parseContribution(request);
    const current = now();
    const contributionId = randomUUID();
    await store.saveContribution({
      contributionId,
      deviceId: request.device!.deviceId,
      sessionId: parsed.sessionId,
      asrText: parsed.asrText,
      mandarinText: parsed.mandarinText,
      consentVersion: parsed.consentVersion,
      audio: parsed.audio,
      createdAt: current.toISOString(),
      expiresAt: new Date(current.getTime() + 180 * 24 * 60 * 60 * 1000).toISOString(),
    });
    return reply.code(201).send({ contribution_id: contributionId });
  });

  app.delete('/v1/contributions/:id', async (request, reply) => {
    const { id } = z.object({ id: z.string().uuid() }).parse(request.params);
    const deleted = await store.deleteContribution(id, request.device!.deviceId);
    if (!deleted) return apiError(reply, 404, 'NOT_FOUND', '未找到可删除的贡献记录');
    return reply.code(204).send();
  });

  app.get('/v1/me/usage', async (request) => ({
    date: utcDate(now()),
    count: await store.getUsage(request.device!.deviceId, utcDate(now())),
    limit: config.DAILY_TRANSLATION_LIMIT,
  }));

  return app;
}

export function generateInviteCode(): string {
  return `GS-${randomBytes(6).toString('base64url').toUpperCase()}`;
}
