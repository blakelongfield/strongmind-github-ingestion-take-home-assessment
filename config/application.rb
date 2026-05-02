require_relative "boot"
require "rails/all"

Bundler.require(*Rails.groups)

module GithubIngestor
  class Application < Rails::Application
    config.load_defaults 7.1
    config.api_only = true

    # Always log to stdout for Docker
    config.logger = ActiveSupport::Logger.new($stdout)
    config.logger.formatter = ::Logger::Formatter.new
    config.log_level = :info
  end
end
