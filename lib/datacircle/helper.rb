# frozen_string_literal: true

module Datacircle
  HOME = "https://datacircle.dev"

  # $ per 1,000 results: "$7.98", "$0.0166", "$0", or "–" when unknown.
  def self.money(value)
    return "–" if value.nil? || value.to_s.strip.empty?

    n = Float(value)
    return "$0" if n.zero?
    return format("$%.4f", n) if n < 0.1

    whole, part = format("%.2f", n).split(".")
    "$#{whole.reverse.scan(/\d{1,3}/).join(",").reverse}.#{part}"
  rescue ArgumentError, TypeError
    "–"
  end

  # The view helpers, in every view of the app. The data is under CC BY 4.0: each table links its page on datacircle.dev.
  module Helper
    # The client, set up by config.datacircle: <% datacircle.plans(api: "email-finder", sort: "price")["plans"] %>
    def datacircle
      Datacircle.client
    end

    # A table of one API's best plans, best first: rank, provider (linked to the plan's page), plan, score, $ per 1,000.
    # api is its slug (email-finder) or its name; limit is 1 to 50. Options go on the table (class:, id:, data:).
    # A wrong slug raises Datacircle::ApiError; when the API can't be reached the table is left out and the log says why.
    def datacircle_best_table(api, limit: 10, **options)
      answer = datacircle.best(api, limit: limit)
      link = answer["bestPage"] || answer["sheetPage"] || HOME
      options[:class] = ["datacircle", "datacircle-best", *options[:class]].join(" ")
      head = ["Rank", "Provider", "Plan", "Score", "$ per 1,000"]
      rows = Array(answer["plans"]).map do |plan|
        provider = plan["page"].to_s.empty? ? plan["provider"].to_s : link_to(plan["provider"].to_s, plan["page"])
        content_tag(:tr, safe_join([plan["rank"], provider, plan["plan"], plan["score"] || "–",
                                    Datacircle.money(plan["perThousand"]),].map { |cell| content_tag(:td, cell) }))
      end
      content_tag(:table, options) do
        safe_join([
          content_tag(:caption, safe_join(["The best #{answer["api"]} APIs. Scores and prices from ",
                                           link_to("Datacircle", link), ".",])),
          content_tag(:thead, content_tag(:tr, safe_join(head.map { |name| content_tag(:th, name) }))),
          content_tag(:tbody, safe_join(rows)),
        ])
      end
    rescue Datacircle::Error => e
      raise if e.is_a?(Datacircle::ApiError) && e.status != 429

      ::Rails.logger&.warn("Datacircle: the best #{api} table is left out: #{e.message}")
      "".html_safe
    end

    # A line crediting Datacircle, linking datacircle.dev (or url, as a best page of datacircle.dev).
    def datacircle_credit(url = HOME, **options)
      options[:class] = ["datacircle-credit", *options[:class]].join(" ")
      content_tag(:p, safe_join(["Scores and prices from ", link_to("Datacircle", url), "."]), options)
    end

    # $ per 1,000 results as the tables show it: "$7.98", "$0.0166", "–" when unknown.
    def datacircle_money(value)
      Datacircle.money(value)
    end
  end
end
