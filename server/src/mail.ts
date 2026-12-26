/** Sending email (only the owner's invite requests use it). */
export interface Mail {
  readonly to: string;
  readonly subject: string;
  readonly text: string;
  /** Where the reader's Reply goes. */
  readonly replyTo: string;
}

export interface Mailer {
  /** Throws [MailError] if the service doesn't take it. */
  send(mail: Mail): Promise<void>;
}

/** A failed send. The message never holds an address or the text. */
export class MailError extends Error {
  constructor(readonly reason: string) {
    super(`The email wasn't sent: ${reason}.`);
    this.name = 'MailError';
  }
}

/**
 * Resend's sender for accounts without a domain of their own. It delivers
 * only to the address of the Resend account itself, which is all this needs.
 */
export const defaultFrom = 'Taskwise <onboarding@resend.dev>';

const timeoutMs = 10_000;

/** Sends through Resend (https://resend.com/docs/api-reference/emails/send-email). */
export class ResendMailer implements Mailer {
  constructor(
    private readonly apiKey: string,
    private readonly from: string = defaultFrom,
    /** Tests pass their own. */
    private readonly fetcher: typeof fetch = fetch,
  ) {}

  async send({ to, subject, text, replyTo }: Mail): Promise<void> {
    let response: Response;
    try {
      response = await this.fetcher('https://api.resend.com/emails', {
        method: 'POST',
        headers: {
          authorization: `Bearer ${this.apiKey}`,
          'content-type': 'application/json',
        },
        body: JSON.stringify({ from: this.from, to, subject, text, reply_to: replyTo }),
        signal: AbortSignal.timeout(timeoutMs),
      });
    } catch {
      throw new MailError('no answer');
    }
    // The body can repeat the addresses, so only the status is kept.
    if (!response.ok) throw new MailError(`status ${response.status}`);
  }
}
