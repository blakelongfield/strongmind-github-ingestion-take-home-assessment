#!/bin/sh
set -e

# Remove stale server.pid if it exists (from a previous run)
rm -f /app/tmp/pids/server.pid

# Create DB + run migrations for the active RAILS_ENV (development in app, test in test service)
bundle exec rails db:prepare

exec "$@"
