# frozen_string_literal: true

require "test_helper"

# Calls the live API: DATACIRCLE_LIVE=1 ruby -Ilib -Itest test/all.rb
class LiveTest < Minitest::Test
  def setup
    skip "DATACIRCLE_LIVE=1 calls the live API" unless ENV["DATACIRCLE_LIVE"] == "1"
    WebMock.allow_net_connect!
    @client = Datacircle::Client.new
  end

  def teardown
    WebMock.disable_net_connect!
  end

  def test_apis
    apis = @client.apis
    assert_operator apis.size, :>, 100
    assert(apis.any? { |api| api["slug"] == "email-finder" })
  end

  def test_best
    best = @client.best("email-finder", limit: 3)
    assert_equal "email-finder", best["slug"]
    assert_equal [1, 2, 3], best["plans"].map { |plan| plan["rank"] }
    assert_equal "email-finder", @client.best("Employee email", limit: 1)["slug"]
  end

  def test_plans
    found = @client.plans(api: "email-finder", sort: "price", limit: 2, offset: 1)
    assert_equal 2, found["plans"].size
    assert_equal 1, found["offset"]
    prices = found["plans"].map { |plan| plan["perThousand"] }.compact
    assert_equal prices.sort, prices
  end

  def test_provider_by_name
    provider = @client.provider("Bright Data", plans: "best")
    assert_equal "bright-data", provider["slug"]
    assert(provider["apis"].all? { |api| api["plans"].size <= 1 })
  end

  def test_the_api_s_words_on_a_4xx
    error = assert_raises(Datacircle::ApiError) { @client.best("no-such-api") }
    assert_equal 404, error.status
    assert_includes error.message, "no API has the slug"
    assert_includes error.body["slugs"], "email-finder"
    assert_equal 400, assert_raises(Datacircle::ApiError) { @client.plans(limit: 99) }.status
  end
end
