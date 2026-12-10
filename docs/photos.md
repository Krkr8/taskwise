# Photos

Since 1.11.0 a list item can have its own photo: a poster, a cover. You add it on the item's page with **Add a photo**. Each photo is made 600 pixels wide and at most 80 KB on your device before it's uploaded, with a small thumbnail for the lists (about 4 KB), and it shows on every device you sign in to. Lists download only the thumbnails; the full photo comes when you open the item. Pictures over 50 megapixels can't be added (save a smaller copy first).

- **Your photo space:** each account has 250 MB by default, about 3,000 posters. The item page shows how much is used. Changing a photo works even when the space is nearly full: the old one is kept until the new one is up, and comes back if the new one doesn't fit.
- **Encryption:** if you use encryption, a photo is locked on your device before it leaves it, like your tasks. The server stores only the locked copy. A device that doesn't have your encryption key shows a lock instead of the photo.
- **Backups:** the backup file (Settings → Backup) doesn't contain photos. They stay on the server.
- **Deleting:** removing a photo, or deleting its item, frees its space. A deleted item's photo stays for 10 minutes, so **Undo** brings it back.

The photos aren't stored in the server's database: they go to **S3 storage**. The maintainer's server uses Cloudflare R2. If you run your own server, you can use R2 or any other S3 storage. Without it, the server works as before and the apps don't show the photo button.

## Set up Cloudflare R2 (for the person who runs the server)

R2 is free up to 10 GB of storage, with no charge for downloads. Cloudflare asks for a card before it turns R2 on, even for the free plan.

1. **Make an account** at [dash.cloudflare.com](https://dash.cloudflare.com/sign-up) (or sign in).
2. In the menu, open **R2 Object Storage**. Choose **Purchase R2 Plan** (the free plan) and add a card when asked.
3. **Make a bucket:** **Create bucket**, name it `taskwise-photos`, location **Automatic**, then **Create bucket**.
4. **Let the web app use it (CORS):** open the bucket → **Settings** → **CORS Policy** → **Add CORS policy**. Paste this, with your web app's address instead of the example (no slash at the end), and save:

   ```json
   [
     {
       "AllowedOrigins": ["https://your-site.vercel.app"],
       "AllowedMethods": ["GET", "PUT"],
       "AllowedHeaders": ["content-type"],
       "MaxAgeSeconds": 86400
     }
   ]
   ```

   The Windows, Linux and Android apps don't need this; browsers do.
5. **Make a key:** go back to **R2 Object Storage** → **Manage API tokens** (on the right) → **Create API token** (an *Account* API token is fine).
   - Name: `taskwise-server`.
   - Permissions: **Object Read & Write**.
   - Specify bucket: **Apply to specific buckets only** → `taskwise-photos`.
   - **Create API Token**.

   The next page shows the **Access Key ID**, the **Secret Access Key** and the **endpoint** (`https://<account id>.r2.cloudflarestorage.com`). Copy all three now: the secret is shown only once.
6. **Give them to the server.** These are environment variables, like the others (see [self-hosting.md](self-hosting.md)):

   | Name | What it is |
   |---|---|
   | `PHOTOS_S3_ENDPOINT` | The endpoint from step 5, e.g. `https://0123abcd….r2.cloudflarestorage.com` (without the bucket's name). |
   | `PHOTOS_S3_BUCKET` | `taskwise-photos` |
   | `PHOTOS_S3_ACCESS_KEY_ID` | The Access Key ID. |
   | `PHOTOS_S3_SECRET_ACCESS_KEY` | The Secret Access Key. Keep it secret. |
   | `PHOTOS_S3_REGION` | Optional. `auto` for R2 (the default). |
   | `PHOTO_QUOTA_MB` | Optional. Each account's space in MB. Default `250`. |

   **On Vercel:** the server project → **Settings → Environment Variables**, then **Deployments → ⋯ → Redeploy**. **With Docker or Node:** add them to the env file and restart.
7. **Check it:** in Taskwise, open a series or a film. **Add a photo** should be there.

If the free 10 GB isn't enough for everyone, set `PHOTO_QUOTA_MB` lower, or allow fewer accounts with `MAX_ACCOUNTS`.

## Other S3 storage

Any S3 service works the same way (Backblaze B2, MinIO, SeaweedFS, AWS S3). Set `PHOTOS_S3_ENDPOINT` to its address, set `PHOTOS_S3_REGION` to its region when it needs one, and allow `GET` and `PUT` with the `content-type` header from your web app's address in its CORS settings.

To check that the storage refuses what it should (changed links, links that ran out, other file types, other websites), run the server's live storage test against it: `cd server && S3_LIVE_ENDPOINT=… S3_LIVE_BUCKET=… S3_LIVE_KEY_ID=… S3_LIVE_SECRET=… S3_LIVE_ORIGIN=<your web app's address> npx vitest run test/s3-live.test.ts` (it uses `security-test/` in the bucket and cleans up). The server uses path-style addresses (`<endpoint>/<bucket>/<key>`).

---

<div dir="rtl">

# الصور

منذ الإصدار 1.11.0 يمكنك إضافة صورة خاصة بك إلى أي عنصر في قوائمك، مثل ملصق مسلسل أو غلاف كتاب. افتح صفحة العنصر واختر **أضف صورة**.

- **الحجم:** تُصغَّر كل صورة على جهازك إلى عرض 600 بكسل وحجم لا يتجاوز 80 كيلوبايت، مع صورة مصغّرة للقوائم (نحو 4 كيلوبايت). لا تُقبل الصور التي تزيد على 50 ميغابكسل.
- **مساحة صورك:** 250 ميغابايت لكل حساب، أي نحو 3000 ملصق. تغيير الصورة ممكن حتى لو امتلأت المساحة تقريبًا: تبقى القديمة حتى تُرفع الجديدة، وتعود إن لم تتّسع الجديدة.
- **التشفير:** إذا كنت تستخدم التشفير، تُقفل الصورة على جهازك قبل رفعها، فلا يرى الخادم إلا نسخة مقفلة.
- **النسخ الاحتياطية:** ملف النسخة الاحتياطية لا يحتوي على الصور، فهي تبقى على الخادم.
- **الحذف:** حذف الصورة أو حذف عنصرها يحرّر مساحتها. صورة العنصر المحذوف تبقى 10 دقائق، فيعيدها **تراجع**.

</div>
