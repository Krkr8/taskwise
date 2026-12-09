import { AwsClient } from 'aws4fetch';

/** A presigned upload: PUT the bytes to [url] with exactly these [headers]. */
export interface SignedUpload {
  readonly url: string;
  readonly headers: Readonly<Record<string, string>>;
}

/**
 * Where photo bytes live (S3: Cloudflare R2 in production, MinIO in tests).
 * The keys stay on the server; devices only get short-lived links.
 */
export interface PhotoStorage {
  /** A link to upload exactly [size] bytes to [key], for [seconds]. */
  uploadUrl(key: string, size: number, seconds: number): Promise<SignedUpload>;
  /** A link to download [key], for [seconds]. */
  downloadUrl(key: string, seconds: number): Promise<string>;
  /** Deletes [key]; a key that isn't there counts as deleted. */
  remove(key: string): Promise<void>;
}

export interface S3Settings {
  /** For R2: `https://<account id>.r2.cloudflarestorage.com`. */
  readonly endpoint: string;
  readonly bucket: string;
  readonly accessKeyId: string;
  readonly secretAccessKey: string;
  /** `auto` on R2. */
  readonly region: string;
}

/** [PhotoStorage] on any S3 service, with path-style addresses. */
export class S3PhotoStorage implements PhotoStorage {
  constructor(private readonly settings: S3Settings) {
    this.client = new AwsClient({
      accessKeyId: settings.accessKeyId,
      secretAccessKey: settings.secretAccessKey,
      service: 's3',
      region: settings.region,
      retries: 1,
    });
  }

  private readonly client: AwsClient;

  private objectUrl(key: string, seconds?: number): string {
    const path = key.split('/').map(encodeURIComponent).join('/');
    const url = new URL(`${this.settings.endpoint}/${encodeURIComponent(this.settings.bucket)}/${path}`);
    if (seconds !== undefined) url.searchParams.set('X-Amz-Expires', String(seconds));
    return url.toString();
  }

  async uploadUrl(key: string, size: number, seconds: number): Promise<SignedUpload> {
    // The length is signed, so the link can't upload more than was counted.
    const headers = { 'content-length': String(size) };
    const signed = await this.client.sign(this.objectUrl(key, seconds), {
      method: 'PUT',
      headers,
      aws: { signQuery: true, allHeaders: true },
    });
    return { url: signed.url, headers };
  }

  async downloadUrl(key: string, seconds: number): Promise<string> {
    const signed = await this.client.sign(this.objectUrl(key, seconds), {
      method: 'GET',
      aws: { signQuery: true },
    });
    return signed.url;
  }

  async remove(key: string): Promise<void> {
    const response = await this.client.fetch(this.objectUrl(key), { method: 'DELETE' });
    // S3 answers 204 whether or not the key was there.
    if (!response.ok && response.status !== 404) {
      throw new Error(`Storage answered ${response.status} to a delete`);
    }
  }
}
