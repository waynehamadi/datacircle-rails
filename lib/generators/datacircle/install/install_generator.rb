# frozen_string_literal: true

require "rails/generators"

module Datacircle
  module Generators
    # bin/rails generate datacircle:install
    class InstallGenerator < ::Rails::Generators::Base
      source_root File.expand_path("templates", __dir__)
      desc "Adds config/initializers/datacircle.rb, where Datacircle's client is set up."

      def copy_initializer
        template "datacircle.rb", "config/initializers/datacircle.rb"
      end
    end
  end
end
