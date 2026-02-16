ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "mocha/minitest"

# Configure Bullet for N+1 query detection in tests
if defined?(Bullet)
  Bullet.enable = true
  Bullet.bullet_logger = true
  Bullet.raise = true # Raise error in tests when N+1 is detected
  Bullet.add_footer = false
end

class ActiveSupport::TestCase
  # Run tests in parallel with specified workers
  parallelize(workers: :number_of_processors)

  # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
  fixtures :all

  # Add Factory Bot methods
  include FactoryBot::Syntax::Methods

  # Add more helper methods to be used by all tests here...
end

Shoulda::Matchers.configure do |config|
  config.integrate do |with|
    with.test_framework :minitest
    with.library :rails
  end
end
