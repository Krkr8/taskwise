import type { z } from 'zod';

import type { AccountRecords } from '../account_records.js';

/** What a connector can do, as Claude sees it. */
export interface Tool {
  readonly name: string;
  readonly title: string;
  readonly description: string;
  /** Changes nothing; only these are offered to a read-only connection. */
  readonly readOnly: boolean;
  /** Changes or removes something that was there (not just adds). */
  readonly destructive: boolean;
  readonly input: z.ZodObject;
  /** Never gets the database or an account id: only the person's own records. */
  readonly run: (records: AccountRecords, input: never) => Promise<object>;
}

/** Ties [Tool.run]'s input to its schema. */
export function tool<S extends z.ZodObject>(
  definition: Omit<Tool, 'input' | 'run'> & {
    input: S;
    run: (records: AccountRecords, input: z.infer<S>) => Promise<object>;
  },
): Tool {
  return definition;
}
