import { afterEach, describe, expect, it, vi } from 'vitest';

import { configFromEnv } from '../src/config.js';
import { Database } from '../src/db/client.js';
import { defaultFrom, MailError, ResendMailer, type Mail } from '../src/mail.js';
import { NoopScheduler } from '../src/push/due.js';
import { maxRequestsPerAddress, maxRequestsPerDay } from '../src/routes/inviteRequests.js';
import { appFromConfig } from '../src/wiring.js';
import { testApp } from './helpers.js';

const owner = 'owner@example.com';
const hourMs = 60 * 60 * 1000;

async function withMail({ fails = false } = {}) {
  const sent: Mail[] = [];
  const t = await testApp(undefined, {
    inviteRequests: {
      to: owner,
      mailer: {
        send: async (mail) => {
          if (fails) throw new MailError('status 403');
          sent.push(mail);
        },
      },
    },
  });
  const ask = (body: unknown, ip = '198.51.100.1') =>
    t.request('POST', '/auth/invite-request', {
      body,
      headers: { 'x-forwarded-for': ip },
    });
  return { ...t, sent, ask };
}

const sam = { name: 'Sam Doe', email: 'sam@example.org' };

afterEach(() => {
  vi.restoreAllMocks();
});

describe('asking for an invite', () => {
  it('emails the owner, whose reply goes to the person', async () => {
    const t = await withMail();
    const response = await t.ask({ name: '  Sam Doe ', email: ' sam@example.org ' });
    expect(response.status).toBe(202);
    expect(response.body).toEqual({});
    expect(t.sent).toHaveLength(1);
    expect(t.sent[0]).toMatchObject({
      to: owner,
      replyTo: 'sam@example.org',
      subject: 'Taskwise: Sam Doe asks for an invite',
    });
    expect(t.sent[0]!.text).toContain('Sam Doe (sam@example.org)');
  });

  it('answers 404 when the server has no mail settings', async () => {
    const t = await testApp();
    const response = await t.request('POST', '/auth/invite-request', { body: sam });
    expect(response.status).toBe(404);
    expect(response.body.error.code).toBe('invite_requests_off');
  });

  it('keeps nothing about the person, in the database or the log', async () => {
    const lines: string[] = [];
    vi.spyOn(console, 'log').mockImplementation((line: string) => void lines.push(line));
    const t = await withMail();
    await t.ask(sam);
    const rows = await t.db.execute('SELECT * FROM login_attempts');
    const accounts = await t.db.execute('SELECT * FROM accounts');
    expect(accounts.rows).toHaveLength(0);
    expect(lines.join()).toContain('invite_requested');
    for (const text of [JSON.stringify(rows.rows), lines.join()]) {
      expect(text).not.toMatch(/sam|doe|example/i);
    }
  });

  it('keeps the name on one line', async () => {
    const t = await withMail();
    await t.ask({ ...sam, name: 'Sam\r\nBcc: all@example.org\u202e' });
    expect(t.sent[0]!.subject).toBe('Taskwise: Sam Bcc: all@example.org asks for an invite');
  });

  it('refuses a missing name and anything but one plain address', async () => {
    const t = await withMail();
    const bad = [
      {},
      { name: 'Sam' },
      { email: sam.email },
      { ...sam, name: '   ' },
      { ...sam, name: '\u202e' },
      { ...sam, name: 'x'.repeat(61) },
      ...[
        'sam',
        'sam@example',
        '@example.org',
        'sam@example.org, all@example.org',
        'Sam <sam@example.org>',
        'sam@example.org\nBcc: all@example.org',
        `${'x'.repeat(250)}@example.org`,
      ].map((email) => ({ ...sam, email })),
    ];
    for (const body of bad) {
      const response = await t.ask(body);
      expect(response.status, JSON.stringify(body)).toBe(400);
    }
    expect(t.sent).toHaveLength(0);
    // None of them used up the limit.
    expect((await t.ask(sam)).status).toBe(202);
  });

  it('says so when the email could not be sent, without the reason', async () => {
    const error = vi.spyOn(console, 'error').mockImplementation(() => {});
    const t = await withMail({ fails: true });
    const response = await t.ask(sam);
    expect(response.status).toBe(502);
    expect(response.body.error.code).toBe('email_failed');
    expect(JSON.stringify(response.body)).not.toContain('403');
    expect(String(error.mock.calls[0]![0])).toContain('status 403');
  });
});

describe('the limits', () => {
  it('per address, for an hour', async () => {
    const t = await withMail();
    for (let i = 0; i < maxRequestsPerAddress; i++) {
      expect((await t.ask(sam)).status).toBe(202);
    }
    const refused = await t.ask(sam);
    expect(refused.status).toBe(429);
    expect(refused.body.error.code).toBe('rate_limited');
    expect(Number(refused.headers.get('retry-after'))).toBe(hourMs / 1000);
    expect((await t.ask(sam, '198.51.100.2')).status).toBe(202);
    t.clock.now += hourMs;
    expect((await t.ask(sam)).status).toBe(202);
  });

  it('for everybody together, for a day', async () => {
    const t = await withMail();
    for (let i = 0; i < maxRequestsPerDay; i++) {
      expect((await t.ask(sam, `198.51.100.${i}`)).status).toBe(202);
    }
    expect((await t.ask(sam, '203.0.113.1')).status).toBe(429);
    expect(t.sent).toHaveLength(maxRequestsPerDay);
    t.clock.now += 24 * hourMs;
    expect((await t.ask(sam, '203.0.113.1')).status).toBe(202);
  });
});

describe('the mail settings', () => {
  const env = { RESEND_API_KEY: 're_test', INVITE_REQUESTS_TO: owner };
  const app = (values: Record<string, string>) =>
    appFromConfig(configFromEnv(values), Database.fromUrl(':memory:'), new NoopScheduler());

  it('switch the requests on only together', () => {
    expect(app({}).inviteRequests).toBeUndefined();
    expect(app({ ...env, RESEND_API_KEY: ' ' }).inviteRequests).toBeUndefined();
    expect(app({ ...env, INVITE_REQUESTS_TO: '' }).inviteRequests).toBeUndefined();
    expect(app(env).inviteRequests).toMatchObject({ to: owner });
    expect(app(env).inviteRequests?.mailer).toBeInstanceOf(ResendMailer);
  });

  it('take a sender of one’s own', () => {
    expect(configFromEnv(env).inviteRequests?.from).toBeUndefined();
    const from = 'Taskwise <invites@example.com>';
    expect(configFromEnv({ ...env, INVITE_REQUESTS_FROM: from }).inviteRequests?.from).toBe(from);
  });
});

describe('ResendMailer', () => {
  const mail: Mail = { to: owner, subject: 'Hello', text: 'Text', replyTo: sam.email };

  it('sends what Resend expects', async () => {
    const fetcher = vi.fn<typeof fetch>(async () => Response.json({ id: '1' }));
    await new ResendMailer('re_test', undefined, fetcher).send(mail);
    const [url, init] = fetcher.mock.calls[0]!;
    expect(url).toBe('https://api.resend.com/emails');
    expect(init?.method).toBe('POST');
    expect(new Headers(init?.headers).get('authorization')).toBe('Bearer re_test');
    expect(JSON.parse(String(init?.body))).toEqual({
      from: defaultFrom,
      to: owner,
      subject: 'Hello',
      text: 'Text',
      reply_to: sam.email,
    });
  });

  it('throws without repeating the answer, the key or an address', async () => {
    const refusing: typeof fetch = async () =>
      Response.json({ message: `re_test may not mail ${owner}` }, { status: 403 });
    const offline: typeof fetch = async () => {
      throw new TypeError(`fetch failed for ${owner}`);
    };
    await expect(new ResendMailer('re_test', undefined, refusing).send(mail)).rejects.toThrow(
      "The email wasn't sent: status 403.",
    );
    await expect(new ResendMailer('re_test', undefined, offline).send(mail)).rejects.toThrow(
      "The email wasn't sent: no answer.",
    );
  });
});
