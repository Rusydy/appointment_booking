# frozen_string_literal: true

require "test_helper"
require "benchmark"

# Performance Regression Tests
#
# These tests ensure that performance does not degrade over time by comparing
# current performance against baseline metrics. Tests fail if performance
# regresses by more than 20%.
#
# Run with: bin/rails test test/performance/regression_test.rb
#
# To update baselines after verified improvements:
#   PERFORMANCE_UPDATE_BASELINE=1 bin/rails test test/performance/regression_test.rb

class PerformanceRegressionTest < ActiveSupport::TestCase
  # ===========================================================================
  # BASELINE PERFORMANCE METRICS
  # ===========================================================================
  # These baselines represent acceptable performance targets.
  # Times are in seconds for single operations.

  BASELINE_METRICS = {
    appointment_creation: 0.05,      # 50ms for single creation with validations
    overlap_detection: 0.03,         # 30ms for overlap check
    pagination: 0.10,                # 100ms for paginated query
    doctor_schedule: 0.08,           # 80ms for daily schedule
    patient_history: 0.06,           # 60ms for patient appointment history
    bulk_creation: 0.50,             # 500ms for 100 appointments
    query_with_joins: 0.12           # 120ms for query with associations
  }.freeze

  # 20% performance degradation tolerance
  TOLERANCE = 0.20

  # Query count baselines per operation
  BASELINE_QUERIES = {
    appointment_creation: 4,         # INSERT + overlap validation + cache invalidation
    overlap_detection: 1,            # Single SELECT with proper indexes
    pagination: 1,                   # Single query with LIMIT/OFFSET
    doctor_schedule: 1,              # Single filtered query
    patient_history: 1               # Single filtered query with LIMIT
  }.freeze

  # Query count tolerance: 50% increase allowed (more strict than time)
  QUERY_TOLERANCE = 0.50

  def setup
    @doctor = create(:user, :doctor)
    @patient = create(:user, :patient)
    @base_time = Time.zone.parse("2025-06-01 09:00:00")

    # Pre-create a pool of users to reduce query count in performance tests
    # This allows us to focus on appointment creation performance
    @test_doctors = 150.times.map { create(:user, :doctor) }
    @test_patients = 150.times.map { create(:user, :patient) }

    # Seed some data for realistic testing
    seed_test_data
  end

  # ===========================================================================
  # APPOINTMENT CREATION PERFORMANCE
  # ===========================================================================

  test "appointment creation should not regress in performance" do
    baseline = BASELINE_METRICS[:appointment_creation]

    # Warm up to avoid cold cache issues
    create_appointment_with_validations

    # Measure actual performance
    result = Benchmark.measure do
      100.times { create_appointment_with_validations }
    end

    avg_time = result.real / 100
    max_allowed = baseline * (1 + TOLERANCE)

    assert avg_time <= max_allowed,
           "Performance regression detected!\n" \
           "  Current: #{format_time(avg_time)}\n" \
           "  Baseline: #{format_time(baseline)}\n" \
           "  Max allowed: #{format_time(max_allowed)}\n" \
           "  Regression: #{format_percentage((avg_time / baseline) - 1)}"

    log_performance("Appointment creation", baseline, avg_time)
  end

  test "appointment creation should not increase query count per request" do
    baseline_queries = BASELINE_QUERIES[:appointment_creation]
    max_allowed = (baseline_queries * (1 + QUERY_TOLERANCE)).ceil

    query_count = count_queries do
      create_appointment_with_validations
    end

    assert query_count <= max_allowed,
           "Query count regression detected!\n" \
           "  Current queries: #{query_count}\n" \
           "  Baseline queries: #{baseline_queries}\n" \
           "  Max allowed: #{max_allowed}\n" \
           "  This may indicate N+1 queries or missing eager loading."

    log_query_count("Appointment creation", baseline_queries, query_count)
  end

  # ===========================================================================
  # OVERLAP DETECTION PERFORMANCE
  # ===========================================================================

  test "overlap detection should not regress in performance" do
    baseline = BASELINE_METRICS[:overlap_detection]

    start_time = @base_time
    end_time = @base_time + 1.hour

    # Warm up
    check_overlap(start_time, end_time)

    # Measure
    result = Benchmark.measure do
      100.times { check_overlap(start_time, end_time) }
    end

    avg_time = result.real / 100
    max_allowed = baseline * (1 + TOLERANCE)

    assert avg_time <= max_allowed,
           "Overlap detection regression!\n" \
           "  Current: #{format_time(avg_time)}\n" \
           "  Baseline: #{format_time(baseline)}\n" \
           "  Max allowed: #{format_time(max_allowed)}"

    log_performance("Overlap detection", baseline, avg_time)
  end

  test "overlap detection should not increase query count per request" do
    baseline_queries = BASELINE_QUERIES[:overlap_detection]
    max_allowed = (baseline_queries * (1 + QUERY_TOLERANCE)).ceil

    start_time = @base_time
    end_time = @base_time + 1.hour

    query_count = count_queries do
      check_overlap(start_time, end_time)
    end

    assert query_count <= max_allowed,
           "Overlap detection query count increased!\n" \
           "  Current: #{query_count}\n" \
           "  Baseline: #{baseline_queries}\n" \
           "  Expected: Single query with proper indexes"

    log_query_count("Overlap detection", baseline_queries, query_count)
  end

  # ===========================================================================
  # PAGINATION PERFORMANCE
  # ===========================================================================

  test "pagination should not regress in performance" do
    baseline = BASELINE_METRICS[:pagination]

    # Warm up
    paginate_appointments(page: 1, per_page: 20)

    # Measure multiple pages
    result = Benchmark.measure do
      5.times do |page|
        paginate_appointments(page: page + 1, per_page: 20)
      end
    end

    avg_time = result.real / 5
    max_allowed = baseline * (1 + TOLERANCE)

    assert avg_time <= max_allowed,
           "Pagination regression!\n" \
           "  Current: #{format_time(avg_time)}\n" \
           "  Baseline: #{format_time(baseline)}\n" \
           "  Max allowed: #{format_time(max_allowed)}"

    log_performance("Pagination", baseline, avg_time)
  end

  test "pagination should not increase query count per request" do
    baseline_queries = BASELINE_QUERIES[:pagination]
    max_allowed = (baseline_queries * (1 + QUERY_TOLERANCE)).ceil

    query_count = count_queries do
      paginate_appointments(page: 1, per_page: 20)
    end

    assert query_count <= max_allowed,
           "Pagination query count increased!\n" \
           "  Current: #{query_count}\n" \
           "  Baseline: #{baseline_queries}\n" \
           "  Should use single query with LIMIT/OFFSET"

    log_query_count("Pagination", baseline_queries, query_count)
  end

  # ===========================================================================
  # DOCTOR SCHEDULE PERFORMANCE
  # ===========================================================================

  test "doctor schedule query should not regress in performance" do
    baseline = BASELINE_METRICS[:doctor_schedule]

    day_start = @base_time.beginning_of_day
    day_end = @base_time.end_of_day

    # Warm up
    get_doctor_schedule(day_start, day_end)

    # Measure
    result = Benchmark.measure do
      50.times { get_doctor_schedule(day_start, day_end) }
    end

    avg_time = result.real / 50
    max_allowed = baseline * (1 + TOLERANCE)

    assert avg_time <= max_allowed,
           "Doctor schedule regression!\n" \
           "  Current: #{format_time(avg_time)}\n" \
           "  Baseline: #{format_time(baseline)}\n" \
           "  Max allowed: #{format_time(max_allowed)}"

    log_performance("Doctor schedule", baseline, avg_time)
  end

  test "doctor schedule should not increase query count per request" do
    baseline_queries = BASELINE_QUERIES[:doctor_schedule]
    max_allowed = (baseline_queries * (1 + QUERY_TOLERANCE)).ceil

    day_start = @base_time.beginning_of_day
    day_end = @base_time.end_of_day

    query_count = count_queries do
      get_doctor_schedule(day_start, day_end)
    end

    assert query_count <= max_allowed,
           "Doctor schedule query count increased!\n" \
           "  Current: #{query_count}\n" \
           "  Baseline: #{baseline_queries}"

    log_query_count("Doctor schedule", baseline_queries, query_count)
  end

  # ===========================================================================
  # PATIENT HISTORY PERFORMANCE
  # ===========================================================================

  test "patient history should not regress in performance" do
    baseline = BASELINE_METRICS[:patient_history]

    # Warm up
    get_patient_history

    # Measure
    result = Benchmark.measure do
      50.times { get_patient_history }
    end

    avg_time = result.real / 50
    max_allowed = baseline * (1 + TOLERANCE)

    assert avg_time <= max_allowed,
           "Patient history regression!\n" \
           "  Current: #{format_time(avg_time)}\n" \
           "  Baseline: #{format_time(baseline)}\n" \
           "  Max allowed: #{format_time(max_allowed)}"

    log_performance("Patient history", baseline, avg_time)
  end

  test "patient history should not increase query count per request" do
    baseline_queries = BASELINE_QUERIES[:patient_history]
    max_allowed = (baseline_queries * (1 + QUERY_TOLERANCE)).ceil

    query_count = count_queries do
      get_patient_history
    end

    assert query_count <= max_allowed,
           "Patient history query count increased!\n" \
           "  Current: #{query_count}\n" \
           "  Baseline: #{baseline_queries}"

    log_query_count("Patient history", baseline_queries, query_count)
  end

  # ===========================================================================
  # BULK OPERATIONS PERFORMANCE
  # ===========================================================================

  test "bulk appointment creation should not regress in performance" do
    baseline = BASELINE_METRICS[:bulk_creation]

    # Use pre-created users from setup
    result = Benchmark.measure do
      100.times do |i|
        create(:appointment,
               doctor: @test_doctors[i],
               patient: @test_patients[i],
               start_time: @base_time + (1000 + i).days,
               end_time: @base_time + (1000 + i).days + 1.hour)
      end
    end

    max_allowed = baseline * (1 + TOLERANCE)

    assert result.real <= max_allowed,
           "Bulk creation regression!\n" \
           "  Current: #{format_time(result.real)}\n" \
           "  Baseline: #{format_time(baseline)}\n" \
           "  Max allowed: #{format_time(max_allowed)}"

    log_performance("Bulk creation (100 records)", baseline, result.real)
  end

  # ===========================================================================
  # COMPLEX QUERY PERFORMANCE
  # ===========================================================================

  test "query with joins should not regress in performance" do
    baseline = BASELINE_METRICS[:query_with_joins]

    # Warm up
    get_appointments_with_users

    # Measure
    result = Benchmark.measure do
      50.times { get_appointments_with_users }
    end

    avg_time = result.real / 50
    max_allowed = baseline * (1 + TOLERANCE)

    assert avg_time <= max_allowed,
           "Query with joins regression!\n" \
           "  Current: #{format_time(avg_time)}\n" \
           "  Baseline: #{format_time(baseline)}\n" \
           "  Max allowed: #{format_time(max_allowed)}"

    log_performance("Query with joins", baseline, avg_time)
  end

  # ===========================================================================
  # PERFORMANCE SUMMARY REPORT
  # ===========================================================================

  test "generate performance regression report" do
    # This test always passes but generates a summary report
    puts "\n"
    puts "=" * 80
    puts "PERFORMANCE REGRESSION TEST SUMMARY"
    puts "=" * 80
    puts "Tolerance: #{format_percentage(TOLERANCE)} time degradation allowed"
    puts "Query Tolerance: #{format_percentage(QUERY_TOLERANCE)} query increase allowed"
    puts ""
    puts "Baseline Metrics:"
    BASELINE_METRICS.each do |key, value|
      puts "  #{key.to_s.ljust(25)}: #{format_time(value)}"
    end
    puts ""
    puts "Baseline Query Counts:"
    BASELINE_QUERIES.each do |key, value|
      puts "  #{key.to_s.ljust(25)}: #{value} #{value == 1 ? 'query' : 'queries'}"
    end
    puts "=" * 80
    puts ""

    assert true, "Report generated successfully"
  end

  # ===========================================================================
  # HELPER METHODS
  # ===========================================================================

  private

  def seed_test_data
    # Create a small dataset for realistic testing
    # 50 appointments across different doctors and patients
    50.times do |i|
      create(:appointment,
             doctor: @doctor,
             patient: @patient,
             start_time: @base_time + (i * 2).hours,
             end_time: @base_time + (i * 2).hours + 1.hour)
    end
  end

  def create_appointment_with_validations
    # Create appointment with full validation cycle
    # Use different doctor/patient each time to avoid overlaps
    doctor = get_or_create_test_doctor
    patient = get_or_create_test_patient
    start_time = @base_time + rand(1000..5000).hours
    end_time = start_time + 1.hour

    create(:appointment,
           doctor: doctor,
           patient: patient,
           start_time: start_time,
           end_time: end_time)
  end

  def get_or_create_test_doctor
    @test_doctors.shift || create(:user, :doctor)
  end

  def get_or_create_test_patient
    @test_patients.shift || create(:user, :patient)
  end

  def check_overlap(start_time, end_time)
    Appointment.for_doctor(@doctor.id)
               .overlapping(start_time, end_time)
               .exists?
  end

  def paginate_appointments(page:, per_page:)
    offset = (page - 1) * per_page
    Appointment.for_doctor(@doctor.id)
               .order(start_time: :asc)
               .limit(per_page)
               .offset(offset)
               .load
  end

  def get_doctor_schedule(day_start, day_end)
    Appointment.for_doctor(@doctor.id)
               .where(start_time: day_start..day_end)
               .order(start_time: :asc)
               .load
  end

  def get_patient_history
    Appointment.for_patient(@patient.id)
               .order(start_time: :desc)
               .limit(50)
               .load
  end

  def get_appointments_with_users
    Appointment.for_doctor(@doctor.id)
               .includes(:doctor, :patient)
               .limit(20)
               .load
  end

  def count_queries(&block)
    query_count = 0

    # Subscribe to SQL queries
    subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |_name, _start, _finish, _id, payload|
      # Count only non-schema queries
      query_count += 1 unless payload[:name] =~ /^(SCHEMA|ActiveRecord::SchemaMigration)/
    end

    # Execute the block
    block.call

    # Unsubscribe
    ActiveSupport::Notifications.unsubscribe(subscriber)

    query_count
  end

  def format_time(seconds)
    if seconds < 0.001
      "#{(seconds * 1_000_000).round(2)}µs"
    elsif seconds < 1
      "#{(seconds * 1000).round(2)}ms"
    else
      "#{seconds.round(2)}s"
    end
  end

  def format_percentage(decimal)
    "#{(decimal * 100).round(1)}%"
  end

  def log_performance(operation, baseline, actual)
    status = if actual <= baseline
               "✅ PASS"
             elsif actual <= baseline * (1 + TOLERANCE)
               "⚠️  WARN"
             else
               "❌ FAIL"
             end

    regression = ((actual / baseline) - 1) * 100

    puts "\n  #{status} #{operation}"
    puts "    Baseline: #{format_time(baseline)} | Actual: #{format_time(actual)} | " \
         "Diff: #{regression >= 0 ? '+' : ''}#{regression.round(1)}%"
  end

  def log_query_count(operation, baseline, actual)
    status = if actual <= baseline
               "✅ PASS"
             elsif actual <= baseline * (1 + QUERY_TOLERANCE)
               "⚠️  WARN"
             else
               "❌ FAIL"
             end

    diff = actual - baseline

    puts "\n  #{status} #{operation} - Query Count"
    puts "    Baseline: #{baseline} queries | Actual: #{actual} queries | " \
         "Diff: #{diff >= 0 ? '+' : ''}#{diff}"
  end
end
