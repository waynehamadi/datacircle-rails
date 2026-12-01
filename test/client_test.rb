# frozen_string_literal: true

require "test_helper"
require "socket"
require "zlib"

class ClientTest < Minitest::Test
  include Answers

  def setup
    WebMock.disable_net_connect!
    Rails.cache.clear
  end

  def test_apis_calls_apis
    stub = stub_request(:get, "#{BASE}/apis").to_return(json(apis))
    assert_equal "email-finder", Datacircle::Client.new.apis.first["slug"]
    assert_requested stub
  end

  def test_best_sends_limit_and_a_name_as_one_segment
    stub = stub_request(:get, "#{BASE}/apis/Employee%20email/best?limit=2").to_return(json(best))
    assert_equal 2, Datacircle::Client.new.best(" Employee email ", limit: 2)["plans"].size
    assert_requested stub
  end

  def test_plans_sends_only_what_it_is_given
    stub = stub_request(:get, "#{BASE}/plans?api=email-finder&query=hunter%20io&sort=price&limit=5&offset=10")
           .to_return(json({ "total" => 0, "offset" => 10, "plans" => [] }))
    Datacircle::Client.new.plans(api: "email-finder", query: "hunter io", sort: "price", limit: 5, offset: 10)
    assert_requested stub
    bare = stub_request(:get, "#{BASE}/plans").to_return(json({ "total" => 0, "plans" => [] }))
    Datacircle::Client.new.plans(api: "", query: nil)
    assert_requested bare
  end

  def test_provider_slugifies_a_name_and_sends_plans
    stub = stub_request(:get, "#{BASE}/providers/bright-data?plans=best").to_return(json({ "provider" => "Bright Data", "apis" => [] }))
    Datacircle::Client.new.provider("Bright Data", plans: "best")
    assert_requested stub
    assert_equal "societe-generale-2", Datacircle::Client.slugify(" Société Générale 2 ")
  end

  def test_a_blank_slug_is_refused_before_any_call
    assert_raises(ArgumentError) { Datacircle::Client.new.best(" ") }
    assert_raises(ArgumentError) { Datacircle::Client.new.provider(nil) }
  end

  def test_user_agent_and_accept
    stub = stub_request(:get, "#{BASE}/apis")
           .with(headers: { "User-Agent" => "datacircle-rails/#{Datacircle::VERSION} (+https://datacircle.dev)", "Accept" => "application/json" })
           .to_return(json([]))
    Datacircle::Client.new.apis
    assert_requested stub
  end

  def test_a_4xx_is_an_api_error_in_the_api_s_words
    stub_request(:get, "#{BASE}/apis/nope/best").to_return(json(no_slug, status: 404))
    error = assert_raises(Datacircle::ApiError) { Datacircle::Client.new.best("nope") }
    assert_equal 404, error.status
    assert_equal "no API has the slug nope", error.message
    assert_includes error.body["slugs"], "email-finder"
  end

  def test_a_4xx_without_json_says_its_status
    stub_request(:get, "#{BASE}/plans?limit=99").to_return(status: [400, "Bad Request"], body: "nope")
    error = assert_raises(Datacircle::ApiError) { Datacircle::Client.new.plans(limit: 99) }
    assert_equal "400 Bad Request", error.message
  end

  def test_a_429_is_waited_for_once_as_retry_after_says
    stub_request(:get, "#{BASE}/apis").to_return(json({ "error" => "slow down" }, status: 429, headers: { "Retry-After" => "7" }))
                                      .then.to_return(json(apis))
    client = QuietClient.new(logger: Rails.logger)
    assert_equal 1, client.apis.size
    assert_equal [7], client.pauses
    assert_includes LOG.string, "answered 429, calling again in 7 s"
  end

  def test_a_second_429_is_an_api_error
    stub_request(:get, "#{BASE}/apis").to_return(json({ "error" => "slow down" }, status: 429, headers: { "Retry-After" => "500" }))
    client = QuietClient.new
    error = assert_raises(Datacircle::ApiError) { client.apis }
    assert_equal 429, error.status
    assert_equal "slow down", error.message
    assert_equal [60], client.pauses
  end

  def test_a_5xx_a_failed_call_and_not_json_are_errors
    stub_request(:get, "#{BASE}/apis").to_return(status: 503, body: "")
    assert_match(/answered 503/, assert_raises(Datacircle::Error) { Datacircle::Client.new.apis }.message)
    stub_request(:get, "#{BASE}/apis").to_timeout
    assert_match(/failed/, assert_raises(Datacircle::Error) { Datacircle::Client.new.apis }.message)
    stub_request(:get, "#{BASE}/apis").to_return(status: 200, body: "<html>")
    assert_match(/other than JSON/, assert_raises(Datacircle::Error) { Datacircle::Client.new.apis }.message)
  end

  def test_answers_are_kept_in_the_cache_and_errors_are_not
    stub = stub_request(:get, "#{BASE}/apis").to_return(json(apis))
    client = Datacircle::Client.new(cache: ActiveSupport::Cache::MemoryStore.new)
    2.times { client.apis }
    assert_requested stub, times: 1
    client.cache.clear
    stub_request(:get, "#{BASE}/apis").to_return(status: 503, body: "").then.to_return(json(apis))
    assert_raises(Datacircle::Error) { client.apis }
    assert_equal 1, client.apis.size
  end

  def test_no_cache_when_expires_in_is_false
    stub = stub_request(:get, "#{BASE}/apis").to_return(json(apis))
    client = Datacircle::Client.new(cache: ActiveSupport::Cache::MemoryStore.new, expires_in: false)
    2.times { client.apis }
    assert_requested stub, times: 2
  end

  # A stand-in on 127.0.0.1 answers gzip only when asked: the client asks and unpacks it.
  def test_gzip_is_asked_and_unpacked
    WebMock.allow_net_connect!
    server = TCPServer.new("127.0.0.1", 0)
    asked = nil
    thread = Thread.new do
      socket = server.accept
      head = []
      while (line = socket.gets) && line != "\r\n"
        head << line
      end
      asked = head.find { |l| l.downcase.start_with?("accept-encoding:") }.to_s
      body = JSON.generate(apis * 2000)
      packed = asked.include?("gzip") ? Zlib.gzip(body) : body
      socket.write "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: #{packed.bytesize}\r\n" \
                   "#{"Content-Encoding: gzip\r\n" if asked.include?("gzip")}Connection: close\r\n\r\n#{packed}"
      socket.close
    end
    answer = Datacircle::Client.new(base_url: "http://127.0.0.1:#{server.addr[1]}/v1").apis
    thread.join
    assert_includes asked, "gzip"
    assert_equal 2000, answer.size
  ensure
    server&.close
    WebMock.disable_net_connect!
  end

  def test_money
    assert_equal "$7.98", Datacircle.money(7.98)
    assert_equal "$1,234.50", Datacircle.money(1234.5)
    assert_equal "$0.0166", Datacircle.money(0.0166)
    assert_equal "$0", Datacircle.money(0)
    assert_equal "–", Datacircle.money(nil)
    assert_equal "–", Datacircle.money("x")
  end
end
