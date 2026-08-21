export interface DeviceClaims {
  deviceId: string;
  issuedAt: number;
  expiresAt: number;
}

export interface DeviceRecord {
  deviceId: string;
  installationId: string;
  appVersion: string;
  createdAt: string;
  expiresAt: string;
  revokedAt?: string;
}

export interface TranslationResult {
  mandarinText: string;
  uncertain: boolean;
  uncertaintyReason: string | null;
  normalizationVersion: string;
}

export interface ContributionInput {
  contributionId: string;
  deviceId: string;
  sessionId: string;
  asrText: string;
  mandarinText: string;
  consentVersion: string;
  audio: Buffer;
  createdAt: string;
  expiresAt: string;
}

export interface ContributionRecord extends Omit<ContributionInput, 'audio'> {
  audioPath: string;
}

export interface StateStore {
  redeemInvite(codeHash: string, device: DeviceRecord): Promise<'redeemed' | 'already_used' | 'invalid'>;
  getDevice(deviceId: string): Promise<DeviceRecord | null>;
  revokeDevice(deviceId: string): Promise<boolean>;
  consumeDailyUsage(deviceId: string, date: string, limit: number): Promise<number>;
  createInvite(codeHash: string, createdAt: string): Promise<void>;
  saveContribution(input: ContributionInput): Promise<ContributionRecord>;
  deleteContribution(contributionId: string, deviceId: string): Promise<boolean>;
  getUsage(deviceId: string, date: string): Promise<number>;
}

export interface Normalizer {
  normalize(asrText: string, glossaryVersion: string): Promise<TranslationResult>;
}

export interface SpeechSynthesizer {
  synthesize(text: string): Promise<{ audio: Buffer; contentType: string }>;
}

