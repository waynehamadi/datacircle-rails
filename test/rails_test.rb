# frozen_string_literal: true

require "test_helper"
require "rake"
require "rails/generators/test_case"
require "generators/datacircle/install/install_generator"

Dummy.load_tasks

class EngineTest < Minitest::Test
  include Answers

  def setup
    WebMock.disable_net_connect!
    Rails.cache.clear
  end

  def test_config_datacircle_defaults
    config = Rails.application.config.datacircle
    assert_equal "https://api.datacircle.dev/v1", config.base_url
    assert_equal 30, config.timeout
    assert_equal 3600, config.expires_in
    assert_nil config.cache_store
  end

  def test_the_client_keeps_answers_in_rails_cache
    stub = stub_request(:get, "#{BASE}/apis").to_return(json(apis))
    assert_same Rails.cache, Datacircle.client.cache
    2.times { Datacircle.client.apis }
    assert_requested stub, times: 1
    assert Rails.cache.exist?("datacircle/#{BASE}/apis")
  end

  def test_config_is_read_at_each_call
    config = Rails.application.config.datacircle
    config.base_url = "https://example.test/v1/"
    config.cache_store = false
    stub = stub_request(:get, "https://example.test/v1/apis").to_return(json(apis))
    2.times { Datacircle.client.apis }
    assert_requested stub, times: 2
  ensure
    config.base_url = "https://api.datacircle.dev/v1"
    config.cache_store = nil
  end

  def test_views_have_the_helpers
    assert_includes ActionView::Base.ancestors, Datacircle::Helper
  end

  def test_the_rake_tasks_are_there
    %w[apis best plans provider].each { |name| assert Rake::Task.task_defined?("datacircle:#{name}"), name }
  end
end

class TasksTest < Minitest::Test
  include Answers

  def setup
    WebMock.disable_net_connect!
    Rails.cache.clear
  end

  def run_task(name, *args, env: {})
    saved = env.keys.to_h { |k| [k, ENV[k]] }
    env.each { |k, v| ENV[k] = v }
    task = Rake::Task["datacircle:#{name}"]
    task.reenable
    out, err = capture_io { task.invoke(*args) }
    [out, err]
  ensure
    saved.each { |k, v| ENV[k] = v }
  end

  def reenabled(name)
    Rake::Task["datacircle:#{name}"].tap(&:reenable)
  end

  def test_apis_prints_a_table
    stub_request(:get, "#{BASE}/apis").to_return(json(apis))
    out, = run_task("apis")
    assert_match(/^API +Slug +Plans +Providers +Best plan +Score +\$ per 1,000$/, out)
    assert_match(/^Employee email +email-finder +5469 +300 +GetProspect Growth 50k +84.1 +\$7.98$/, out)
    assert_includes out, "1 APIs. bin/rails datacircle:best API=<slug> ranks one API's plans. More at https://datacircle.dev"
  end

  def test_best_from_env_and_from_brackets
    stub_request(:get, "#{BASE}/apis/email-finder/best?limit=2").to_return(json(best))
    out, = run_task("best", env: { "API" => "email-finder", "LIMIT" => "2" })
    assert_includes out, "Employee email: 2 of 5469 plans, best first"
    assert_match(/^1 +GetProspect +Growth 50k +84.1 +\$7.98 +https:\/\/datacircle.dev\/find-email-apis\/getprospect\/x$/, out)
    assert_match(/^2 +<b>Tom & Co<\/b> +Pro +- +\$0.0166 +-$/, out)
    assert_includes out, "More at https://datacircle.dev/best-email-finder-api"
    out, = run_task("best", "email-finder", "2")
    assert_includes out, "Employee email: 2 of 5469 plans"
  end

  def test_plans_sends_each_env_variable
    stub = stub_request(:get, "#{BASE}/plans?api=email-finder&query=hunter&sort=price&limit=1&offset=3")
           .to_return(json({ "total" => 9, "offset" => 3, "plans" => [best["plans"][0].merge("api" => "Employee email")] }))
    out, = run_task("plans", env: { "QUERY" => "hunter", "API" => "email-finder", "SORT" => "price", "LIMIT" => "1", "OFFSET" => "3" })
    assert_requested stub
    assert_includes out, "Plans 4 to 4 of 9. OFFSET=4 shows the next."
  end

  def test_provider_with_and_without_best
    stub_request(:get, "#{BASE}/providers/bright-data?plans=none")
      .to_return(json({ "provider" => "Bright Data", "website" => "https://brightdata.com",
                        "apis" => [{ "api" => "Employee profile", "slug" => "linkedin-profile", "rank" => 87, "planCount" => 4,
                                     "bestPage" => "https://datacircle.dev/best-linkedin-profile-api", }], }))
    out, = run_task("provider", "Bright Data")
    assert_includes out, "Bright Data (https://brightdata.com): 1 APIs"
    assert_match(/^Employee profile +linkedin-profile +87 +4 +https:\/\/datacircle.dev\/best-linkedin-profile-api$/, out)
    stub_request(:get, "#{BASE}/providers/bright-data?plans=best")
      .to_return(json({ "provider" => "Bright Data", "apis" => [{ "api" => "Employee profile", "plans" => [{ "plan" => "Growth", "score" => 60, "perThousand" => 1.5 }] }] }))
    out, = run_task("provider", env: { "PROVIDER" => "bright-data", "BEST" => "1" })
    assert_match(/Best plan +Score +\$ per 1,000$/, out)
    assert_match(/Growth +60 +\$1.50$/, out)
  end

  def test_format_json
    stub_request(:get, "#{BASE}/apis").to_return(json(apis))
    out, = run_task("apis", env: { "FORMAT" => "json" })
    assert_equal apis, JSON.parse(out)
  end

  def test_an_api_error_exits_1_in_its_words
    stub_request(:get, "#{BASE}/apis/nope/best").to_return(json(no_slug, status: 404))
    error = nil
    _, err = capture_io { error = assert_raises(SystemExit) { reenabled("best").invoke("nope") } }
    assert_equal 1, error.status
    assert_includes err, "Datacircle: no API has the slug nope\nbin/rails datacircle:apis lists every slug."
  end

  def test_a_limit_must_be_whole
    error = nil
    _, err = capture_io { error = assert_raises(SystemExit) { reenabled("best").invoke("email-finder", "ten") } }
    assert_equal 1, error.status
    assert_includes err, "LIMIT must be a whole number"
  end
end

class HelperTest < ActionView::TestCase
  include Answers
  tests Datacircle::Helper

  def setup
    super
    WebMock.disable_net_connect!
    Rails.cache.clear
  end

  def test_best_table
    stub_request(:get, "#{BASE}/apis/email-finder/best?limit=2").to_return(json(best))
    html = datacircle_best_table("email-finder", limit: 2, class: "table", id: "best")
    assert html.html_safe?
    doc = Nokogiri::HTML5.fragment(html)
    table = doc.at("table")
    assert_equal "datacircle datacircle-best table", table["class"]
    assert_equal "best", table["id"]
    assert_equal "The best Employee email APIs. Scores and prices from Datacircle.", table.at("caption").text
    assert_equal "https://datacircle.dev/best-email-finder-api", table.at("caption a")["href"]
    assert_equal ["Rank", "Provider", "Plan", "Score", "$ per 1,000"], table.css("th").map(&:text)
    rows = table.css("tbody tr").map { |tr| tr.css("td").map(&:text) }
    assert_equal [["1", "GetProspect", "Growth 50k", "84.1", "$7.98"], ["2", "<b>Tom & Co</b>", "Pro", "–", "$0.0166"]], rows
    assert_equal "https://datacircle.dev/find-email-apis/getprospect/x", table.at("tbody a")["href"]
    assert_nil table.at("tbody b"), "a provider's name is escaped"
  end

  def test_best_table_raises_on_a_wrong_slug
    stub_request(:get, "#{BASE}/apis/nope/best?limit=10").to_return(json(no_slug, status: 404))
    assert_raises(Datacircle::ApiError) { datacircle_best_table("nope") }
  end

  def test_best_table_is_left_out_when_the_api_cannot_be_reached
    stub_request(:get, "#{BASE}/apis/email-finder/best?limit=10").to_return(status: 503, body: "")
    html = datacircle_best_table("email-finder")
    assert_equal "", html
    assert html.html_safe?
    assert_includes LOG.string, "the best email-finder table is left out"
  end

  def test_credit
    doc = Nokogiri::HTML5.fragment(datacircle_credit)
    assert_equal "Scores and prices from Datacircle.", doc.at("p.datacircle-credit").text
    assert_equal "https://datacircle.dev", doc.at("a")["href"]
    doc = Nokogiri::HTML5.fragment(datacircle_credit("https://datacircle.dev/best-email-finder-api", class: "small"))
    assert_equal "datacircle-credit small", doc.at("p")["class"]
    assert_equal "https://datacircle.dev/best-email-finder-api", doc.at("a")["href"]
  end

  def test_the_client_and_money_in_a_view
    stub_request(:get, "#{BASE}/plans?api=email-finder&sort=price").to_return(json({ "total" => 1, "plans" => [{ "perThousand" => 0.5 }] }))
    assert_equal "$0.50", datacircle_money(datacircle.plans(api: "email-finder", sort: "price")["plans"][0]["perThousand"])
  end
end

class InstallGeneratorTest < Rails::Generators::TestCase
  tests Datacircle::Generators::InstallGenerator
  destination File.expand_path("../tmp/generator", __dir__)
  setup :prepare_destination

  def test_it_adds_the_initializer
    run_generator
    assert_file "config/initializers/datacircle.rb" do |content|
      assert_includes content, 'config.datacircle.base_url = "https://api.datacircle.dev/v1"'
      assert_includes content, "config.datacircle.expires_in = 1.hour"
    end
  end
end
