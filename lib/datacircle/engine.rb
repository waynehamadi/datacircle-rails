# frozen_string_literal: true

require "rails"

module Datacircle
  # Adds config.datacircle, the view helpers (Datacircle::Helper) and the datacircle:* rake tasks to the app.
  class Engine < ::Rails::Engine
    config.datacircle = ActiveSupport::OrderedOptions.new
    # Where the client calls.
    config.datacircle.base_url = Client::BASE_URL
    # Seconds a call may take.
    config.datacircle.timeout = 30
    # The cache store answers are kept in: Rails.cache when nil, none when false.
    config.datacircle.cache_store = nil
    # How long an answer is kept.
    config.datacircle.expires_in = 3600

    initializer "datacircle.helper" do
      ActiveSupport.on_load(:action_view) { include Datacircle::Helper }
    end
  end
end
