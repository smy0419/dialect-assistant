import type {
  ContributionInput,
  ContributionRecord,
  DeviceRecord,
  StateStore,
} from '../types';

export class MemoryStateStore implements StateStore {
  readonly invites = new Map<string, { usedBy?: string; createdAt: string }>();
  readonly devices = new Map<string, DeviceRecord>();
  readonly usage = new Map<string, number>();
  readonly contributions = new Map<string, ContributionRecord & { audio: Buffer }>();

  async createInvite(codeHash: string, createdAt: string): Promise<void> {
    this.invites.set(codeHash, { createdAt });
  }

  async redeemInvite(codeHash: string, device: DeviceRecord): Promise<'redeemed' | 'already_used' | 'invalid'> {
    const invite = this.invites.get(codeHash);
    if (!invite) return 'invalid';
    if (invite.usedBy && invite.usedBy !== device.deviceId) return 'already_used';
    invite.usedBy = device.deviceId;
    this.devices.set(device.deviceId, device);
    return 'redeemed';
  }

  async getDevice(deviceId: string): Promise<DeviceRecord | null> {
    return this.devices.get(deviceId) ?? null;
  }

  async revokeDevice(deviceId: string): Promise<boolean> {
    const device = this.devices.get(deviceId);
    if (!device) return false;
    device.revokedAt = new Date().toISOString();
    return true;
  }

  async consumeDailyUsage(deviceId: string, date: string, limit: number): Promise<number> {
    const key = `${date}:${deviceId}`;
    const next = (this.usage.get(key) ?? 0) + 1;
    if (next > limit) throw new Error('DAILY_LIMIT_EXCEEDED');
    this.usage.set(key, next);
    return next;
  }

  async getUsage(deviceId: string, date: string): Promise<number> {
    return this.usage.get(`${date}:${deviceId}`) ?? 0;
  }

  async saveContribution(input: ContributionInput): Promise<ContributionRecord> {
    const record: ContributionRecord = {
      contributionId: input.contributionId,
      deviceId: input.deviceId,
      sessionId: input.sessionId,
      asrText: input.asrText,
      mandarinText: input.mandarinText,
      consentVersion: input.consentVersion,
      createdAt: input.createdAt,
      expiresAt: input.expiresAt,
      audioPath: `memory://${input.contributionId}.wav`,
    };
    this.contributions.set(input.contributionId, { ...record, audio: input.audio });
    return record;
  }

  async deleteContribution(contributionId: string, deviceId: string): Promise<boolean> {
    const record = this.contributions.get(contributionId);
    if (!record || record.deviceId !== deviceId) return false;
    this.contributions.delete(contributionId);
    return true;
  }
}

