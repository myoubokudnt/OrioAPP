import { cp, mkdir, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
const root = fileURLToPath(new URL('../', import.meta.url));
const url = new URL(process.env.SUPABASE_URL ?? '');
const key = process.env.SUPABASE_PUBLIC_KEY ?? '';
if (url.protocol !== 'https:' || !url.hostname.endsWith('.supabase.co') || url.username || url.password || url.search || url.hash || url.pathname !== '/') throw Error('Use a Project URL HTTPS padrão do Supabase.');
const isAnon = () => {
  try {
    return JSON.parse(Buffer.from(key.split('.')[1], 'base64url')).role === 'anon';
  } catch {
    return false;
  }
};
if (!/^sb_publishable_[A-Za-z0-9_-]+$/.test(key) && !isAnon()) throw Error('Use a chave publishable ou anon do projeto.');
const dist = path.join(root, 'dist');
await mkdir(path.join(dist, 'vendor'), {
  recursive: true
});
await cp(path.join(root, 'web'), dist, {
  recursive: true
});
await cp(path.join(root, 'vendor-build/package/dist/umd'), path.join(dist, 'vendor'), {
  recursive: true
});
await writeFile(path.join(dist, 'config.js'), 'window.COZINHA = ' + JSON.stringify({
  url: url.origin,
  key
}) + ';\n');
await writeFile(path.join(dist, '.nojekyll'), '');
