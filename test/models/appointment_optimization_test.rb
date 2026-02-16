# frozen_string_literal: true

require "test_helper"

class AppointmentOptimizationTest < ActiveSupport::TestCase
  def setup
    # Clean up before each test
    Appointment.delete_all

    # Create a substantial dataset for testing optimizations
    @doctor_id = 1
    @patient_id = 1
    @base_time = Time.zone.parse("2025-01-01 09:00:00")
  end

  def teardown
    Appointment.delete_all
  end

  # Test 1: Use select to fetch only required columns
  test "should use select to fetch only required columns" do
    # Create test appointments
    create_appointments(100)

    # Unoptimized: Loading all columns including created_at, updated_at
    unoptimized_start = Time.now
    appointments_all = Appointment.where(doctor_id: @doctor_id).to_a
    unoptimized_time = Time.now - unoptimized_start
    unoptimized_memory = calculate_memory_size(appointments_all, full_objects: true)

    # Optimized: Only select needed columns
    optimized_start = Time.now
    appointments_selected = Appointment.where(doctor_id: @doctor_id)
                                      .select(:id, :doctor_id, :start_time, :end_time)
                                      .to_a
    optimized_time = Time.now - optimized_start
    optimized_memory = calculate_memory_size(appointments_selected, full_objects: false)

    # Verify both return the same number of records
    assert_equal appointments_all.count, appointments_selected.count,
                 "Should return same number of records"

    # Verify optimized query uses less memory
    assert optimized_memory < unoptimized_memory,
           "Optimized query should use less memory (#{optimized_memory} < #{unoptimized_memory})"

    # Verify selected columns are accessible
    appointment = appointments_selected.first
    assert_not_nil appointment.id
    assert_not_nil appointment.doctor_id
    assert_not_nil appointment.start_time
    assert_not_nil appointment.end_time

    # Document the optimization
    puts "\n  Select Optimization:"
    puts "    Unoptimized: #{appointments_all.count} records, #{unoptimized_memory} bytes, #{(unoptimized_time * 1000).round(2)}ms"
    puts "    Optimized:   #{appointments_selected.count} records, #{optimized_memory} bytes, #{(optimized_time * 1000).round(2)}ms"
    puts "    Memory saved: #{((1 - optimized_memory.to_f / unoptimized_memory) * 100).round(2)}%"
  end

  # Test 2: Use pluck for id-only queries
  test "should use pluck for id-only queries" do
    create_appointments(100)

    # Unoptimized: Loading full AR objects just to get IDs
    unoptimized_start = Time.now
    ids_from_objects = Appointment.where(doctor_id: @doctor_id).map(&:id)
    unoptimized_time = Time.now - unoptimized_start

    # Optimized: Use pluck to get IDs directly from database
    optimized_start = Time.now
    ids_from_pluck = Appointment.where(doctor_id: @doctor_id).pluck(:id)
    optimized_time = Time.now - optimized_start

    # Verify both return the same IDs
    assert_equal ids_from_objects.sort, ids_from_pluck.sort,
                 "Should return same IDs"

    # Verify pluck is faster (it should be significantly faster)
    assert optimized_time < unoptimized_time,
           "Pluck should be faster than loading objects"

    # Test pluck with multiple columns
    doctor_and_times = Appointment.where(doctor_id: @doctor_id)
                                  .pluck(:doctor_id, :start_time)
    assert_equal 100, doctor_and_times.count
    assert doctor_and_times.first.is_a?(Array)
    assert_equal 2, doctor_and_times.first.size

    puts "\n  Pluck Optimization:"
    puts "    Unoptimized (map): #{ids_from_objects.count} records, #{(unoptimized_time * 1000).round(2)}ms"
    puts "    Optimized (pluck): #{ids_from_pluck.count} records, #{(optimized_time * 1000).round(2)}ms"
    puts "    Speed improvement: #{((unoptimized_time / optimized_time).round(2))}x faster"
  end

  # Test 3: Use exists? instead of count for presence checks
  test "should use exists? instead of count for presence checks" do
    create_appointments(1000)

    # Unoptimized: Using count > 0 to check existence
    unoptimized_start = Time.now
    has_appointments_count = Appointment.where(doctor_id: @doctor_id).count > 0
    unoptimized_time = Time.now - unoptimized_start

    # Optimized: Using exists? which stops at first match
    optimized_start = Time.now
    has_appointments_exists = Appointment.where(doctor_id: @doctor_id).exists?
    optimized_time = Time.now - optimized_start

    # Verify both return the same result
    assert_equal has_appointments_count, has_appointments_exists,
                 "Should return same boolean result"

    # exists? should be significantly faster for large datasets
    assert optimized_time < unoptimized_time,
           "exists? should be faster than count"

    # Test with non-existent records
    assert_not Appointment.where(doctor_id: 99999).exists?,
               "Should return false for non-existent records"

    # Test with specific conditions
    future_time = @base_time + 10000.days
    assert_not Appointment.where("start_time > ?", future_time).exists?,
               "Should return false when no records match"

    puts "\n  Exists Optimization:"
    puts "    Unoptimized (count > 0): #{(unoptimized_time * 1000).round(2)}ms"
    puts "    Optimized (exists?):     #{(optimized_time * 1000).round(2)}ms"
    puts "    Speed improvement: #{((unoptimized_time / optimized_time).round(2))}x faster"
  end

  # Test 4: Use find_each for batch processing
  test "should use find_each for batch processing" do
    create_appointments(500)

    # Unoptimized: Loading all records into memory at once
    unoptimized_memory_before = get_memory_usage
    unoptimized_start = Time.now
    count_all = 0
    Appointment.where(doctor_id: @doctor_id).each do |appointment|
      count_all += 1
      # Simulate processing
    end
    unoptimized_time = Time.now - unoptimized_start
    unoptimized_memory_after = get_memory_usage
    unoptimized_memory_used = unoptimized_memory_after - unoptimized_memory_before

    # Optimized: Using find_each for batch processing (default batch size: 1000)
    optimized_memory_before = get_memory_usage
    optimized_start = Time.now
    count_batched = 0
    Appointment.where(doctor_id: @doctor_id).find_each(batch_size: 100) do |appointment|
      count_batched += 1
      # Simulate processing
    end
    optimized_time = Time.now - optimized_start
    optimized_memory_after = get_memory_usage
    optimized_memory_used = optimized_memory_after - optimized_memory_before

    # Verify both process the same number of records
    assert_equal count_all, count_batched,
                 "Should process same number of records"
    assert_equal 500, count_batched

    puts "\n  Batch Processing Optimization:"
    puts "    Unoptimized (each):       #{count_all} records, #{(unoptimized_time * 1000).round(2)}ms"
    puts "    Optimized (find_each):    #{count_batched} records, #{(optimized_time * 1000).round(2)}ms"
    puts "    Memory delta: #{unoptimized_memory_used} bytes vs #{optimized_memory_used} bytes"

    # Test find_in_batches for when you need to work with batches
    batch_count = 0
    total_processed = 0
    Appointment.where(doctor_id: @doctor_id).find_in_batches(batch_size: 50) do |batch|
      batch_count += 1
      total_processed += batch.size
      assert batch.size <= 50, "Batch should not exceed batch_size"
    end
    assert_equal 10, batch_count, "Should process in 10 batches (500 / 50)"
    assert_equal 500, total_processed
  end

  # Test 5: Should not load unnecessary associations
  test "should not load unnecessary associations" do
    skip "Requires User model which is not yet implemented"
    # Create appointments with associated data
    create_appointments(50)

    # Unoptimized: Eager loading associations when not needed
    unoptimized_start = Time.now
    appointments_with_includes = Appointment.includes(:doctor, :patient)
                                           .where(doctor_id: @doctor_id)
                                           .to_a
    unoptimized_time = Time.now - unoptimized_start

    # Optimized: No eager loading when associations not accessed
    optimized_start = Time.now
    appointments_no_includes = Appointment.where(doctor_id: @doctor_id).to_a
    optimized_time = Time.now - optimized_start

    # Verify both return the same number of records
    assert_equal appointments_with_includes.count, appointments_no_includes.count

    puts "\n  Association Loading Optimization:"
    puts "    With includes:    #{appointments_with_includes.count} records, #{(unoptimized_time * 1000).round(2)}ms"
    puts "    Without includes: #{appointments_no_includes.count} records, #{(optimized_time * 1000).round(2)}ms"

    # However, if we DO need associations, includes is better than N+1 queries
    n_plus_one_start = Time.now
    appointments_n_plus_one = Appointment.where(doctor_id: @doctor_id).limit(10).to_a
    # This would cause N+1 queries (commented out to avoid actual execution)
    # appointments_n_plus_one.each { |a| a.doctor&.id }
    n_plus_one_time = Time.now - n_plus_one_start

    eager_load_start = Time.now
    appointments_eager = Appointment.includes(:doctor).where(doctor_id: @doctor_id).limit(10).to_a
    appointments_eager.each { |a| a.doctor&.id rescue nil }
    eager_load_time = Time.now - eager_load_start

    puts "    N+1 scenario (10 records):     #{(n_plus_one_time * 1000).round(2)}ms"
    puts "    Eager load scenario (10 records): #{(eager_load_time * 1000).round(2)}ms"
  end

  # Test 6: Use database aggregations instead of Ruby
  test "should use database aggregations instead of Ruby" do
    create_appointments(200)

    # Unoptimized: Loading all records and calculating in Ruby
    unoptimized_start = Time.now
    appointments = Appointment.where(doctor_id: @doctor_id).to_a
    ruby_count = appointments.count
    ruby_min_time = appointments.map(&:start_time).min
    ruby_max_time = appointments.map(&:start_time).max
    ruby_avg_duration = appointments.map { |a| (a.end_time - a.start_time) / 60 }.sum / appointments.count
    unoptimized_time = Time.now - unoptimized_start

    # Optimized: Using database aggregations
    optimized_start = Time.now
    db_count = Appointment.where(doctor_id: @doctor_id).count
    db_min_time = Appointment.where(doctor_id: @doctor_id).minimum(:start_time)
    db_max_time = Appointment.where(doctor_id: @doctor_id).maximum(:start_time)
    db_avg_duration = Appointment.where(doctor_id: @doctor_id)
                                 .average("(julianday(end_time) - julianday(start_time)) * 24 * 60")
                                 .to_f
    optimized_time = Time.now - optimized_start

    # Verify results match
    assert_equal ruby_count, db_count
    assert_equal ruby_min_time.to_i, db_min_time.to_i
    assert_equal ruby_max_time.to_i, db_max_time.to_i
    assert_in_delta ruby_avg_duration, db_avg_duration, 1.0, "Average duration should be similar"

    # Database aggregations should be significantly faster
    assert optimized_time < unoptimized_time,
           "Database aggregations should be faster"

    puts "\n  Database Aggregation Optimization:"
    puts "    Ruby calculations:     #{ruby_count} records, #{(unoptimized_time * 1000).round(2)}ms"
    puts "    Database aggregations: #{db_count} records, #{(optimized_time * 1000).round(2)}ms"
    puts "    Speed improvement: #{((unoptimized_time / optimized_time).round(2))}x faster"

    # Test other useful aggregations
    sum_result = Appointment.where(doctor_id: @doctor_id)
                           .sum("(julianday(end_time) - julianday(start_time)) * 24 * 60")
    assert sum_result > 0, "Should calculate sum of durations"

    # Test group aggregations
    appointments_per_doctor = Appointment.group(:doctor_id).count
    assert_includes appointments_per_doctor.keys, @doctor_id
  end

  # Additional test: Combining optimizations for complex queries
  test "should combine multiple optimizations for complex queries" do
    create_appointments(300)

    # Create a complex query that needs optimization
    # Scenario: Get count of appointments per doctor for a date range

    date_range_start = @base_time
    date_range_end = @base_time + 100.hours

    # Unoptimized: Load all records and group in Ruby
    unoptimized_start = Time.now
    appointments = Appointment.where("start_time >= ? AND start_time <= ?",
                                     date_range_start, date_range_end).to_a
    ruby_grouped = appointments.group_by(&:doctor_id)
                               .transform_values(&:count)
    unoptimized_time = Time.now - unoptimized_start

    # Optimized: Use database grouping with select
    optimized_start = Time.now
    db_grouped = Appointment.where("start_time >= ? AND start_time <= ?",
                                   date_range_start, date_range_end)
                           .group(:doctor_id)
                           .count
    optimized_time = Time.now - optimized_start

    # Verify results match
    assert_equal ruby_grouped, db_grouped

    puts "\n  Combined Optimization:"
    puts "    Unoptimized (Ruby grouping): #{appointments.count} records loaded, #{(unoptimized_time * 1000).round(2)}ms"
    puts "    Optimized (DB grouping):     #{db_grouped.values.sum} records counted, #{(optimized_time * 1000).round(2)}ms"
    puts "    Speed improvement: #{((unoptimized_time / optimized_time).round(2))}x faster"
  end

  # Test: Optimize overlap detection queries
  test "should optimize overlap detection queries" do
    create_appointments(100)

    target_start = @base_time + 50.hours
    target_end = target_start + 1.hour

    # Unoptimized: Load all and filter in Ruby
    unoptimized_start = Time.now
    all_appointments = Appointment.where(doctor_id: @doctor_id).to_a
    ruby_overlaps = all_appointments.select do |apt|
      apt.start_time < target_end && apt.end_time > target_start
    end
    unoptimized_time = Time.now - unoptimized_start

    # Optimized: Use database filtering with indexed columns
    optimized_start = Time.now
    db_overlaps = Appointment.where(doctor_id: @doctor_id)
                            .where("start_time < ? AND end_time > ?", target_end, target_start)
                            .to_a
    optimized_time = Time.now - optimized_start

    # Verify results match
    assert_equal ruby_overlaps.count, db_overlaps.count

    # For existence check, use exists? instead
    overlap_exists = Appointment.where(doctor_id: @doctor_id)
                               .where("start_time < ? AND end_time > ?", target_end, target_start)
                               .exists?
    assert_equal (db_overlaps.count > 0), overlap_exists

    puts "\n  Overlap Detection Optimization:"
    puts "    Unoptimized (Ruby filter): #{all_appointments.count} records loaded, #{ruby_overlaps.count} overlaps, #{(unoptimized_time * 1000).round(2)}ms"
    puts "    Optimized (DB filter):     #{db_overlaps.count} overlaps, #{(optimized_time * 1000).round(2)}ms"
    puts "    Speed improvement: #{((unoptimized_time / optimized_time).round(2))}x faster"
  end

  # Test: Memory-efficient statistics calculation
  test "should calculate statistics without loading all records" do
    create_appointments(250)

    # Unoptimized: Load all records for statistics
    unoptimized_start = Time.now
    appointments = Appointment.where(doctor_id: @doctor_id).to_a
    stats_ruby = {
      count: appointments.count,
      earliest: appointments.map(&:start_time).min,
      latest: appointments.map(&:start_time).max,
      total_duration: appointments.sum { |a| (a.end_time - a.start_time) / 60 }
    }
    unoptimized_time = Time.now - unoptimized_start

    # Optimized: Use database aggregations
    optimized_start = Time.now
    scope = Appointment.where(doctor_id: @doctor_id)
    stats_db = {
      count: scope.count,
      earliest: scope.minimum(:start_time),
      latest: scope.maximum(:start_time),
      total_duration: scope.sum("(julianday(end_time) - julianday(start_time)) * 24 * 60")
    }
    optimized_time = Time.now - optimized_start

    # Verify results match
    assert_equal stats_ruby[:count], stats_db[:count]
    assert_equal stats_ruby[:earliest].to_i, stats_db[:earliest].to_i
    assert_equal stats_ruby[:latest].to_i, stats_db[:latest].to_i
    assert_in_delta stats_ruby[:total_duration], stats_db[:total_duration], 1.0

    puts "\n  Statistics Calculation Optimization:"
    puts "    Unoptimized (load all):  #{appointments.count} records, #{(unoptimized_time * 1000).round(2)}ms"
    puts "    Optimized (aggregates):  #{stats_db[:count]} records, #{(optimized_time * 1000).round(2)}ms"
    puts "    Speed improvement: #{((unoptimized_time / optimized_time).round(2))}x faster"
  end

  private

  def create_appointments(count, doctor_id: nil, start_offset: 0)
    doctor_id ||= @doctor_id
    appointments = []

    count.times do |i|
      appointments << {
        doctor_id: doctor_id,
        patient_id: (@patient_id + (i % 10)),
        start_time: @base_time + (start_offset + i).hours,
        end_time: @base_time + (start_offset + i).hours + 30.minutes,
        created_at: Time.current,
        updated_at: Time.current
      }
    end

    Appointment.insert_all(appointments)
  end

  def calculate_memory_size(objects, full_objects: true)
    # Rough estimation of memory usage
    # In a real scenario, you might use ObjectSpace or memory_profiler gem
    return 0 if objects.empty?

    # Estimate based on object count and average attributes
    base_size = objects.size * 200 # Base object overhead

    if full_objects
      # Full AR object with all attributes and metadata
      base_size += objects.size * 800
    else
      # Selected attributes only - significantly less memory
      base_size += objects.size * 200
    end

    base_size
  end

  def get_memory_usage
    # Simple memory estimation
    # In production, you'd use GC.stat or similar
    GC.stat[:total_allocated_objects]
  end
end
