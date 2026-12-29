# Email: confirmation and password reset

The game already asks Supabase to send three letters: **confirm your email**
(new accounts), **set a new password** (Forgot your password?) and **confirm
a new email** (saving a guest hero, or changing the address in Settings, Account). Supabase's own sender only delivers to
the project team, about 2 letters an hour, so both databases need a real
sender (SMTP) before players get these letters.

## 1. Make a sender (once, free)

Simplest with no domain: a new Gmail account just for the game (for example
`thornvale.game@gmail.com`) with an **app password**:

1. Make the Gmail account, turn on 2-Step Verification.
2. Google Account > Security > App passwords: make one called "Supabase".
   Copy the 16-letter password.

Gmail sends up to about 500 letters a day. When the game has its own domain,
switch to Resend or Brevo (both free tiers) with that domain for better
delivery.

## 2. Set it on both databases

Do this on the **test** database `lbtgkxpsjhgdwwnicthx` first, try it on
https://test.thornvale.pages.dev, then on the **live** database
`xziudquvqhtipdupznku` at release.

Supabase dashboard > Authentication:

- **Emails > SMTP Settings**: enable custom SMTP.
  Sender email = the Gmail address, sender name = `Thornvale`,
  host `smtp.gmail.com`, port `465`, username = the Gmail address,
  password = the app password.
- **Emails > Templates**: paste `supabase/templates/confirm.html` into
  "Confirm signup" (subject `Confirm your Thornvale email`),
  `recovery.html` into "Reset password" (subject `Set a new Thornvale password`),
  `email_change.html` into "Change email address" (subject `Confirm your new Thornvale email`).
- **Rate limits**: raise "emails sent per hour" (default 30 with custom SMTP) if needed.
- **URL Configuration**: Site URL is the site of that database
  (live: `https://thornvale.pages.dev`, test: `https://test.thornvale.pages.dev`);
  Redirect URLs must include `https://*.thornvale.pages.dev/**` and
  `https://thornvale.pages.dev/**`, or the links send players to the wrong site.
- **Sign In / Providers > Email**: turn **Confirm email** ON.

Turning Confirm email on does not lock out existing players: while it was off,
Supabase marked every account's email as confirmed. Guests are not affected.

## 3. Check

On the test site: make an account with a real email, press the button in the
letter, you land in the game logged in. Log out, Forgot your password?, press
the button in the letter, set a new password, log in with it.
Then play as a guest and save that hero in Settings, Account: the letter comes, the button in it leads back to the game, and the game asks for the
password. Until it is set, the account remembers that it has none (`no_password`) and Settings keeps its red dot.
Last, change the address of that account in Settings, Account. With **Secure email change** on (Sign In / Providers > Email) a letter goes to
both addresses and both links have to be opened; leave it on, so that somebody at a borrowed device cannot take an account away with one click.

## 4. When a letter does not arrive

Both databases send through Brevo (since v0.30.8), from the game's Gmail address. Look in this order:

1. **Supabase, Logs, Auth.** `user_repeated_signup` means the address already has an account. No letter is sent then; the game
   says so (v0.42.8).
2. **Brevo, Transactional, Email, Logs.** "Delivered" means the letter reached the mailbox. Look in the spam folder: with a
   Gmail sender Brevo sends from an address of its own (`...@<number>.brevosend.com`), and it rewrites the button's link to its
   own tracking domain, which some blockers stop. Brevo cannot switch that tracking off (checked 2026-12-28).
3. **Too late.** The link works as long as "Email OTP Expiration" says (Sign In / Providers > Email; 3600 seconds is one hour).
   Whoever is late logs in with email and password and has the letter sent again.

