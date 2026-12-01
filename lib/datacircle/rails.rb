# frozen_string_literal: true

require "datacircle/version"
require "datacircle/client"
require "datacircle/helper"
require "datacircle/tasks"
require "datacircle/engine"

# Datacircle's open API in a Rails app: no key, no account. More at https://datacircle.dev
module Datacircle
  # A client set up by config.datacircle: answers kept in Rails.cache unless config.datacircle.cache_store says otherwise.
  def self.client
    config = ::Rails.application.config.datacircle
    store = config.cache_store.nil? ? ::Rails.cache : config.cache_store
    Client.new(base_url: config.base_url, timeout: config.timeout, cache: store || nil,
               expires_in: config.expires_in, logger: ::Rails.logger)
  end
end
