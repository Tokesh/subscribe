# Subscribe

A small self-hosted service that emails readers when a website publishes a new post. Readers subscribe with a form on the site, confirm by email (double opt-in), and can unsubscribe from any email. One instance serves several sites, each with its own subscriber list.

Subscriber lists stay on your own server: only the email address and its state are stored.

## Stack

Rails 8.1, Ruby 4.0, MongoDB 8.0 (as a replica set) and [`delayed_job_mongoid`](https://github.com/collectiveidea/delayed_job_mongoid) for background jobs. Email is sent over SMTP.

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

Add a site:

```sh
bin/rails runner 'Site.create!(slug: "blog", name: "My Blog", url: "https://blog.example.com", feed_url: "https://blog.example.com/feed.xml")'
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

## Configuration

| Variable | Purpose |
| --- | --- |
| `MONGODB_URI` | MongoDB connection; required in production. |
| `APP_HOST` | Hostname used in email links. |
| `SECRET_KEY_BASE` | Signs confirmation and unsubscribe links. Changing it invalidates links in emails already sent. |
| `SMTP_ADDRESS`, `MAIL_FROM` | Enable email in production. |
| `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD` | Optional SMTP settings; STARTTLS is enabled automatically. |

## License

MIT, see [LICENSE](LICENSE).
