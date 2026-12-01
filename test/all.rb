# frozen_string_literal: true

# Every test: ruby -Ilib -Itest test/all.rb (DATACIRCLE_LIVE=1 adds the live API's)
Dir[File.join(__dir__, "*_test.rb")].sort.each { |file| require file }
