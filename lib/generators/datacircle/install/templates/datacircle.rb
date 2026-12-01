# frozen_string_literal: true

# Datacircle's open API, https://api.datacircle.dev/v1: no key, no account. More at https://datacircle.dev
Rails.application.configure do
  # Where the client calls.
  config.datacircle.base_url = "https://api.datacircle.dev/v1"

  # Seconds a call may take.
  config.datacircle.timeout = 30

  # How long an answer is kept in the cache. Its data changes when a benchmark runs again.
  config.datacircle.expires_in = 1.hour

  # The cache store answers are kept in: Rails.cache when nil, none when false.
  config.datacircle.cache_store = nil
end
