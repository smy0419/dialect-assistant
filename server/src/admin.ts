import { generateInviteCode } from './app';
import { loadConfig } from './config';
import { sha256 } from './security';
import { CloudBaseStateStore } from './stores/cloudbase';
import cloudbase from '@cloudbase/node-sdk';

async function main(): Promise<void> {
  const config = loadConfig();
  if (!config.CLOUDBASE_ENV_ID) throw new Error('CLOUDBASE_ENV_ID is required');
  const store = new CloudBaseStateStore(config.CLOUDBASE_ENV_ID);
  const [command, argument] = process.argv.slice(2);
  if (command === 'init') {
    const app = cloudbase.init({ env: config.CLOUDBASE_ENV_ID });
    const db = app.database();
    for (const collection of ['beta_invites', 'beta_devices', 'daily_usage', 'contributions']) {
      try {
        await db.createCollection(collection);
        console.log(`created ${collection}`);
      } catch (error) {
        console.log(`kept ${collection}`);
      }
    }
    return;
  }
  if (command === 'invite') {
    const code = generateInviteCode();
    await store.createInvite(sha256(code), new Date().toISOString());
    console.log(code);
    return;
  }
  if (command === 'revoke' && argument) {
    const revoked = await store.revokeDevice(argument);
    console.log(revoked ? 'revoked' : 'device not found');
    return;
  }
  if (command === 'usage' && argument) {
    const date = new Date().toISOString().slice(0, 10);
    console.log(await store.getUsage(argument, date));
    return;
  }
  if (command === 'cleanup-expired') {
    console.log(`deleted ${await store.deleteExpiredContributions(new Date().toISOString())}`);
    return;
  }
  throw new Error('Usage: npm run admin -- init | invite | revoke <deviceId> | usage <deviceId> | cleanup-expired');
}

main().catch((error) => {
  console.error(error instanceof Error ? error.message : 'Admin command failed');
  process.exit(1);
});
