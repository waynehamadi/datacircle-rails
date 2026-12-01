# frozen_string_literal: true

# A dummy Rails app with the engine, its cache a MemoryStore and its log a StringIO.
# ruby -Ilib -Itest test/all.rb (DATACIRCLE_LIVE=1 adds the calls to the live API)
require "logger"
require "stringio"
require "rails"
require "action_controller/railtie"
require "action_view/railtie"
require "datacircle-rails"

LOG = StringIO.new

class Dummy < Rails::Application
  config.root = File.expand_path("dummy", __dir__)
  config.eager_load = false
  config.secret_key_base = "x" * 64
  config.cache_store = :memory_store
  config.logger = Logger.new(LOG)
  config.active_support.deprecation = :stderr
end
Dummy.initialize!

require "minitest/autorun"
require "webmock/minitest"

BASE = "https://api.datacircle.dev/v1"

# A client whose waits are recorded, not slept.
class QuietClient < Datacircle::Client
  attr_reader :pauses

  def pause(seconds)
    (@pauses ||= []) << seconds
  end
end

module Answers
  module_function

  def json(body, status: 200, headers: {})
    { status: status, body: JSON.generate(body), headers: { "Content-Type" => "application/json" }.merge(headers) }
  end

  def best
    { "api" => "Employee email", "slug" => "email-finder", "total" => 5469,
      "sheetPage" => "https://datacircle.dev/email-finder-api-pricing", "bestPage" => "https://datacircle.dev/best-email-finder-api",
      "plans" => [
        { "rank" => 1, "provider" => "GetProspect", "plan" => "Growth 50k", "score" => 84.1, "perThousand" => 7.98,
          "page" => "https://datacircle.dev/find-email-apis/getprospect/x", },
        { "rank" => 2, "provider" => "<b>Tom & Co</b>", "plan" => "Pro", "score" => nil, "perThousand" => 0.0166, "page" => nil },
      ], }
  end

  def apis
    [{ "api" => "Employee email", "slug" => "email-finder", "plans" => 5469, "providers" => 300,
       "sheetPage" => "https://datacircle.dev/email-finder-api-pricing", "bestPage" => "https://datacircle.dev/best-email-finder-api",
       "best" => { "provider" => "GetProspect", "plan" => "Growth 50k", "score" => 84.1, "perThousand" => 7.98 }, }]
  end

  def no_slug
    { "error" => "no API has the slug nope", "slugs" => ["linkedin-profile", "email-finder"] }
  end
end
