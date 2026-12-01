# Datacircle for Rails

Find the best GTM APIs. We benchmark all the GTM APIs and we put the results on our website: [datacircle.dev](https://datacircle.dev).

This Rails engine puts our results in your Rails app. The data comes from our open API at https://api.datacircle.dev/v1. You need no key and no account.

| Your app gets | Call |
| --- | --- |
| `Datacircle.client.apis` and `bin/rails datacircle:apis` | `GET /apis` |
| `Datacircle.client.best`, `bin/rails datacircle:best` and `datacircle_best_table` | `GET /apis/{slug}/best` |
| `Datacircle.client.plans` and `bin/rails datacircle:plans` | `GET /plans` |
| `Datacircle.client.provider` and `bin/rails datacircle:provider` | `GET /providers/{slug}` |

The engine works with Rails 7.2 and 8.

## Install

```sh
bundle add datacircle-rails
bin/rails generate datacircle:install
```

The generator adds `config/initializers/datacircle.rb` with the default settings. You can delete `config/initializers/datacircle.rb`. The engine still runs.

## Rake tasks

```sh
bin/rails datacircle:apis
bin/rails datacircle:best API=email-finder LIMIT=5
bin/rails datacircle:plans QUERY=hunter API=email-finder SORT=price LIMIT=5 OFFSET=0
bin/rails datacircle:provider PROVIDER=bright-data BEST=1
```

Each task prints a table. Add `FORMAT=json` to print JSON instead of a table. You can also pass the values in Rake's brackets: `bin/rails "datacircle:best[email-finder,5]"`.

`datacircle:apis` shows the slug of each API. `SORT` takes `score`, `provider` or `price`. `BEST=1` adds the provider's best plan on each API.

## View helpers

```erb
<%= datacircle_best_table "email-finder", limit: 5, class: "table" %>
<%= datacircle_credit %>
```

`datacircle_best_table` shows the best plans for one API: rank, provider, plan, score and price per 1,000. Each provider links to the plan's page on datacircle.dev. The caption links to the page of best plans for the API. A wrong slug raises `Datacircle::ApiError`. With the Datacircle API down, the page shows no table. The log gives the reason.

`datacircle_credit` adds a line that links to datacircle.dev. Our data is under CC BY 4.0. Keep a link to datacircle.dev near our data on your page.

`datacircle_money(7.98)` gives `"$7.98"`. The tables show prices in this format.

## The client

```ruby
datacircle = Datacircle.client
datacircle.apis                                    # GET /apis
datacircle.best("email-finder", limit: 5)          # GET /apis/email-finder/best?limit=5
datacircle.plans(api: "email-finder", query: "hunter", sort: "price", limit: 5, offset: 0)
datacircle.provider("Bright Data", plans: "best")  # GET /providers/bright-data?plans=best
```

Each method returns the API's JSON as a Hash or an Array. In a view, `datacircle` gives the same client. Outside Rails, use `Datacircle::Client.new`.

A 4xx raises `Datacircle::ApiError` with the API's own words. `error.status` is the HTTP status. `error.body` is the whole answer. The answer to a wrong slug lists every slug. Any other failure raises `Datacircle::Error`. After a 429, the client waits for the time in `Retry-After`, up to one minute. Then the client calls once more. The API takes 60 calls a minute from one address.

The client asks for gzip, as some answers pass 1 MB.

## Settings

```ruby
# config/initializers/datacircle.rb
Rails.application.configure do
  config.datacircle.base_url = "https://api.datacircle.dev/v1"
  config.datacircle.timeout = 30          # seconds a call may take
  config.datacircle.expires_in = 1.hour   # how long the cache keeps an answer
  config.datacircle.cache_store = nil     # Rails.cache when nil, no cache when false
end
```

Answers stay in `Rails.cache` for an hour. In development, Rails turns the cache off until you run `bin/rails dev:cache`.

## License

The code is under the MIT license. The data from the API is under CC BY 4.0. Find the best GTM APIs at [datacircle.dev](https://datacircle.dev).
