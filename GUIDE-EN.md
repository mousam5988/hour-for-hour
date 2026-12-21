# Hour for Hour (ساعة بساعة) — Deployment & Operations Guide

A skill-exchange community where members trade **hours, not money**. One hour of any skill equals one hour of any other.
This guide takes you from the downloaded folder to a live app on members' phones. No coding is needed: you edit one settings file and copy-paste in a few dashboards.

> **Time needed:** about 1–2 hours the first time. **Cost:** can start at $0 (free plans), plus an optional domain name.

---

## 1. What's in the folder

| File | What it is | Do you edit it? |
|---|---|---|
| `index.html` | The whole app (Arabic + English, phone-first) | No (optional styling only) |
| `config.js` | Your settings: Supabase address and key, sign-in method (WhatsApp / email), app name, support contacts | **Yes, once** |
| `supabase/schema.sql` | The database: tables, security rules, hour-transfer logic | No: you paste it into Supabase |
| `manifest.webmanifest`, `sw.js`, `icons/` | Let members install the app on their phone home screen | No |
| `GUIDE-EN.md`, `GUIDE-AR.md` | This guide, in English and Arabic | — |

## 2. Try it first (2 minutes, no setup)

1. Double-click `index.html`. It opens in your browser in **demo mode** (dark bar at the top).
2. Sign in with any WhatsApp number or email. The code is **123456**.
3. Fill in your profile, then tap **"Approve myself (demo only)"**.
4. Try everything: request a service, offer help, confirm, rate, check your hours, post a listing. In the demo, other members reply automatically after a few seconds.
5. You are the coordinator in the demo: open **Account → Coordinator panel**.

The demo stores fake data in your browser only. **Restart the demo** in the top bar wipes it.

## 3. How it works

```mermaid
flowchart LR
  A[Member signs up<br/>WhatsApp or email code] --> B[Fills profile<br/>accepts rules]
  B --> C{Coordinator<br/>approves?}
  C -- yes --> D[Gets welcome hours<br/>default 3]
  C -- no --> X[Stays pending /<br/>suspended]
  D --> E[Posts an offer or a request]
  E --> F[Another member requests /<br/>offers help]
  F --> G{Other side<br/>accepts?}
  G -- no --> H[Declined: nothing moves]
  G -- yes --> I[Receiver's hours HELD<br/>contacts unlocked]
  I --> J[Service happens]
  J --> K{Receiver confirms?}
  K -- yes --> L[Hours move to provider<br/>both rate each other]
  K -- problem --> M[Dispute → coordinator<br/>pays provider or refunds]
  I -- provider cancels --> N[Hours returned to receiver]
```

**Built-in protections**

| Protection | How |
|---|---|
| Nobody can edit balances | Hours only move through database functions; members have no write access to balances |
| Phone numbers stay private | Shown only to the other person in an *agreed* exchange, and to coordinators |
| No free riding | The receiver's hours are held when the exchange is accepted, before the service happens |
| No "receive then cancel" | After acceptance, only the provider can cancel; the receiver must raise a dispute |
| Fake accounts | Every member is approved by hand; welcome hours are only given on approval |
| Rules | Members must accept the rules; listings carry a "not allowed" notice; anyone can report a listing |

---

## 4. Going live, step by step

### What you need before starting
- An email address for your Supabase account (free).
- A free hosting account: **GitHub Pages** (Step 5 has exact steps), **Netlify**, or **Cloudflare Pages**.
- A way to send sign-in codes. Choose one or both:
  - **WhatsApp** (Step 3f): a **Twilio** account and a WhatsApp Business sender. You pay Twilio a small fee per successful sign-in, plus Meta's WhatsApp fee. Usually needs a phone number that isn't already used in the WhatsApp app.
  - **Email** (Steps 3c–3d): an email-sending service (SMTP). Brevo and Resend both have free plans.
  - Tip: launch with **email** (free, ready in an hour). Add **WhatsApp** while Meta reviews your sender, then keep email as a backup.
- Recommended: your own domain (e.g. `saabisaa.com`), so sign-in emails don't land in spam.

### Step 1 — Create the Supabase project (5 min)
1. Go to **supabase.com** → sign up → **New project**.
2. Name it (e.g. `hour-for-hour`), set a strong database password (save it somewhere safe), and pick the **region closest to your members** (a European region is usually closest to Egypt).
3. Wait until the project is ready.

### Step 2 — Create the database (2 min)
1. In the project: **SQL Editor → New query**.
2. Open `supabase/schema.sql` from the folder, copy **everything**, paste it, and click **Run**.
3. You should see "Success". Run it **once** on a new project.

### Step 3 — Sign-in settings (15–30 min)

**3a. Email sign-in** is on by default: **Authentication → Sign In / Providers → Email** should be enabled.

**3b. Your site address.** After Step 5 you will have a URL such as `https://your-site.netlify.app`. Then go to **Authentication → URL Configuration**:
- **Site URL:** your site address
- **Redirect URLs:** add the same address (also add your custom domain later, if you use one)

**3c. Custom SMTP — required.** Supabase's built-in email server is for testing only: it only sends to members of your own Supabase team, with a very low hourly limit. Real members will **not** receive codes until you connect your own provider.
1. Create a free account at an email provider such as **Brevo** or **Resend**, verify your sender (best: an address on your own domain, such as `no-reply@yourdomain.com`), and get the SMTP host, port, username and password.
2. In Supabase: **Authentication → Emails → SMTP Settings → Enable custom SMTP**, and fill in those details plus the sender name (e.g. "ساعة بساعة").
3. Turn off "link tracking" in your email provider if it has it: it can break sign-in links.

**3d. Make the email contain a code.** By default Supabase emails a link. The app works with both, but a **code** is more reliable on phones. Go to **Authentication → Emails → Templates** and edit **both "Magic link" and "Confirm sign up"**. Replace the body with:

```html
<div dir="rtl" style="font-family:Arial,sans-serif">
  <h2>كود الدخول</h2>
  <p style="font-size:30px;font-weight:bold;letter-spacing:6px;direction:ltr">{{ .Token }}</p>
  <p>اكتب الكود ده في التطبيق. أو <a href="{{ .ConfirmationURL }}">دوس هنا للدخول</a> من نفس الجهاز.</p>
</div>
<hr>
<div dir="ltr" style="font-family:Arial,sans-serif">
  <h2>Your sign-in code</h2>
  <p>Enter the code above in the app, or <a href="{{ .ConfirmationURL }}">tap here to sign in</a> on the same device.</p>
  <p style="color:#777">If you didn't ask for this, ignore this email.</p>
</div>
```
Suggested subject for both: `كود الدخول · Your sign-in code`

**3e. Rate limits (optional).** In **Authentication → Rate Limits** you can raise the number of sign-in emails per hour before a big launch.

**3f. WhatsApp codes (optional, recommended for Egypt).** Supabase sends WhatsApp codes only through **Twilio** or **Twilio Verify**. Members receive a WhatsApp message with a code and a copy button.
1. **Twilio account:** sign up at twilio.com and upgrade from the free trial (add a payment method). WhatsApp in production needs a paid account.
2. **WhatsApp sender:** Twilio Console → **Messaging → Senders → WhatsApp senders → Create**. Follow the steps that connect a Meta (Facebook) Business account. Use a phone number you control that isn't active in the WhatsApp app. Set the display name to your app's name (e.g. "ساعة بساعة"): Meta reviews it, which can take a few days.
3. **Verify service:** Twilio Console → **Verify → Services → Create new**. Name it after your app, switch on the **WhatsApp** channel, and pick the sender from step 2. Copy the **Service SID** (starts with `VA`).
4. **Account keys:** on the Twilio Console home page, copy the **Account SID** (starts with `AC`) and **Auth Token**.
5. **Supabase:** **Authentication → Sign In / Providers → Phone** → enable → SMS provider **Twilio Verify** → paste Account SID, Auth Token and Verify Service SID → **Save**.
6. **App:** in `config.js` set `SIGN_IN_METHODS: ['whatsapp', 'email']`, or `['whatsapp']` for WhatsApp only. (With WhatsApp only, you can skip Steps 3c–3d.)
7. **Test with your own number first.** Make sure the code arrives **on WhatsApp**, not as an SMS. One developer reported Supabase sending an SMS even though WhatsApp was set. If that happens, check the Verify service's WhatsApp channel and contact Supabase support.

Cost: Twilio lists Verify WhatsApp at about **$0.05 per successful sign-in, plus Meta's WhatsApp fee**. Egypt has its own Meta rate, so check Meta's current rate card. Members only need a new code when they sign out or change phones.

### Step 4 — Connect the app to your database (3 min)
1. In Supabase, go to **Project Settings → API Keys**. Copy the **Publishable key** (starts with `sb_publishable_`). If you only see legacy keys, copy **anon public**; or click **Create new API keys** to get a publishable one (Supabase is retiring the legacy keys).
2. Copy the **Project URL** (`https://xxxx.supabase.co`), shown in Project Settings or in the **Connect** dialog.
3. Open `config.js` in any text editor (Notepad, TextEdit) and fill in:
```js
SUPABASE_URL: 'https://xxxx.supabase.co',
SUPABASE_KEY: 'sb_publishable_xxxxxxxx',
SIGN_IN_METHODS: ['email'],          // ['whatsapp','email'] once Step 3f is done
SUPPORT_WHATSAPP: '201001234567',    // optional, digits only
SUPPORT_EMAIL: 'hello@yourdomain.com' // optional
```
4. Save. ⚠️ **Never** put the *secret* / *service_role* key in this file. The publishable key is designed to be public; your data is protected by the database rules.

### Step 5 — Put the app online and get your shareable link (10 min)

There is no link until you upload the files. Your link is created by the host. With **GitHub Pages** it will look like:

**`https://YOUR-GITHUB-USERNAME.github.io/hour-for-hour/`**

**GitHub Pages, step by step (on a computer):**
1. Unzip `Hour-for-Hour-app.zip`. Open the `Hour-for-Hour` folder: you should see `index.html`, `config.js`, `icons`, `supabase`…
2. On github.com click **+ → New repository**. Name: `hour-for-hour`. Choose **Public** (free GitHub Pages needs a public repository). Click **Create repository**.
3. On the new page click **uploading an existing file**. Select **everything inside** the `Hour-for-Hour` folder (not the folder itself) and drag it onto the page. `index.html` must sit at the top level of the repository.
4. Scroll down and click **Commit changes**.
5. Go to **Settings → Pages**. Under **Build and deployment**: Source **Deploy from a branch**, Branch **main**, folder **/ (root)** → **Save**.
6. Wait 1–3 minutes and refresh that page. GitHub shows **"Your site is live at …"**. That is your shareable link.

Notes:
- If you already have a personal site at `USERNAME.github.io`, it isn't affected. The app lives at its own path, `/hour-for-hour/`.
- Until `config.js` has your Supabase details, the link opens the **demo**, which is fine to show people the idea.
- To update later: open the repository → **Add file → Upload files** → drag the changed files → **Commit**. The site updates in a minute or two.
- The publishable key in `config.js` is meant to be public, so a public repository is fine. Never upload the secret key.

**Other hosts**

| Option | Steps | Your link looks like |
|---|---|---|
| **Netlify Drop** | Go to `app.netlify.com/drop`, drag the whole folder, sign up to keep it | `https://xyz.netlify.app` |
| **Cloudflare Pages** | **Workers & Pages → Create → Pages → Upload assets** | `https://name.pages.dev` |

All three give you **https**, which the app needs. Then go back to **Step 3b** and put the link in Supabase's Site URL and Redirect URLs.

**Custom domain (optional):** in GitHub, **Settings → Pages → Custom domain**. Update your domain's DNS as shown, then add the new address to Supabase too.

### Step 6 — Make yourself the coordinator (2 min)
1. Open your live site and **sign in** (WhatsApp or email). Fill in the profile; you'll land on "Your request reached the coordinator".
2. In Supabase **SQL Editor**, run one of these, with the number or email you signed in with:
```sql
select public.bootstrap_admin('01012345678');
select public.bootstrap_admin('you@example.com');
```
3. In the app, tap **Refresh**. You're now the coordinator, with the welcome hours, and **Account → Coordinator panel** appears.
Run the same line for any trusted person you want as an extra coordinator (after they sign in once).

### Step 7 — Test before inviting people (10 min)
Use a second email (a friend's, or another account of yours) on a second phone:
- [ ] Second account signs up, and you see it under **Coordinator panel → Members → Pending**
- [ ] You approve it, and it gets 3 hours
- [ ] It posts an offer; you request it; it accepts
- [ ] Both of you see **Contact**, and WhatsApp opens with the right number
- [ ] You tap **Service done**, and the hours move (check **Hours** on both sides)
- [ ] Rating works; **Report** reaches **Coordinator panel → Reports**
- [ ] Switching language (EN / ع) works; signing out and back in works
- [ ] The app installs on Android and iPhone (Step 8)

### Step 8 — Install on phones
- **Android (Chrome):** open the site → menu ⋮ → **Install app** / **Add to Home screen**.
- **iPhone (Safari):** open the site → **Share** → **Add to Home Screen**.

It then opens full-screen like a normal app, with its own icon.

---

## 5. Running the community (coordinator's routine)

| How often | Task | Where |
|---|---|---|
| Daily | Approve or reject new members (call them if unsure) | Coordinator panel → Members → Pending |
| Daily | Resolve disputes: call both sides, then **pay provider** or **refund receiver** | Coordinator panel → Disputes |
| Weekly | Review reports; hide listings that break the rules | Coordinator panel → Reports |
| Weekly | Check the numbers: active members, exchanges, hours | Coordinator panel → Overview |
| As needed | Give hours for volunteering, or correct a mistake | Members → **Adjust hours** (always with a reason) |
| Monthly | Back up data (see below) | Supabase |

**Useful SQL** (run in Supabase SQL Editor)

```sql
-- Change welcome hours for newly approved members (default 3)
update public.app_settings set welcome_hours = 2;

-- Change the maximum hours per listing (default 8) or open listings per member (default 10)
update public.app_settings set max_hours_per_exchange = 6, max_open_listings = 5;

-- Who are the coordinators?
select full_name, phone from public.profiles where is_admin;

-- Remove a coordinator
update public.profiles set is_admin = false
 where id = (select id from auth.users where email = 'person@example.com');

-- Check that the books balance (these two numbers must be equal)
select (select coalesce(sum(delta),0) from public.ledger)  as ledger_total,
       (select coalesce(sum(balance),0) from public.profiles) as balances_total;
```

**Deleting a member's data** (when someone asks): first settle any of their open exchanges (Exchanges in *Agreed* or *With coordinator* state), then go to **Authentication → Users** → find the email → **Delete user**. Their profile, listings and history are removed with them.

**Free-plan notes**
- A free Supabase project is **paused after 1 week with no activity**. An active community won't hit this. If it happens, open the dashboard and click **Resume project**.
- The free plan has **no automatic daily backups**. Once a month, use **Table Editor → each table → Export → CSV** (profiles, listings, exchanges, ledger, reviews, reports), or upgrade to Pro when the community grows.

---

## 6. Customizing

| What | Where |
|---|---|
| App name | `config.js` (`APP_NAME_AR`, `APP_NAME_EN`) and the `name` / `short_name` in `manifest.webmanifest` |
| Default language | `config.js` → `DEFAULT_LANG: 'ar'` or `'en'` |
| Colors | Top of `index.html`, the `:root{ ... }` block (`--teal` is the main color) |
| Texts, rules, privacy wording | In `index.html`: the `I18N` block (buttons and messages) and the `HELP` block (help page), both languages |
| Categories | Both places: the `CATS` list in `index.html` plus a `cat_xxx` label in each language, **and** the `category in (...)` list in `schema.sql` |

**After you change files:** upload the folder again. If phones keep showing the old version, open `sw.js`, change `skillbank-v1` to `skillbank-v2`, and upload again.

---

## 7. Troubleshooting

| Problem | Likely cause | Fix |
|---|---|---|
| The dark "Demo version" bar still shows on the live site | `config.js` is empty or wasn't uploaded | Fill in Step 4, upload again, then refresh (pull down / Ctrl+Shift+R) |
| Members don't get the email | Custom SMTP not set up (Step 3c), or the email went to spam | Set up SMTP; use a sender on your own domain; ask members to check spam |
| "WhatsApp sign-in isn't switched on yet" | Phone provider not enabled in Supabase | Finish Step 3f, or set `SIGN_IN_METHODS: ['email']` |
| "We couldn't send a WhatsApp message" | Sender not approved yet, wrong Twilio keys, or the number has no WhatsApp | Check the sender status in Twilio and the keys in Supabase; members can use email meanwhile |
| The code arrives as SMS, not WhatsApp | WhatsApp channel not active on the Verify service | Check Twilio → Verify → your service → WhatsApp; contact Supabase support if it persists |
| GitHub link shows "404" | Files are inside a sub-folder, or Pages isn't switched on | `index.html` must be at the top of the repository; check Settings → Pages |
| "Too many attempts" | Sign-in rate limit | Wait a minute; raise limits in Authentication → Rate Limits |
| Code says wrong or expired | Old code, or a newer code was requested | Use the newest email; codes expire after about an hour |
| The link in the email opens the app but doesn't sign in | Opened on a different device or browser than the one that requested it | Type the code instead; check Step 3b URLs |
| "Supabase settings are wrong" or a network error | Typo in URL or key | Re-copy both from Supabase (Step 4) |
| Stuck on "Your request reached the coordinator" | Not approved yet | Coordinator approves under Members → Pending; member taps **Refresh** |
| A coordinator can't see the panel | They're not marked as admin | Run `bootstrap_admin('their number or email')` |
| Errors right after running SQL | The schema was run twice on an old project, or partly | Best: new project, run `schema.sql` once |

---

## 8. Privacy and legal (read this)

- The app collects: email, name, mobile number, area, skills, listings, exchange history and ratings. The Help page tells members this, and who can see what.
- Egypt has a Personal Data Protection Law (No. 151 of 2020). The app is designed to share as little as possible, but **I'm not a lawyer**: before a public launch, have someone qualified review your privacy text and how you handle data, especially if you register an entity or partner with an organisation.
- Keep the platform about practical services. The rules forbid political activity, medical treatment, legal representation and handling money; coordinators should enforce this consistently.
- Hours are **not money**: don't let anyone sell or buy them. This keeps the community a mutual-aid network, not a currency.

## 9. Later upgrades (not needed to launch)

| Idea | What it takes |
|---|---|
| Listing in Google Play / App Store | Wrap the site with PWABuilder (pwabuilder.com) or Capacitor; store developer accounts |
| Notifications ("you have a new request") | Web push or WhatsApp Business messages: a developer task |
| Paid "income bridge" track | A separate section for paid gigs, kept apart from hours |
