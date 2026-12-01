# frozen_string_literal: true

require "json"
require "net/http"
require "uri"

module Datacircle
  # A call that failed: the API could not be reached, or it answered something other than 200 or a 4xx.
  class Error < StandardError; end

  # The API answered a 4xx: its own words are the message, its whole answer is body (a wrong slug's body lists every slug).
  class ApiError < Error
    attr_reader :status, :body

    def initialize(status, message, body = {})
      @status = status
      @body = body
      super(message)
    end
  end

  # Calls Datacircle's open API, https://api.datacircle.dev/v1 (its spec: https://api.datacircle.dev/v1/openapi.json).
  # It needs no key and no account. Each answer is kept in cache (a Rails cache store) for expires_in seconds.
  # More at https://datacircle.dev
  class Client
    BASE_URL = "https://api.datacircle.dev/v1"

    attr_reader :base_url, :timeout, :cache, :expires_in

    # base_url: where the client calls, BASE_URL when left out. timeout: seconds a call may take.
    # cache: an ActiveSupport::Cache::Store, or nil to call the API each time. expires_in: seconds an answer is kept.
    def initialize(base_url: nil, timeout: 30, cache: nil, expires_in: 3600, logger: nil)
      @base_url = (base_url.nil? || base_url.to_s.strip.empty? ? BASE_URL : base_url.to_s.strip).chomp("/")
      @timeout = timeout
      @cache = cache
      @expires_in = expires_in
      @logger = logger
    end

    # GET /apis: every API on the sheet, in its order, with its slug, how many plans and providers it has,
    # its best plan and its pages.
    def apis
      get("/apis")
    end

    # GET /apis/{slug}/best: one API's plans, best first by score, each with its rank.
    # api is its slug as apis gives it (email-finder) or its name. limit: 1 to 50, 10 when left out.
    def best(api, limit: nil)
      get("/apis/#{segment(need(api, "an API's slug"))}/best", "limit" => limit)
    end

    # GET /plans: every plan, or an API's (its name or slug), or those whose provider or plan name holds every word
    # of query. sort: score (the default), provider or price. limit: 1 to 50, 10 when left out. offset: how many to skip.
    def plans(api: nil, query: nil, sort: nil, limit: nil, offset: nil)
      get("/plans", "api" => api, "query" => query, "sort" => sort, "limit" => limit, "offset" => offset)
    end

    # GET /providers/{slug}: the APIs one provider sells and its rank on each. provider is its slug (bright-data) or
    # its name (Bright Data). plans: all (the default), best (its best plan on each API) or none.
    def provider(provider, plans: nil)
      get("/providers/#{segment(self.class.slugify(need(provider, "a provider's slug or name")))}", "plans" => plans)
    end

    # Calls one path and gives its JSON. Parameters left nil or empty are not sent. A 429 is waited for once,
    # as long as its Retry-After says (a minute at most).
    def get(path, params = {})
      query = params.reject { |_, v| v.nil? || v.to_s.strip.empty? }.map { |k, v| [k.to_s, v.to_s.strip] }
      url = base_url + path + (query.empty? ? "" : "?#{URI.encode_www_form(query)}")
      return fetch(url) if cache.nil? || !expires_in

      cache.fetch("datacircle/#{url}", expires_in: expires_in) { fetch(url) }
    end

    # The API's rule for a provider's slug: its name in lowercase letters and digits, the rest a hyphen.
    def self.slugify(name)
      ascii = name.to_s.strip.unicode_normalize(:nfkd).encode("ASCII", invalid: :replace, undef: :replace, replace: "")
      ascii.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-+|-+\z/, "")
    end

    private

    def need(value, what)
      raise ArgumentError, "Datacircle: give #{what}" if value.nil? || value.to_s.strip.empty?

      value.to_s.strip
    end

    def segment(value)
      URI.encode_www_form_component(value).gsub("+", "%20")
    end

    def fetch(url)
      2.times do |try|
        response = call(url)
        code = response.code.to_i
        if code == 429 && try.zero?
          after = response["Retry-After"].to_s
          wait = after.match?(/\A\d+\z/) && after.to_i.between?(1, 60) ? after.to_i : 60
          @logger&.warn("Datacircle: #{url} answered 429, calling again in #{wait} s")
          pause(wait)
          next
        end
        return parse(url, response) if code == 200
        raise ApiError.new(code, *words(response)) if code.between?(400, 499)

        raise Error, "Datacircle: #{url} answered #{code}"
      end
    end

    # Net::HTTP asks for gzip by itself (Accept-Encoding) and unpacks the answer: a provider's whole answer passes 1 MB.
    def call(url)
      uri = URI(url)
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: timeout, read_timeout: timeout) do |http|
        request = Net::HTTP::Get.new(uri)
        request["Accept"] = "application/json"
        request["User-Agent"] = "datacircle-rails/#{VERSION} (+https://datacircle.dev)"
        http.request(request)
      end
    rescue StandardError => e
      raise Error, "Datacircle: #{url} failed: #{e.class}: #{e.message}"
    end

    def pause(seconds)
      sleep seconds
    end

    def parse(url, response)
      JSON.parse(response.body.to_s)
    rescue JSON::ParserError => e
      raise Error, "Datacircle: #{url} answered something other than JSON: #{e.message[0, 200]}"
    end

    def words(response)
      body = JSON.parse(response.body.to_s)
      error = body["error"] if body.is_a?(Hash)
      return [error.to_s, body] if error.is_a?(String) && !error.empty?

      ["#{response.code} #{response.message}", body.is_a?(Hash) ? body : {}]
    rescue JSON::ParserError
      ["#{response.code} #{response.message}", {}]
    end
  end
end
