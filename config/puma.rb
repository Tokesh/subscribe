# frozen_string_literal: true

threads_count = Integer(ENV.fetch('RAILS_MAX_THREADS', 3))
threads threads_count, threads_count
port ENV.fetch('PORT', 3000)
plugin :tmp_restart
pidfile ENV['PIDFILE'] if ENV['PIDFILE']

# RUN_WORKER_IN_WEB=true runs background jobs in this process, for deployments with a single container.
# A job interrupted by a restart is retried once its lock expires (Delayed::Worker.max_run_time).
if ENV['RUN_WORKER_IN_WEB'] == 'true'
  after_booted { BackgroundWorker.start }
  after_stopped { BackgroundWorker.stop }
end
