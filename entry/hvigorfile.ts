import { hapTasks } from '@ohos/hvigor-ohos-plugin';
import fs from 'fs';
import path from 'path';

const moduleDir = __dirname;
const projectDir = path.resolve(moduleDir, '..');
const apiConfigPath = path.resolve(moduleDir, 'src/main/ets/config/ApiConfig.generated.ets');

function readDotEnv(filePath: string): Record<string, string> {
  if (!fs.existsSync(filePath)) {
    return {};
  }

  const env: Record<string, string> = {};
  const lines = fs.readFileSync(filePath, 'utf8').split(/\r?\n/);
  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith('#')) {
      continue;
    }
    const separatorIndex = trimmed.indexOf('=');
    if (separatorIndex === -1) {
      continue;
    }
    const key = trimmed.slice(0, separatorIndex).trim();
    let value = trimmed.slice(separatorIndex + 1).trim();
    if ((value.startsWith('"') && value.endsWith('"')) || (value.startsWith("'") && value.endsWith("'"))) {
      value = value.slice(1, -1);
    }
    env[key] = value;
  }
  return env;
}

const localEnv = readDotEnv(path.resolve(projectDir, '.env'));
const deepSeekApiKey = process.env.DEEPSEEK_API_KEY ?? localEnv['DEEPSEEK_API_KEY'] ?? '';

fs.mkdirSync(path.dirname(apiConfigPath), { recursive: true });
fs.writeFileSync(
  apiConfigPath,
  `export const DEEPSEEK_API_KEY: string = ${JSON.stringify(deepSeekApiKey)}\n`,
  'utf8'
);

export default {
  system: hapTasks, /* Built-in plugin of Hvigor. It cannot be modified. */
  plugins: []       /* Custom plugin to extend the functionality of Hvigor. */
}
