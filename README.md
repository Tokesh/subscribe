# Subscribe

A small self-hosted service that emails readers when a website publishes a new post. Readers subscribe with a form on the site, confirm by email (double opt-in), and can unsubscribe from any email. One instance serves several sites, each with its own subscriber list.

Subscriber lists stay on your own server: only the email address and its state are stored. Addresses that never confirm, and addresses that unsubscribed, are deleted after 30 days.

## Stack

Rails 8.1, Ruby 4.0, MongoDB 8.0 (as a replica set) and [`delayed_job_mongoid`](https://github.com/collectiveidea/delayed_job_mongoid) for background jobs. Email is sent over SMTP, through each user's own sending account.

## Development

Start a local MongoDB replica set:

```sh
docker run --detach --name subscribe-mongo --publish 127.0.0.1:27017:27017 mongo:8.0 --replSet rs0 --bind_ip_all
docker exec subscribe-mongo mongosh --quiet --eval 'rs.initiate({_id:"rs0",members:[{_id:0,host:"127.0.0.1:27017"}]})'
```

Then install dependencies, create indexes, and run the tests:

```sh
bin/setup
bundle exec rake
```

Add a site at `/admin`, after creating your account there (see [Admin](#admin)), or from the console:

```sh
bin/rails runner 'Site.create!(user: User.owner, slug: "blog", name: "My Blog", url: "https://blog.example.com", feed_url: "https://blog.example.com/feed.xml")'
```

Without a local Ruby 4.0, prefix any command with `bin/docker-dev`, which runs it in a `ruby:4.0.10` container on the replica set's network, for example `bin/docker-dev bundle exec rake`.

Run the server with `bin/rails server` and the worker with `bundle exec rake jobs:work`. In development, emails are written to `tmp/mail`.

## The Subscribe Form

Post a form to `/sites/:slug/subscriptions` from any page of the site:

```html
<form action="https://subscribe.example.com/sites/blog/subscriptions" method="post">
  <input type="email" name="email" required placeholder="you@example.com">
  <input type="text" name="website" tabindex="-1" autocomplete="off" hidden>
  <input type="hidden" name="return_to" value="https://blog.example.com/2026/01/01/post.html">
  <button type="submit">Subscribe</button>
</form>
```

The `website` field is a honeypot and must stay empty. `return_to` adds a link back to the page, and is ignored unless it belongs to one of the site's `origins`.

## Limits on Sign-Ups

The form needs no CAPTCHA, so these limits keep it from being used to flood someone's inbox or hurt the sender's reputation:

- Each inbox gets at most 4 confirmation emails, at least 5 minutes apart, whatever the spelling of its address: `reader+1@example.com` counts as `reader@example.com`, and in Gmail so does `r.eader@googlemail.com`. A confirmation link works for 3 days; once every link sent has expired, the count starts over.
- If another spelling of the same inbox is already subscribed, no confirmation email is sent, so the inbox never gets each post twice.
- Addresses that never confirm are deleted 30 days after their last confirmation email, and unsubscribed addresses 30 days after they unsubscribed, by a daily job. An unsubscribe link for a deleted address still says it is unsubscribed, and a confirmation link from before unsubscribing no longer works.
- Each site sends at most `CONFIRMATIONS_PER_HOUR` confirmation emails an hour (100 by default); past that, the form asks people to try again later. Set it above the site's busiest real hour.
- Each IP can post the form 10 times a minute and 30 times an hour.

## Admin

On first run, `/admin` opens a setup page that creates the owner's account: an email address, a password of at least 12 characters, and the last 8 characters of `SECRET_KEY_BASE` (in development, of `tmp/local_secret.txt`). Those characters prove you deployed the instance, so a stranger who finds it first can't claim it. Once the account exists, the setup page is gone and `/admin` asks you to sign in.

- Passwords are stored as bcrypt hashes. Each signed-in browser is a session in MongoDB, so signing out, or changing the password on the Account page, ends it for good; changing the password also signs out every other browser. A browser left unused for 30 days is signed out.
- Setup allows 10 wrong attempts an hour across all visitors, sign-in 10 wrong passwords an hour per address and IP, and 100 per address from all IPs, so a stranger who knows the address can't lock its owner out; besides 10 attempts a minute per IP. The Account page allows 10 wrong current passwords an hour. The counts are kept in MongoDB, so they hold across processes and servers.
- Forgot the password? Run `bin/rails users:reset_password` on the server (or `users:reset_password[someone@example.com]` for another user). It prints a new random password, signs the user out everywhere and lifts the sign-in limits on the address.

Each site belongs to the user who added it, and a user sees and manages only their own sites: settings, subscribers, posts, feed status and CSV export. Someone else's site answers 404. The owner, the account created at setup, is the admin: it sees every site, with an Owner column once sites have different owners, and the background jobs, which serve the whole instance. Today the owner is the only user; inviting others will build on this.

### Sending

Each user sends through their own account, set up on the Sending page: a Gmail address with an [app password](https://myaccount.google.com/apppasswords), or any SMTP server (host, port 25, 465, 587, 1025 or 2525, STARTTLS, TLS on port 465, or none for a local test server without a login, login and From address). All of a user's sites send through it, with the site's name as the sender name, and share its daily limit. "Send test email" sends one to the user's own address and shows any error.

- The password is encrypted (AES-256-GCM, with a key derived from `SECRET_KEY_BASE`) and never shown again; leaving the field blank keeps it. If `SECRET_KEY_BASE` changes, the page asks for the password again.
- Until a user sets up an account, their sites send nothing: the admin pages say so, the subscribe form answers that sign-ups aren't open yet, and queued emails wait and retry.
- The last sending error, such as a rejected login or a daily limit, shows on the Sending page and the site's page, and clears with the next email that goes out.
- With a Google OAuth client (`GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET`), the page also offers "Connect Gmail": the user grants only the `gmail.send` scope on Google's screen, and email goes out through the Gmail API, which can send but not read the mailbox. The refresh token is encrypted like passwords. When Google stops accepting it, the page says so and offers to connect again; "Disconnect Gmail" deletes it and asks Google to revoke it. See [Connect Gmail](docs/deploy.md#connect-gmail-optional).

The admin pages add and edit sites, show subscriber counts, recent posts with how many emails were sent, the last feed check and failed background jobs. Subscribers can be filtered, searched, exported as CSV, and deleted for good, for example when someone asks to be forgotten.

## How Posts Are Sent

The worker reads every site's feed every 15 minutes, using conditional GET so an unchanged feed costs one small request. Atom and RSS are supported.

- The first read records the entries already in the feed without emailing them, so new subscribers don't get the archive.
- After that, each new entry is emailed once to every confirmed subscriber: the title, a short plain-text summary, a link to the post and an unsubscribe link. Emails carry `List-Unsubscribe` headers for one-click unsubscribe.
- An entry that wasn't in the first read but is dated more than two days before it, for example an old post that reappears in the feed, is recorded and not emailed.
- Changing a site's feed URL starts over with a first read. A post that gets a new ID but keeps its title and date, for example after a change of domain or permalinks, isn't emailed again.
- At most 5 new entries, the latest ones, are emailed per read, in case the whole feed is rebuilt. The others are recorded.
- Each email is a separate job with its own record, claimed by the job that sends it, so a crash, a retry or two workers never email a post twice to the same reader, except when the process dies right after the SMTP server accepted a message.
- Work interrupted before its jobs were queued is picked up again, by a retry or the next feed check.
- An address that the SMTP server refuses for good is skipped for that post; other failures are retried.
- Confirmation emails go before post emails in the queue, so someone who subscribes while a post goes out gets theirs first, before the list uses up the sending account's daily limit.

Run `bundle exec rake jobs:work` for a long-running worker, or `bundle exec rake jobs:run` from cron to process due work once.

## Configuration

| Variable | Purpose |
| --- | --- |
| `MONGODB_URI` | MongoDB connection; required in production. |
| `APP_HOST` | Hostname used in email links; required in production. With several, separated by commas, links use the first. |
| `SECRET_KEY_BASE` | Signs confirmation and unsubscribe links and sign-in cookies, encrypts sending account passwords and Gmail tokens, and its last 8 characters unlock first-run setup. Changing it invalidates links in emails already sent and signs everyone out, and sending passwords must be entered again, or Gmail connected again. |
| `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` | Optional Google OAuth client for "Connect Gmail". Without them the button is hidden. |
| `FEED_POLL_MINUTES` | How often feeds are read; defaults to `15`. |
| `CONFIRMATIONS_PER_HOUR` | Ceiling on confirmation emails per site and hour; defaults to `100`. |

## Deploying

See [docs/deploy.md](docs/deploy.md) for running it on one small server with Docker Compose, or on a platform with a managed MongoDB.

## License

MIT, see [LICENSE](LICENSE).
