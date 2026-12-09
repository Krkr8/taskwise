import { mkdtempSync, readFileSync, readdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

import { afterEach, describe, expect, it } from 'vitest';

import { Database } from '../src/db/client.js';

describe('a database in a file', () => {
  let dir: string | undefined;
  afterEach(() => {
    if (dir) rmSync(dir, { recursive: true, force: true });
  });

  it('keeps no trace of what was overwritten or deleted', async () => {
    dir = mkdtempSync(join(tmpdir(), 'taskwise-db-'));
    const file = join(dir, 'taskwise.db');
    const db = await Database.fromUrl(`file:${file}`).client();
    const insert = (id: string, data: string) =>
      db.execute({
        sql: `INSERT INTO records (account_id, type, id, seq, updated_at, deleted, updated_by_device, data)
              VALUES (1, 'task', ?, 1, 1, 0, 'pc', ?)`,
        args: [id, data],
      });
    await db.execute(
      `INSERT INTO accounts (id, username, username_key, password_hash, created_at, purged_seq)
       VALUES (1, 'Owner', 'owner', 'h', 1, 0)`,
    );
    await insert('a', JSON.stringify({ title: 'Overwritten-walrus' }));
    await insert('b', JSON.stringify({ title: 'Deleted-narwhal' }));
    await db.execute(`UPDATE records SET data = '{"enc":"1.k.AA=="}' WHERE id = 'a'`);
    await db.execute(`DELETE FROM records WHERE id = 'b'`);
    db.close();

    for (const name of readdirSync(dir)) {
      const bytes = readFileSync(join(dir, name)).toString('latin1');
      expect(bytes, name).not.toContain('walrus');
      expect(bytes, name).not.toContain('narwhal');
    }
  });
});
