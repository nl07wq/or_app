import { DatabaseSync } from 'node:sqlite';
import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';

const source = readFileSync(new URL('../src/index.ts', import.meta.url), 'utf8');
const create = source.match(/`CREATE TABLE IF NOT EXISTS native_reminder_handoff [\s\S]+?`/)[0].slice(1, -1);
const filter = source.match(/`\s*SELECT subscriptions\.\* FROM subscriptions[\s\S]+?\)`/)[0].slice(1, -1);

test('only the acknowledged installation and exact trigger are suppressed', () => {
  const db = new DatabaseSync(':memory:');
  try {
    db.exec(create);
    db.exec("CREATE TABLE subscriptions (installation_id TEXT PRIMARY KEY); INSERT INTO subscriptions VALUES ('iphone'), ('tablet')");
    const recipients = (projection, trigger) =>
      db.prepare(filter).all(projection, trigger).map(row => row.installation_id);
    expect(recipients('schedule:id', 100)).toEqual(['iphone', 'tablet']);
    db.prepare('INSERT INTO native_reminder_handoff VALUES (?, ?, ?)').run('iphone', 'schedule:id', 100);
    expect(recipients('schedule:id', 100)).toEqual(['tablet']);
    expect(recipients('schedule:id', 200)).toEqual(['iphone', 'tablet']);
    expect(recipients('reminder:id', 100)).toEqual(['iphone', 'tablet']);
    db.prepare('DELETE FROM native_reminder_handoff WHERE installation_id=? AND projection_id=?').run('iphone', 'schedule:id');
    expect(recipients('schedule:id', 100)).toEqual(['iphone', 'tablet']);
  } finally {
    db.close();
  }
});
