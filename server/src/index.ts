import { buildApp } from './app';
import { loadConfig } from './config';

async function main(): Promise<void> {
  const config = loadConfig();
  const app = await buildApp(config);
  await app.listen({ host: config.HOST, port: config.PORT });
}

main().catch((error) => {
  // Do not include request bodies or credentials in startup logs.
  console.error(error instanceof Error ? error.message : 'Failed to start server');
  process.exit(1);
});

