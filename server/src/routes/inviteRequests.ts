import { Hono } from 'hono';

import { countRequest } from '../auth/requestLimit.js';
import {
  clientIp,
  readJson,
  stringField,
  type AppDeps,
  type AppEnv,
} from '../context.js';
import { ApiError, badRequest } from '../errors.js';
import { log } from '../log.js';
import { MailError } from '../mail.js';

/** Requests from one address in an hour, and from everybody in a day. */
export const maxRequestsPerAddress = 3;
export const maxRequestsPerDay = 20;
const hourMs = 60 * 60 * 1000;
const dayMs = 24 * hourMs;

/** Line breaks, control characters and marks that turn text around. */
const hidden = /[\p{Cc}\u2028\u2029\u202a-\u202e\u2066-\u2069]+/gu;

/** One plain address: nothing that could be read as several, or as a name. */
const address = /^[^\s@<>()[\]\\,;:"\p{Cc}]+@[^\s@<>()[\]\\,;:"\p{Cc}]+\.[^\s@<>()[\]\\,;:"\p{Cc}]+$/u;

/**
 * POST /auth/invite-request: someone without an account asks the server's
 * owner for an invite. The owner gets an email and answers it with an invite
 * link; nothing about the person is stored or logged here.
 */
export function inviteRequestRoutes(deps: AppDeps) {
  return new Hono<AppEnv>().post('/auth/invite-request', async (c) => {
    if (!deps.inviteRequests) {
      throw new ApiError(
        404,
        'invite_requests_off',
        "This server doesn't take invite requests.",
      );
    }
    const { mailer, to } = deps.inviteRequests;
    const body = await readJson(c);
    const name = stringField(body, 'name', { max: 60 }).replace(hidden, ' ').trim();
    const email = stringField(body, 'email', { max: 254 });
    if (!name) throw badRequest('"name" must have some text.');
    if (!address.test(email)) throw badRequest('"email" must be an email address.');

    const db = c.get('db');
    const now = deps.now();
    const count = (key: string, max: number, windowMs: number) =>
      countRequest(db, `invite-request:${key}`, now, max, windowMs);
    // Its own address first, so that one sender can't use up everybody's.
    const waitMs =
      (await count(`ip:${clientIp(c)}`, maxRequestsPerAddress, hourMs)) ||
      (await count('all', maxRequestsPerDay, dayMs));
    if (waitMs > 0) {
      throw new ApiError(429, 'rate_limited', 'Too many invite requests.', {
        'Retry-After': String(Math.ceil(waitMs / 1000)),
      });
    }

    try {
      await mailer.send({ to, replyTo: email, ...requestMail(name, email) });
    } catch (error) {
      log('error', 'invite_request_failed', {
        reason: error instanceof MailError ? error.reason : 'unknown',
      });
      throw new ApiError(502, 'email_failed', "The request couldn't be sent.");
    }
    log('info', 'invite_requested');
    return c.json({}, 202);
  });
}

/** What the owner reads. */
function requestMail(name: string, email: string) {
  return {
    subject: `Taskwise: ${name} asks for an invite`,
    text: `${name} (${email}) asks for an account on your Taskwise server.

To invite them:
1. In Taskwise, open Settings → Sync → People and choose "Invite someone".
2. Choose "Copy link".
3. Reply to this email and paste the link. Your reply goes to ${email}.

Anyone can type any name and address, so check that it's really them. If you don't know them, do nothing: nobody gets an account without a link from you.
`,
  };
}
