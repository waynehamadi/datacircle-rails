# frozen_string_literal: true

# Datacircle's open API from the command line: bin/rails datacircle:apis, and FORMAT=json on each for its JSON.
namespace :datacircle do
  desc "List every GTM API on Datacircle with its slug and best plan"
  task apis: :environment do
    Datacircle::Tasks.run(&:apis)
  end

  desc "Show one GTM API's best plans: API=email-finder [LIMIT=10]"
  task :best, [:api, :limit] => :environment do |_, args|
    Datacircle::Tasks.run { |t| t.best(args[:api] || ENV["API"], limit: args[:limit] || ENV["LIMIT"]) }
  end

  desc "Search the plans of every GTM API: [QUERY=hunter] [API=email-finder] [SORT=score|provider|price] [LIMIT=10] [OFFSET=0]"
  task :plans, [:query] => :environment do |_, args|
    Datacircle::Tasks.run do |t|
      t.plans(query: args[:query] || ENV["QUERY"], api: ENV["API"], sort: ENV["SORT"], limit: ENV["LIMIT"], offset: ENV["OFFSET"])
    end
  end

  desc "Show the GTM APIs one provider sells and its rank on each: PROVIDER=bright-data [BEST=1]"
  task :provider, [:provider] => :environment do |_, args|
    Datacircle::Tasks.run { |t| t.provider(args[:provider] || ENV["PROVIDER"], best: %w[1 true yes].include?(ENV["BEST"].to_s.downcase)) }
  end
end
