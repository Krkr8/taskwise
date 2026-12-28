import { createHash } from 'node:crypto';

import { html, raw } from 'hono/html';

import type { ConnectorApp } from './clients.js';

/**
 * The connector's pages (sign-in, errors, disconnect) in English and Arabic.
 * `html` escapes everything put into it. No scripts, and the style is allowed
 * by its hash, so nothing a request carries can run.
 */

const style = `
:root{color-scheme:light dark;--bg:#f5f5f4;--card:#fff;--ink:#1c1917;--soft:#57534e;--line:#d6d3d1;--accent:#1d4ed8;--bad:#b91c1c}
@media(prefers-color-scheme:dark){:root{--bg:#1c1917;--card:#292524;--ink:#fafaf9;--soft:#d6d3d1;--line:#57534e;--accent:#93c5fd;--bad:#fca5a5}}
*{box-sizing:border-box}
body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.5 system-ui,sans-serif}
main{max-width:26rem;margin:6vh auto;padding:1.5rem;background:var(--card);border:1px solid var(--line);border-radius:12px}
h1{font-size:1.35rem;margin:0 0 .75rem}
p{margin:.6rem 0}
.soft{color:var(--soft);font-size:.92rem}
.bad{color:var(--bad);font-weight:600}
label{display:block;margin:.9rem 0 .25rem}
input[type=text],input[type=password]{width:100%;padding:.65rem;font:inherit;color:inherit;background:transparent;border:1px solid var(--line);border-radius:8px}
fieldset{border:1px solid var(--line);border-radius:8px;margin:1rem 0;padding:.4rem .9rem .7rem}
fieldset label{margin:.5rem 0}
hr{border:0;border-top:1px solid var(--line);margin:.6rem 0}
button{font:inherit;padding:.65rem 1.2rem;border-radius:8px;border:1px solid var(--line);background:transparent;color:inherit;cursor:pointer}
button.main{background:var(--accent);border-color:var(--accent);color:var(--card)}
.row{display:flex;gap:.75rem;margin-top:1.25rem}
:focus-visible{outline:3px solid var(--accent);outline-offset:2px}
bdi{unicode-bidi:isolate}
`;

const styleHash = createHash('sha256').update(style).digest('base64');

/** The headers of every page; [formTargets] are the origins its form may lead to. */
export function pageHeaders(formTargets: readonly string[] = []): Record<string, string> {
  return {
    'Cache-Control': 'no-store',
    'Referrer-Policy': 'no-referrer',
    'X-Content-Type-Options': 'nosniff',
    'X-Frame-Options': 'DENY',
    'Content-Security-Policy': [
      "default-src 'none'",
      `style-src 'sha256-${styleHash}'`,
      "base-uri 'none'",
      "frame-ancestors 'none'",
      // The redirect after signing in counts as the form's target too.
      `form-action ${["'self'", ...formTargets].join(' ')}`,
    ].join('; '),
  };
}

const english = {
  lang: 'en',
  dir: 'ltr',
  connect: 'Connect to Taskwise',
  wants: 'wants to use your Taskwise tasks. After you sign in you go back to',
  sent: 'What it reads (titles, notes, dates, categories, tags) is sent to Anthropic, which runs Claude.',
  access: 'What may it do?',
  write: 'Read and change',
  writeMore: 'See, add, edit, complete and delete tasks',
  read: 'Read only',
  readMore: 'See tasks, change nothing',
  offers: {
    lists: {
      name: 'Lists too',
      more: 'Your series, anime, films and Watch later lists: titles, progress, ratings and notes.',
    },
    semesters: {
      name: 'Semesters too',
      more: 'Your subjects, class times, attendance, grades and exams, with their notes.',
    },
    both: {
      name: 'Lists and semesters too',
      more: 'Your series, anime, films and Watch later lists (titles, progress, ratings, notes), and your semesters (subjects, class times, attendance, grades, exams, notes).',
    },
  },
  offersMore: 'What you chose above holds for this too. Without it, it only gets your tasks.',
  username: 'Username',
  password: 'Password',
  allow: 'Sign in and connect',
  cancel: 'Cancel',
  ownOnly: 'Sign in only if you started this yourself, in Claude.',
  disconnect: 'Disconnect an assistant',
  disconnectMore:
    'Sign in to end the connection between your tasks and the assistant you choose. Your tasks and your devices stay as they are.',
  disconnectButton: 'Disconnect',
  which: 'Which assistant?',
  both: 'Both',
  disconnectedClaude: 'Claude can no longer use your tasks. To connect again, add Taskwise in Claude.',
  localAi: 'Local AI',
  disconnectedLocalAi:
    'The local AI can no longer use your tasks. To connect again, start in its program.',
  disconnectedAll:
    'Claude and the local AI can no longer use your tasks. To connect again, start in the assistant.',
  wrong_password: 'Wrong username or password.',
  rate_limited: 'Too many failed tries. Try again in 15 minutes.',
  choose: 'Choose what Claude may do.',
  paused: 'This account is paused. Ask the person who runs the server.',
  removed: 'This account was removed. Ask the person who runs the server.',
  encrypted:
    'This account is encrypted, so the server cannot read its tasks, and neither can Claude. Never give your encryption key to Claude.',
  not_allowed: 'Claude is not open to this account yet. Ask the person who runs the server.',
  bad_request: 'This sign-in address is not right. Start again in Claude.',
};

export type PageTexts = typeof english;
/** What the box adds to the tasks. */
export type Offer = keyof PageTexts['offers'];
/** The messages a page can show in place of, or above, its form. */
export type PageMessage =
  | 'wrong_password'
  | 'rate_limited'
  | 'choose'
  | 'which'
  | 'paused'
  | 'removed'
  | 'encrypted'
  | 'not_allowed'
  | 'bad_request';

const arabic: PageTexts = {
  lang: 'ar',
  dir: 'rtl',
  connect: 'الربط مع Taskwise',
  wants: 'يريد استخدام مهامك في Taskwise. بعد تسجيل الدخول ستعود إلى',
  sent: 'ما يقرؤه (العناوين والملاحظات والتواريخ والفئات والوسوم) يُرسل إلى Anthropic، الشركة المشغّلة لـ Claude.',
  access: 'ما المسموح به؟',
  write: 'القراءة والتعديل',
  writeMore: 'عرض المهام وإضافتها وتعديلها وإكمالها وحذفها',
  read: 'القراءة فقط',
  readMore: 'عرض المهام دون تغيير أي شيء',
  offers: {
    lists: {
      name: 'القوائم أيضًا',
      more: 'مسلسلاتك والأنمي والأفلام وقوائم المشاهدة لاحقًا: العناوين والتقدّم والتقييمات والملاحظات.',
    },
    semesters: {
      name: 'الفصول الدراسية أيضًا',
      more: 'موادك ومواعيد المحاضرات والحضور والدرجات والامتحانات، مع ملاحظاتها.',
    },
    both: {
      name: 'القوائم والفصول الدراسية أيضًا',
      more: 'مسلسلاتك والأنمي والأفلام وقوائم المشاهدة لاحقًا (العناوين والتقدّم والتقييمات والملاحظات)، وفصولك الدراسية (المواد ومواعيد المحاضرات والحضور والدرجات والامتحانات والملاحظات).',
    },
  },
  offersMore: 'ينطبق على هذا أيضًا ما اخترته أعلاه. بدونه لا يصل إلا إلى مهامك.',
  username: 'اسم المستخدم',
  password: 'كلمة المرور',
  allow: 'تسجيل الدخول والربط',
  cancel: 'إلغاء',
  ownOnly: 'سجّل الدخول فقط إذا بدأت هذا بنفسك من Claude.',
  disconnect: 'فصل مساعد',
  disconnectMore:
    'سجّل الدخول لإنهاء الربط بين مهامك والمساعد الذي تختاره. تبقى مهامك وأجهزتك كما هي.',
  disconnectButton: 'فصل',
  which: 'أي مساعد؟',
  both: 'كلاهما',
  disconnectedClaude: 'لم يعد بإمكان Claude استخدام مهامك. للربط من جديد أضف Taskwise في Claude.',
  localAi: 'ذكاء اصطناعي محلي',
  disconnectedLocalAi:
    'لم يعد بإمكان الذكاء الاصطناعي المحلي استخدام مهامك. للربط من جديد ابدأ من برنامجه.',
  disconnectedAll:
    'لم يعد بإمكان Claude ولا الذكاء الاصطناعي المحلي استخدام مهامك. للربط من جديد ابدأ من المساعد نفسه.',
  wrong_password: 'اسم المستخدم أو كلمة المرور غير صحيحة.',
  rate_limited: 'محاولات خاطئة كثيرة. حاول مجددًا بعد 15 دقيقة.',
  choose: 'اختر ما يُسمح لـ Claude بفعله.',
  paused: 'هذا الحساب موقوف مؤقتًا. راجع الشخص الذي يدير الخادم.',
  removed: 'أُزيل هذا الحساب. راجع الشخص الذي يدير الخادم.',
  encrypted:
    'هذا الحساب مشفّر، فلا يستطيع الخادم قراءة مهامه ولا يستطيع Claude ذلك. لا تعطِ Claude مفتاح التشفير أبدًا.',
  not_allowed: 'Claude غير متاح لهذا الحساب بعد. راجع الشخص الذي يدير الخادم.',
  bad_request: 'عنوان تسجيل الدخول هذا غير صحيح. ابدأ من جديد في Claude.',
};

/**
 * What the pages say differently for a local AI bot. `sent` is true only while
 * its model runs on the person's own computer.
 */
const englishLocalAi: PageTexts = {
  ...english,
  sent: 'What it reads (titles, notes, dates, categories, tags) is sent to the local AI program on this computer, where its model runs.',
  ownOnly:
    'Sign in only if you just started this yourself, in the local AI program on this computer. Taskwise cannot check which program is really asking.',
  choose: 'Choose what the local AI may do.',
  encrypted:
    'This account is encrypted, so the server cannot read its tasks, and neither can the local AI. Never give it your encryption key.',
  not_allowed: 'The local AI is not open to this account yet. Ask the person who runs the server.',
  bad_request: 'This sign-in address is not right. Start again in the local AI program.',
};

const arabicLocalAi: PageTexts = {
  ...arabic,
  sent: 'ما يقرؤه (العناوين والملاحظات والتواريخ والفئات والوسوم) يُرسل إلى برنامج الذكاء الاصطناعي المحلي على هذا الحاسوب، حيث يعمل نموذجه.',
  ownOnly:
    'سجّل الدخول فقط إذا بدأت هذا بنفسك الآن من برنامج الذكاء الاصطناعي المحلي على هذا الحاسوب. لا يستطيع Taskwise التأكد من هوية البرنامج الذي يطلب ذلك.',
  choose: 'اختر ما يُسمح للذكاء الاصطناعي المحلي بفعله.',
  encrypted:
    'هذا الحساب مشفّر، فلا يستطيع الخادم قراءة مهامه ولا يستطيع الذكاء الاصطناعي المحلي ذلك. لا تعطه مفتاح التشفير أبدًا.',
  not_allowed: 'الذكاء الاصطناعي المحلي غير متاح لهذا الحساب بعد. راجع الشخص الذي يدير الخادم.',
  bad_request: 'عنوان تسجيل الدخول هذا غير صحيح. ابدأ من جديد في برنامج الذكاء الاصطناعي المحلي.',
};

const texts: Readonly<Record<ConnectorApp, { en: PageTexts; ar: PageTexts }>> = {
  claude: { en: english, ar: arabic },
  localAi: { en: englishLocalAi, ar: arabicLocalAi },
};

/** The words for [app]'s pages: Arabic if the browser prefers it to English. */
export function pageTexts(
  acceptLanguage: string | undefined,
  app: ConnectorApp = 'claude',
): PageTexts {
  const first = (acceptLanguage ?? '')
    .split(',')
    .map((part) => part.trim().slice(0, 2).toLowerCase())
    .find((code) => code === 'ar' || code === 'en');
  return texts[app][first === 'ar' ? 'ar' : 'en'];
}

type Markup = ReturnType<typeof html>;

function page(t: PageTexts, title: string, body: Markup): Markup {
  return html`<!doctype html>
<html lang="${t.lang}" dir="${t.dir}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>${title}</title>
<style>${raw(style)}</style>
</head>
<body><main><h1>${title}</h1>
${body}
</main></body>
</html>`;
}

const alert = (t: PageTexts, message: PageMessage | undefined) =>
  message === undefined ? '' : html`<p class="bad" role="alert">${t[message]}</p>`;

const credentials = (t: PageTexts, username: string) => html`
<label for="username">${t.username}</label>
<input id="username" name="username" type="text" value="${username}" autocomplete="username" autocapitalize="none" spellcheck="false" required>
<label for="password">${t.password}</label>
<input id="password" name="password" type="password" autocomplete="current-password" required>`;

export function signInPage(
  t: PageTexts,
  options: {
    client: string;
    redirectHost: string;
    /** The OAuth parameters, sent back with the form and checked again. */
    hidden: Readonly<Record<string, string>>;
    canWrite: boolean;
    /** What the program asks for besides the tasks. */
    offers: Offer | undefined;
    username?: string;
    /** What was chosen before, when the page is shown again. */
    access?: 'read' | 'write';
    more?: boolean;
    message?: PageMessage;
  },
): Markup {
  const { client, redirectHost, hidden, canWrite, offers, username = '', access, message } =
    options;
  const checked = (value: string) => (access === value ? raw(' checked') : '');
  return page(
    t,
    t.connect,
    html`<p><strong>${client}</strong> ${t.wants} <bdi>${redirectHost}</bdi>.</p>
<p class="soft">${t.sent}</p>
${alert(t, message)}
<form method="post" action="/oauth/authorize">
${Object.entries(hidden).map(([name, value]) => html`<input type="hidden" name="${name}" value="${value}">`)}
<fieldset><legend>${t.access}</legend>
${canWrite ? html`<label><input type="radio" name="access" value="write" required${checked('write')}> ${t.write}<br><span class="soft">${t.writeMore}</span></label>` : ''}
<label><input type="radio" name="access" value="read" required${checked('read')}> ${t.read}<br><span class="soft">${t.readMore}</span></label>
${offers ? html`<hr>
<label><input type="checkbox" name="more" value="yes"${options.more ? raw(' checked') : ''}> ${t.offers[offers].name}<br><span class="soft">${t.offers[offers].more} ${t.offersMore}</span></label>` : ''}
</fieldset>
${credentials(t, username)}
<div class="row"><button class="main" type="submit">${t.allow}</button>
<button type="submit" name="decision" value="deny" formnovalidate>${t.cancel}</button></div>
</form>
<p class="soft">${t.ownOnly}</p>`,
  );
}

export const messagePage = (t: PageTexts, message: PageMessage): Markup =>
  page(t, t.connect, html`${alert(t, message)}`);

/** What the disconnect page can end: one assistant's connections, or everyone's. */
export type Disconnect = ConnectorApp | 'all';

export const disconnectedPage = (t: PageTexts, app: Disconnect): Markup => {
  const text = {
    claude: t.disconnectedClaude,
    localAi: t.disconnectedLocalAi,
    all: t.disconnectedAll,
  }[app];
  return page(t, t.disconnect, html`<p role="status">${text}</p>`);
};

export function disconnectPage(
  t: PageTexts,
  options: { username?: string; app?: Disconnect; message?: PageMessage } = {},
): Markup {
  const choice = (app: Disconnect, name: string) =>
    html`<label><input type="radio" name="app" value="${app}" required${options.app === app ? raw(' checked') : ''}> ${name}</label>`;
  return page(
    t,
    t.disconnect,
    html`<p>${t.disconnectMore}</p>
${alert(t, options.message)}
<form method="post" action="/oauth/disconnect">
<fieldset><legend>${t.which}</legend>
${choice('claude', 'Claude')}
${choice('localAi', t.localAi)}
${choice('all', t.both)}
</fieldset>
${credentials(t, options.username ?? '')}
<div class="row"><button class="main" type="submit">${t.disconnectButton}</button></div>
</form>`,
  );
}
