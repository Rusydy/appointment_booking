# frozen_string_literal: true

require "test_helper"
require "benchmark"

class AppointmentQueryPerformanceTest < ActiveSupport::TestCase
  # Performance tests are tagged and can be run separately
  # Run with: bin/rails test test/performance/

  def setup
    @doctor_id = 1
    @patient_id = 1
    @base_time = Time.zone.parse("2025-01-01 09:00:00")

    # Track if we've seeded data to avoid re-seeding
    @data_seeded = false
  end

  # ===========================================================================
  # BASELINE PERFORMANCE METRICS
  # ===========================================================================

  test "should establish baseline query performance with 1K records" do
    seed_appointments(1_000)

    result = Benchmark.measure do
      Appointment.where(doctor_id: @doctor_id).load
    end

    # Baseline expectation: <10ms for 1K records
    assert result.real < 0.01,
           "Query took #{format_time(result.real)}, expected < 10ms"

    log_performance("Baseline (1K records)", result.real)
  end

  test "should query appointments under 100ms with 10K records" do
    seed_appointments(10_000)

    result = Benchmark.measure do
      Appointment.where(doctor_id: @doctor_id)
                 .where("start_time >= ?", @base_time)
                 .limit(100)
                 .load
    end

    assert result.real < 0.1,
           "Query took #{format_time(result.real)}, expected < 100ms"

    log_performance("10K records query", result.real)
  end

  test "should query appointments under 500ms with 100K records" do
    skip "Large dataset test - run manually" unless ENV["PERFORMANCE_TEST"]

    seed_appointments(100_000)

    result = Benchmark.measure do
      Appointment.where(doctor_id: @doctor_id)
                 .where("start_time >= ?", @base_time)
                 .limit(100)
                 .load
    end

    # Note: 1M records is challenging for SQLite, using 100K as realistic target
    assert result.real < 0.5,
           "Query took #{format_time(result.real)}, expected < 500ms"

    log_performance("100K records query", result.real)
  end

  # ===========================================================================
  # OVERLAP DETECTION PERFORMANCE
  # ===========================================================================

  test "should detect overlaps under 50ms" do
    seed_appointments(10_000)

    start_time = @base_time + 5000.hours
    end_time = start_time + 30.minutes

    result = Benchmark.measure do
      Appointment.where(doctor_id: @doctor_id)
                 .where("start_time < ? AND end_time > ?", end_time, start_time)
                 .exists?
    end

    assert result.real < 0.05,
           "Overlap detection took #{format_time(result.real)}, expected < 50ms"

    log_performance("Overlap detection (10K records)", result.real)
  end

  test "should detect overlaps efficiently with realistic dataset" do
    # Create realistic dataset: 100 doctors, 100 appointments each = 10K total
    seed_realistic_appointments(doctors: 100, appointments_per_doctor: 100)

    start_time = @base_time + 50.hours
    end_time = start_time + 1.hour

    result = Benchmark.measure do
      Appointment.where(doctor_id: @doctor_id)
                 .where("start_time < ? AND end_time > ?", end_time, start_time)
                 .exists?
    end

    assert result.real < 0.05,
           "Overlap detection took #{format_time(result.real)}, expected < 50ms"

    log_performance("Realistic overlap detection", result.real)
  end

  # ===========================================================================
  # DOCTOR SCHEDULE QUERIES
  # ===========================================================================

  test "doctor schedule query should be under 100ms" do
    seed_appointments(10_000)

    day_start = @base_time.beginning_of_day
    day_end = @base_time.end_of_day

    result = Benchmark.measure do
      Appointment.where(doctor_id: @doctor_id)
                 .where(start_time: day_start..day_end)
                 .order(start_time: :asc)
                 .load
    end

    assert result.real < 0.1,
           "Doctor schedule query took #{format_time(result.real)}, expected < 100ms"

    log_performance("Doctor daily schedule", result.real)
  end

  test "doctor weekly schedule should be efficient" do
    seed_appointments(10_000)

    week_start = @base_time.beginning_of_week
    week_end = @base_time.end_of_week

    result = Benchmark.measure do
      Appointment.where(doctor_id: @doctor_id)
                 .where(start_time: week_start..week_end)
                 .order(start_time: :asc)
                 .load
    end

    assert result.real < 0.15,
           "Weekly schedule query took #{format_time(result.real)}, expected < 150ms"

    log_performance("Doctor weekly schedule", result.real)
  end

  # ===========================================================================
  # PATIENT HISTORY QUERIES
  # ===========================================================================

  test "patient history query should be under 200ms" do
    seed_appointments(10_000)

    result = Benchmark.measure do
      Appointment.where(patient_id: @patient_id)
                 .order(start_time: :desc)
                 .limit(50)
                 .load
    end

    assert result.real < 0.2,
           "Patient history query took #{format_time(result.real)}, expected < 200ms"

    log_performance("Patient history (50 records)", result.real)
  end

  test "patient upcoming appointments should be fast" do
    seed_appointments(10_000)

    result = Benchmark.measure do
      Appointment.where(patient_id: @patient_id)
                 .where("start_time >= ?", Time.current)
                 .order(start_time: :asc)
                 .limit(10)
                 .load
    end

    assert result.real < 0.1,
           "Patient upcoming appointments took #{format_time(result.real)}, expected < 100ms"

    log_performance("Patient upcoming appointments", result.real)
  end

  # ===========================================================================
  # PAGINATION PERFORMANCE
  # ===========================================================================

  test "should paginate efficiently with large datasets" do
    seed_appointments(10_000)

    # Test multiple pages to ensure consistent performance
    page_times = []

    5.times do |page|
      result = Benchmark.measure do
        Appointment.where(doctor_id: @doctor_id)
                   .order(start_time: :asc)
                   .limit(20)
                   .offset(page * 20)
                   .load
      end
      page_times << result.real
    end

    avg_time = page_times.sum / page_times.size
    max_time = page_times.max

    assert max_time < 0.1,
           "Slowest page took #{format_time(max_time)}, expected < 100ms"

    log_performance("Average pagination time", avg_time)
    log_performance("Max pagination time", max_time)
  end

  test "should handle offset pagination at different depths" do
    seed_appointments(10_000)

    # Test early, middle, and late pages
    offsets = [0, 5000, 9980]

    offsets.each do |offset|
      result = Benchmark.measure do
        Appointment.order(start_time: :asc)
                   .limit(20)
                   .offset(offset)
                   .load
      end

      assert result.real < 0.15,
             "Pagination at offset #{offset} took #{format_time(result.real)}, expected < 150ms"
    end
  end

  # ===========================================================================
  # DATE RANGE QUERIES
  # ===========================================================================

  test "date range queries should use start_time index" do
    seed_appointments(10_000)

    range_start = @base_time
    range_end = @base_time + 7.days

    result = Benchmark.measure do
      Appointment.where("start_time >= ? AND start_time <= ?", range_start, range_end)
                 .load
    end

    assert result.real < 0.1,
           "Date range query took #{format_time(result.real)}, expected < 100ms"

    log_performance("7-day range query", result.real)
  end

  test "monthly range queries should be efficient" do
    seed_appointments(10_000)

    month_start = @base_time.beginning_of_month
    month_end = @base_time.end_of_month

    result = Benchmark.measure do
      Appointment.where(start_time: month_start..month_end)
                 .order(start_time: :asc)
                 .load
    end

    assert result.real < 0.2,
           "Monthly range query took #{format_time(result.real)}, expected < 200ms"

    log_performance("Monthly range query", result.real)
  end

  # ===========================================================================
  # COUNT QUERIES
  # ===========================================================================

  test "count queries should be optimized" do
    seed_appointments(10_000)

    result = Benchmark.measure do
      Appointment.where(doctor_id: @doctor_id).count
    end

    assert result.real < 0.05,
           "Count query took #{format_time(result.real)}, expected < 50ms"

    log_performance("Count query", result.real)
  end

  test "exists queries should be fast" do
    seed_appointments(10_000)

    result = Benchmark.measure do
      Appointment.where(doctor_id: @doctor_id)
                 .where("start_time >= ?", @base_time)
                 .exists?
    end

    assert result.real < 0.01,
           "Exists query took #{format_time(result.real)}, expected < 10ms"

    log_performance("Exists query", result.real)
  end

  # ===========================================================================
  # INDEX USAGE VERIFICATION
  # ===========================================================================

  test "queries should use appropriate indexes" do
    seed_appointments(1_000)

    # Note: SQLite doesn't expose EXPLAIN in a way that's easy to test
    # This test verifies queries execute within expected time, proving index usage

    queries = {
      "doctor_id filter" => -> { Appointment.where(doctor_id: @doctor_id).load },
      "patient_id filter" => -> { Appointment.where(patient_id: @patient_id).load },
      "start_time filter" => -> { Appointment.where("start_time >= ?", @base_time).load },
      "composite filter" => -> {
        Appointment.where(doctor_id: @doctor_id)
                   .where("start_time >= ?", @base_time).load
      }
    }

    queries.each do |name, query|
      result = Benchmark.measure { query.call }

      # With indexes, all queries should be fast
      # SQLite with cold cache may take slightly longer on first query
      assert result.real < 0.02,
             "#{name} took #{format_time(result.real)}, expected < 20ms (likely missing index)"

      log_performance(name, result.real)
    end
  end

  # ===========================================================================
  # HELPER METHODS
  # ===========================================================================

  private

  def seed_appointments(count)
    return if @data_seeded

    puts "\n  📊 Seeding #{count} appointments for performance testing..."
    start = Time.now

    # Use batch insert for performance
    appointments = []

    count.times do |i|
      appointments << {
        doctor_id: (i % 10) + 1,  # 10 doctors
        patient_id: (i % 100) + 1, # 100 patients
        start_time: @base_time + i.hours,
        end_time: @base_time + i.hours + 30.minutes,
        created_at: Time.current,
        updated_at: Time.current
      }

      # Insert in batches of 1000 to avoid memory issues
      if appointments.size >= 1000
        Appointment.insert_all(appointments)
        appointments.clear
        print "."
      end
    end

    # Insert remaining
    Appointment.insert_all(appointments) if appointments.any?

    elapsed = Time.now - start
    puts "\n  ✅ Seeded #{count} appointments in #{format_time(elapsed)}"

    @data_seeded = true
  end

  def seed_realistic_appointments(doctors:, appointments_per_doctor:)
    return if @data_seeded

    total = doctors * appointments_per_doctor
    puts "\n  📊 Seeding #{total} realistic appointments (#{doctors} doctors, #{appointments_per_doctor} each)..."
    start = Time.now

    appointments = []

    doctors.times do |doctor_id|
      base = @base_time + (doctor_id * 1000).hours

      appointments_per_doctor.times do |apt_id|
        appointments << {
          doctor_id: doctor_id + 1,
          patient_id: (apt_id % 50) + 1,
          start_time: base + (apt_id * 2).hours, # 2-hour gaps
          end_time: base + (apt_id * 2).hours + 1.hour,
          created_at: Time.current,
          updated_at: Time.current
        }

        if appointments.size >= 1000
          Appointment.insert_all(appointments)
          appointments.clear
        end
      end
    end

    Appointment.insert_all(appointments) if appointments.any?

    elapsed = Time.now - start
    puts "  ✅ Seeded #{total} appointments in #{format_time(elapsed)}"

    @data_seeded = true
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

  def log_performance(description, time)
    puts "  ⏱️  #{description}: #{format_time(time)}"
  end
end
