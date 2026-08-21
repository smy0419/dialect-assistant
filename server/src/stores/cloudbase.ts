import cloudbase from '@cloudbase/node-sdk';
import type {
  ContributionInput,
  ContributionRecord,
  DeviceRecord,
  StateStore,
} from '../types';

export class CloudBaseStateStore implements StateStore {
  private readonly app: any;
  private readonly db: any;

  constructor(envId: string) {
    this.app = cloudbase.init({ env: envId });
    this.db = this.app.database();
  }

  async createInvite(codeHash: string, createdAt: string): Promise<void> {
    await this.db.collection('beta_invites').doc(codeHash).set({ codeHash, createdAt, usedBy: null });
  }

  async redeemInvite(codeHash: string, device: DeviceRecord): Promise<'redeemed' | 'already_used' | 'invalid'> {
    const result = await this.db.collection('beta_invites').doc(codeHash).get();
    const invite = result.data?.[0] ?? result.data;
    if (!invite) return 'invalid';
    if (invite.usedBy && invite.usedBy !== device.deviceId) return 'already_used';
    await this.db.collection('beta_invites').doc(codeHash).update({ usedBy: device.deviceId, usedAt: new Date().toISOString() });
    await this.db.collection('beta_devices').doc(device.deviceId).set(device);
    return 'redeemed';
  }

  async getDevice(deviceId: string): Promise<DeviceRecord | null> {
    const result = await this.db.collection('beta_devices').doc(deviceId).get();
    return (result.data?.[0] ?? result.data ?? null) as DeviceRecord | null;
  }

  async revokeDevice(deviceId: string): Promise<boolean> {
    const device = await this.getDevice(deviceId);
    if (!device) return false;
    await this.db.collection('beta_devices').doc(deviceId).update({ revokedAt: new Date().toISOString() });
    return true;
  }

  async consumeDailyUsage(deviceId: string, date: string, limit: number): Promise<number> {
    const id = `${date}_${deviceId}`;
    const collection = this.db.collection('daily_usage');
    const result = await collection.doc(id).get();
    const record = result.data?.[0] ?? result.data;
    const next = (record?.count ?? 0) + 1;
    if (next > limit) throw new Error('DAILY_LIMIT_EXCEEDED');
    await collection.doc(id).set({ deviceId, date, count: next, updatedAt: new Date().toISOString() });
    return next;
  }

  async getUsage(deviceId: string, date: string): Promise<number> {
    const result = await this.db.collection('daily_usage').doc(`${date}_${deviceId}`).get();
    const record = result.data?.[0] ?? result.data;
    return record?.count ?? 0;
  }

  async saveContribution(input: ContributionInput): Promise<ContributionRecord> {
    const cloudPath = `contributions/${input.contributionId}/original.wav`;
    const upload = await this.app.uploadFile({ cloudPath, fileContent: input.audio });
    const audioPath = upload.fileID ?? cloudPath;
    const record: ContributionRecord = {
      contributionId: input.contributionId,
      deviceId: input.deviceId,
      sessionId: input.sessionId,
      asrText: input.asrText,
      mandarinText: input.mandarinText,
      consentVersion: input.consentVersion,
      createdAt: input.createdAt,
      expiresAt: input.expiresAt,
      audioPath,
    };
    await this.db.collection('contributions').doc(input.contributionId).set(record);
    return record;
  }

  async deleteContribution(contributionId: string, deviceId: string): Promise<boolean> {
    const collection = this.db.collection('contributions');
    const result = await collection.doc(contributionId).get();
    const record = result.data?.[0] ?? result.data;
    if (!record || record.deviceId !== deviceId) return false;
    await this.app.deleteFile({ fileList: [record.audioPath] });
    await collection.doc(contributionId).remove();
    return true;
  }

  async deleteExpiredContributions(nowIso: string): Promise<number> {
    const command = this.db.command;
    const collection = this.db.collection('contributions');
    const result = await collection.where({ expiresAt: command.lte(nowIso) }).limit(100).get();
    const records = result.data ?? [];
    for (const record of records) {
      await this.app.deleteFile({ fileList: [record.audioPath] });
      await collection.doc(record.contributionId).remove();
    }
    return records.length;
  }
}
