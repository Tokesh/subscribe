# Deploying

Subscribe is one Docker image. It needs a MongoDB replica set (a single member is fine) and HTTPS in front of it. Each user sets up the account their sites send through in the app.

## Environment

| Variable | Value |
| --- | --- |
| `APP_HOST` | The public hostname, e.g. `subscribe.example.com`. Used in email links and as the allowed host. |
| `SECRET_KEY_BASE` | A long random secret, e.g. from `openssl rand -hex 64`. Signs confirmation and unsubscribe links: keep it, or links in emails already sent stop working. Its last 8 characters unlock the setup page on first run. It also encrypts sending account passwords and Gmail tokens, which must be entered or connected again if it changes. |
| `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` | Optional: a Google OAuth client for "Connect Gmail", see below. |
| `MONGODB_URI` | A replica set connection string. Don't set `directConnection=true`. |
| `RUN_WORKER_IN_WEB` | `true` to run background jobs inside the web process, so one container does everything. |

## Sending

After signing in, set up the sending account at `https://APP_HOST/admin/sending`: a Gmail address with an [app password](https://support.google.com/accounts/answer/185833), or another SMTP server. Until then, sites send nothing and their forms say sign-ups aren't open yet.

Gmail limits how many messages an account sends: [about 500 a day](https://support.google.com/mail/answer/22839) for a personal account and [2,000](https://support.google.com/a/answer/166852) for Google Workspace. Each post is one message per subscriber, and confirmation emails count too. Past the limit, emails fail and are retried later, with growing delays, so a larger list needs another SMTP provider.

### Connect Gmail (Optional)

An app password opens the whole mailbox, and each user has to create one. With a Google OAuth client, the Sending page also offers "Connect Gmail" instead: users grant only the `gmail.send` scope, and email goes out through the Gmail API. One client serves every user of the instance.

1. In the [Google Cloud console](https://console.cloud.google.com), create a project and enable the Gmail API.
2. Set up the OAuth consent screen (Google Auth Platform), with the scopes `openid`, `.../auth/userinfo.email` and `.../auth/gmail.send`.
3. Create an OAuth client ID of type "Web application", with the authorized redirect URI `https://APP_HOST/admin/sending/google/callback`. If people sign in on more than one of `APP_HOST`'s names, add each one.
4. Set `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET` and restart.

Things to know:

- While the client's publishing status is "Testing", only the test users you list can connect, and Google expires their refresh tokens after 7 days, so the connection stops working every week. Publish the app ("In production") to keep connections.
- `gmail.send` is a [sensitive scope](https://developers.google.com/identity/protocols/oauth2/production-readiness/sensitive-scope-verification). Until Google verifies the app, users see an "unverified app" warning, and at most 100 users can connect.
- The same daily sending limits apply as with an app password.


## Option 1: One Small Server

[`docker-compose.yml`](../docker-compose.yml) runs MongoDB, the app with its worker, and [Caddy](https://caddyserver.com), which gets a TLS certificate automatically. A server with 1 GB of memory is enough.

1. Point a DNS record for `APP_HOST` at the server.
2. Copy the repository to the server and create `.env` with the variables above, except `MONGODB_URI` and `RUN_WORKER_IN_WEB`, which `docker-compose.yml` sets.
3. Run `docker compose up -d --build`.
4. Open `https://APP_HOST/admin`, create your account with the last 8 characters of `SECRET_KEY_BASE`, set up sending, and add a site.

Back up the `mongo-data` volume, for example with `docker compose exec mongo mongodump --archive > backup.archive`.

## Option 2: A Platform With a Managed Database

On DigitalOcean App Platform or a similar service, deploy the repository's `Dockerfile` as a web service listening on port `3000`, with `/up` as its health check. Use a managed MongoDB, such as a MongoDB Atlas free cluster, which is a replica set.

- With one container, set `RUN_WORKER_IN_WEB=true`.
- With a separate worker, add a worker component from the same image running `bundle exec rake jobs:work`, with the same environment, and leave `RUN_WORKER_IN_WEB` unset.

The container creates MongoDB indexes and runs `bin/rails db:upgrade` when it starts, so the database user needs permission to create indexes. `db:upgrade` brings data from earlier versions up to date, for example giving sites from before sites had owners to the owner; it is safe to run any number of times.

## After Deploying

1. Open `https://APP_HOST/up`: it answers `200` when the app is running.
2. Add the site at `/admin`, which also shows the `subscribe` settings for the site's `_config.yml`. The first feed read, within 15 minutes, records the posts already published without emailing them.
3. Subscribe with your own address from the site's form, confirm, and check that the next post arrives.
