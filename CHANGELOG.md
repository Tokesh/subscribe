# Changelog

## 0.1.0 (Unreleased)

- Sites, double opt-in subscriptions, confirmation and unsubscribe pages.
- Docker image, Docker Compose setup with Caddy, and `RUN_WORKER_IN_WEB` to run jobs in the web process.
- Feed polling with conditional GET, and one email per new post to each confirmed subscriber.
- Limits on confirmation emails per inbox, whatever the spelling of its address, and per site, no second subscription for an inbox that is already subscribed, and daily deletion of addresses that never confirmed or unsubscribed 30 days ago.
- Admin pages: sites, subscribers, CSV export, feed status and failed jobs.
- An admin account created in the app on first run, proven with the end of `SECRET_KEY_BASE`, with sign-in sessions stored in MongoDB that end after 30 days without use, sign-in limits per address and IP, a password change page and `bin/rails users:reset_password`, in place of `ADMIN_PASSWORD` and `ADMIN_USERNAME`.
- Sites belong to the user who added them, and each user sees only their own; the owner sees every site and the background jobs. `bin/rails db:upgrade`, run when the container starts, gives older sites to the owner.
- Each user's own sending account, set up at `/admin/sending` (Gmail with an app password, or any SMTP server), with its password encrypted, a test email and the last sending error, in place of `SMTP_ADDRESS`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD` and `MAIL_FROM`. Set up an account after upgrading: until then, sites send nothing.
- "Connect Gmail" on the Sending page, with a Google OAuth client set in `GOOGLE_CLIENT_ID` and `GOOGLE_CLIENT_SECRET`: sends through the Gmail API with only the `gmail.send` scope, in place of an app password.
- Confirmation emails are sent before post emails, and a confirmation link from before unsubscribing no longer resubscribes.
- The admin keeps each post's email count after its subscribers are deleted, and shows subscriber counts under the right headings.
