# Changelog

## 0.1.0 (Unreleased)

- Sites, double opt-in subscriptions, confirmation and unsubscribe pages.
- Docker image, Docker Compose setup with Caddy, and `RUN_WORKER_IN_WEB` to run jobs in the web process.
- Feed polling with conditional GET, and one email per new post to each confirmed subscriber.
- Limits on confirmation emails per inbox, whatever the spelling of its address, and per site, and daily deletion of addresses that never confirmed.
- Admin pages behind HTTP basic authentication: sites, subscribers, CSV export, feed status and failed jobs.
