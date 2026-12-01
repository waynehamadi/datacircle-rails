# frozen_string_literal: true

require_relative "lib/datacircle/version"

Gem::Specification.new do |spec|
  spec.name = "datacircle-rails"
  spec.version = Datacircle::VERSION
  spec.authors = ["Wayne Hamadi"]
  spec.email = ["wayne@datacircle.dev"]
  spec.summary = "Find the best GTM APIs. Datacircle's API scores and prices in your Rails app."
  spec.description = "This Rails engine reads Datacircle's open API. You need no API key. The engine adds a client, " \
                     "rake tasks and view helpers to your app. Your app can list every GTM API. Your app can search " \
                     "every plan. Your app can rank the best plans for one API. Your app can show the ranks of one " \
                     "provider. The engine keeps answers in Rails.cache. We benchmark all the GTM APIs and we put the " \
                     "results on our website: https://datacircle.dev"
  spec.homepage = "https://datacircle.dev"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1"
  spec.metadata = {
    "homepage_uri" => "https://datacircle.dev",
    "source_code_uri" => "https://github.com/waynehamadi/datacircle-rails",
    "documentation_uri" => "https://github.com/waynehamadi/datacircle-rails#readme",
    "bug_tracker_uri" => "https://github.com/waynehamadi/datacircle-rails/issues",
  }
  spec.files = Dir["lib/**/*.{rb,rake}"] + ["README.md", "LICENSE"]
  spec.require_paths = ["lib"]
  spec.add_dependency "railties", ">= 7.2", "< 9"
end
