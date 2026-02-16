require "test_helper"

class IndexUsageTest < ActiveSupport::TestCase
  def setup
    # Clear any previous monitoring data
    QueryMonitor.reset_stats if defined?(QueryMonitor)
    
    # Create test data
    @doctor = create(:user, :doctor)
    @patient = create(:user, :patient)
    
    # Create appointments for testing
    @appointments = []
    5.times do |i|
      @appointments << create(:appointment,
                             doctor: @doctor,
                             patient: @patient,
                             start_time: (i + 1).days.from_now.change(hour: 9),
                             end_time: (i + 1).days.from_now.change(hour: 10))
    end
  end

  # Test 1: RED - Should use indexes for common queries
  test "should use indexes for common queries" do
    queries_with_index_usage = []
    
    # Track queries and check if they use indexes
    subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |*args|
      event = ActiveSupport::Notifications::Event.new(*args)
      sql = event.payload[:sql]
      
      # Skip non-SELECT queries and schema queries
      next if sql !~ /SELECT/ || sql.include?("sqlite_master")
      
      queries_with_index_usage << {
        sql: sql,
        uses_index: QueryMonitor.uses_index?(event.payload)
      }
    end
    
    # Execute common queries that should use indexes
    Appointment.where(doctor_id: @doctor.id).to_a
    Appointment.where(patient_id: @patient.id).to_a
    Appointment.where("start_time >= ?", Time.current).to_a
    
    ActiveSupport::Notifications.unsubscribe(subscriber)
    
    # Verify indexes were used
    indexed_queries = queries_with_index_usage.select { |q| q[:uses_index] }
    assert indexed_queries.any?, "Expected at least one query to use an index"
    
    # Most queries should use indexes
    index_usage_rate = (indexed_queries.count.to_f / queries_with_index_usage.count * 100).round(2)
    assert index_usage_rate > 50, "Expected >50% index usage, got #{index_usage_rate}%"
  end

  # Test 2: RED - Should log queries not using indexes
  test "should log queries not using indexes" do
    QueryMonitor.enable_logging
    
    # Execute a query that should use an index
    Appointment.where(doctor_id: @doctor.id).to_a
    
    # Execute a query that might not use an index (full table scan)
    Appointment.where("LENGTH(created_at) > 0").to_a
    
    stats = QueryMonitor.stats
    
    assert stats[:total_queries] > 0, "Should have tracked queries"
    assert stats.key?(:queries_without_index), "Should track queries without indexes"
    
    QueryMonitor.disable_logging
  end

  # Test 3: RED - Should identify slow queries
  test "should identify slow queries" do
    QueryMonitor.reset_stats
    QueryMonitor.enable_logging
    
    # Set a low threshold to ensure we catch queries
    original_threshold = QueryMonitor.slow_query_threshold
    QueryMonitor.slow_query_threshold = 0.1 # 0.1ms - very low for testing
    
    # Execute some queries
    Appointment.all.to_a
    Appointment.includes(:doctor, :patient).limit