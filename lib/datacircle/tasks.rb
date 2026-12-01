# frozen_string_literal: true

require "json"

module Datacircle
  # What the datacircle:* rake tasks print: a table of the API's answer, or its JSON when json is true.
  class Tasks
    # Runs one task on Datacircle.client: an error is printed in the API's words and the task exits 1.
    def self.run(out: $stdout, json: ENV["FORMAT"].to_s.casecmp?("json"))
      yield new(Datacircle.client, out: out, json: json)
    rescue Datacircle::Error, ArgumentError => e
      message = e.message.delete_prefix("Datacircle: ")
      message += "\nbin/rails datacircle:apis lists every slug." if e.is_a?(ApiError) && e.body.is_a?(Hash) && e.body["slugs"]
      abort "Datacircle: #{message}"
    end

    def initialize(client, out: $stdout, json: false)
      @client = client
      @out = out
      @json = json
    end

    def apis
      apis = @client.apis
      return print_json(apis) if @json

      rows = Array(apis).map do |api|
        best = api["best"] || {}
        [api["api"], api["slug"], api["plans"], api["providers"], [best["provider"], best["plan"]].compact.join(" "),
         best["score"], Datacircle.money(best["perThousand"]),]
      end
      table(["API", "Slug", "Plans", "Providers", "Best plan", "Score", "$ per 1,000"], rows)
      line "#{rows.size} APIs. bin/rails datacircle:best API=<slug> ranks one API's plans. More at #{HOME}"
    end

    def best(api, limit: nil)
      answer = @client.best(api, limit: whole("LIMIT", limit))
      return print_json(answer) if @json

      plans = Array(answer["plans"])
      line "#{answer["api"]}: #{plans.size} of #{answer["total"]} plans, best first"
      table(["Rank", "Provider", "Plan", "Score", "$ per 1,000", "Page"],
            plans.map { |p| [p["rank"], p["provider"], p["plan"], p["score"], Datacircle.money(p["perThousand"]), p["page"]] })
      line "More at #{answer["bestPage"] || answer["sheetPage"] || HOME}"
    end

    def plans(query: nil, api: nil, sort: nil, limit: nil, offset: nil)
      offset = whole("OFFSET", offset)
      answer = @client.plans(api: api, query: query, sort: sort, limit: whole("LIMIT", limit), offset: offset)
      return print_json(answer) if @json

      plans = Array(answer["plans"])
      table(["API", "Provider", "Plan", "Score", "$ per 1,000", "Page"],
            plans.map { |p| [p["api"], p["provider"], p["plan"], p["score"], Datacircle.money(p["perThousand"]), p["page"]] })
      total = answer["total"].to_i
      from = (answer["offset"] || offset || 0).to_i
      return line("#{total} plans found.") if plans.empty?

      to = from + plans.size
      line "Plans #{from + 1} to #{to} of #{total}.#{" OFFSET=#{to} shows the next." if to < total}"
    end

    def provider(provider, best: false)
      answer = @client.provider(provider, plans: best ? "best" : "none")
      return print_json(answer) if @json

      apis = Array(answer["apis"])
      line "#{answer["provider"]} (#{answer["website"]}): #{apis.size} APIs"
      head = ["API", "Slug", "Rank", "Plans", "Page"]
      head += ["Best plan", "Score", "$ per 1,000"] if best
      table(head, apis.map do |api|
        row = [api["api"], api["slug"], api["rank"], api["planCount"], api["bestPage"] || api["sheetPage"]]
        top = Array(api["plans"]).first || {}
        best ? row + [top["plan"], top["score"], Datacircle.money(top["perThousand"])] : row
      end)
    end

    private

    # A whole number given as LIMIT= or OFFSET=, nil when left out. The API checks its range.
    def whole(name, value)
      return nil if value.nil? || value.to_s.strip.empty?
      raise ArgumentError, "#{name} must be a whole number" unless value.to_s.strip.match?(/\A\d+\z/)

      value.to_s.strip.to_i
    end

    def print_json(answer)
      line JSON.pretty_generate(answer)
    end

    def line(text)
      @out.puts text
    end

    def table(head, rows)
      rows = rows.map { |row| row.map { |cell| cell.nil? || cell.to_s.empty? ? "-" : cell.to_s } }
      widths = head.each_index.map { |i| ([head[i]] + rows.map { |row| row[i] }).map(&:length).max }
      format_row = ->(row) { row.each_with_index.map { |cell, i| cell.ljust(widths[i]) }.join("  ").rstrip }
      line format_row.call(head)
      line widths.map { |w| "-" * w }.join("  ")
      rows.each { |row| line format_row.call(row) }
    end
  end
end
