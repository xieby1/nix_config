import { readFile } from 'node:fs/promises';
import { setTimeout as sleep } from 'node:timers/promises';

export async function children(pid = process.pid) {
  return (await readFile(`/proc/${pid}/task/${pid}/children`, 'utf8')).trim().split(/\s+/).filter(Boolean);
}

export async function players(parent) {
  const result = [];
  for (const pid of await children(parent)) {
    try {
      if ((await readFile(`/proc/${pid}/cmdline`, 'utf8')).includes('--demuxer=rawaudio')) result.push(pid);
    } catch (error) {
      if (error.code !== 'ENOENT') throw error; // The child may already have exited.
    }
  }
  return result;
}

export async function until(check, message = () => 'Timed out waiting for speech state') {
  for (let i = 0; i < 400; i++) {
    const value = await check();
    if (value) return value;
    await sleep(25);
  }
  throw new Error(message());
}
