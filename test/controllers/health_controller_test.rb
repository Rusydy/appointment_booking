require "test_helper"

class HealthControllerTest < ActionDispatch::IntegrationTest
  test "should return health check status" do
    get health_path

    assert_response :success
    assert_equal 'application/json; charset=utf-8', response.content_type

    json_response = JSON.parse(response.body)
    assert_equal "ok", json_response["status"]
    assert_not_nil json_response["timestamp"]
  end

  test "should return database connectivity status" do
    get health_path

    json_response = JSON.parse(response.body)
    assert_equal "connected", json_response.dig("database", "status")
    assert_equal "SQLite", json_response.dig("database", "adapter")
  end

  test "should return environment information" do
    get health_path

    json_response = JSON.parse(response.body)
    assert_equal "test", json_response["environment"]
    assert_not_nil json_response["rails_version"]
    assert_not_nil json_response["ruby_version"]
  end

  test "should handle database disconnection gracefully" do
    # Simulate database error using mocha to stub the execute method
    ActiveRecord::Base.connection.stubs(:execute).raises(ActiveRecord::ConnectionNotEstablished.new("Connection failed"))

    get health_path

    json_response = JSON.parse(response.body)
    assert_equal "disconnected", json_response.dig("database", "status")
    assert_not_nil json_response.dig("database", "error")
  end
end
