import 'dotenv/config';
import { z } from 'zod';

const schema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  HOST: z.string().default('0.0.0.0'),
  PORT: z.coerce.number().int().positive().default(9000),
  PROVIDER_MODE: z.enum(['mock', 'xfyun']).default('mock'),
  STATE_STORE: z.enum(['memory', 'cloudbase']).default('memory'),
  DEVICE_TOKEN_SECRET: z.string().min(32).default('development-only-secret-change-me-123456'),
  MOCK_INVITE_CODE: z.string().min(6).default('GUANGSHAN-TEST'),
  DAILY_TRANSLATION_LIMIT: z.coerce.number().int().positive().default(100),
  MAX_DEVICE_CONCURRENCY: z.coerce.number().int().positive().default(3),
  CLOUDBASE_ENV_ID: z.string().optional(),
  XF_ASR_APP_ID: z.string().optional(),
  XF_ASR_API_KEY: z.string().optional(),
  XF_ASR_API_SECRET: z.string().optional(),
  XF_SPARK_API_PASSWORD: z.string().optional(),
  XF_SPARK_MODEL: z.string().default('4.0Ultra'),
  XF_TTS_APP_ID: z.string().optional(),
  XF_TTS_API_KEY: z.string().optional(),
  XF_TTS_API_SECRET: z.string().optional(),
  XF_TTS_VOICE: z.string().default('xiaoyan'),
});

export type AppConfig = z.infer<typeof schema>;

export function loadConfig(overrides: Partial<AppConfig> = {}): AppConfig {
  return schema.parse({ ...process.env, ...overrides });
}

export function assertXfyunConfig(config: AppConfig): void {
  const required: Array<keyof AppConfig> = [
    'XF_ASR_APP_ID',
    'XF_ASR_API_KEY',
    'XF_ASR_API_SECRET',
    'XF_SPARK_API_PASSWORD',
    'XF_TTS_APP_ID',
    'XF_TTS_API_KEY',
    'XF_TTS_API_SECRET',
  ];
  const missing = required.filter((key) => !config[key]);
  if (config.PROVIDER_MODE === 'xfyun' && missing.length > 0) {
    throw new Error(`Missing iFlytek configuration: ${missing.join(', ')}`);
  }
}

