require "test_helper"

class AppointmentCacheTest < ActiveSupport::TestCase
  def setup
    # Clear cache before each test
    Rails.cache.clear

    # Create test data
    @doctor = create(:user, :doctor)
    @patient = create(:user, :patient)
    @date = Date.tomorrow

    # Create some appointments to test caching
    @appointments = []
    3.times do |i|
      @appointments << create(:appointment,
                             doctor: @doctor,
                             patient: @patient,
                             start_time: @date.to_time.change(hour: 9 + i),
                             end_time: @date.to_time.change(hour: 10 + i))
    end
  end

  def teardown
    Rails.cache.clear
  end

  # Test 1: RED - Should cache doctor available slots
  test "should cache doctor available slots" do
    # First call should hit the database and cache the result
    slots1 = AppointmentCache.doctor_available_slots(@doctor.id, @date)

    # Second call should return cached result without hitting database
    queries = track_queries do
      slots2 = AppointmentCache.doctor_available_slots(@doctor.id, @date)
      assert_equal slots1, slots2, "Cached slots should match original slots"
    end

    # Should have 0 queries since it's cached
    assert_equal 0, queries.count, "Expected 0 queries for cached result, got #{queries.count}"
  end

  # Test 2: RED - Should invalidate cache on new appointment
  test "should invalidate cache on new appointment" do
    # Cache the available slots
    slots_before = AppointmentCache.doctor_available_slots(@doctor.id, @date)

    # Verify cache exists
    cache_key = "doctor:#{@doctor.id}:slots:#{@date}"
    assert Rails.cache.exist?(cache_key), "Cache should exist after fetching slots"

    # Create a new appointment
    new_appointment = create(:appointment,
                            doctor: @doctor,
                            patient: @patient,
                            start_time: @date.to_time.change(hour: 14),
                            end_time: @date.to_time.change(hour: 15))

    # Cache should be invalidated
    assert_not Rails.cache.exist?(cache_key), "Cache should be invalidated after new appointment"

    # Next fetch should recalculate and show different slots
    slots_after = AppointmentCache.doctor_available_slots(@doctor.id, @date)
    assert_not_equal slots_before.count, slots_after.count, "Available slots should change after new appointment"
  end

  # Test 3: RED - Should respect cache TTL
  test "should respect cache TTL" do
    # Cache with short TTL for testing
    cache_key = "doctor:#{@doctor.id}:slots:#{@date}"

    # First call caches the result
    slots1 = AppointmentCache.doctor_available_slots(@doctor.id, @date)
    assert Rails.cache.exist?(cache_key), "Cache should exist"

    # Simulate time passing beyond TTL
    travel AppointmentCache::CACHE_TTL + 1.second do
      # Cache should have expired
      # This will fetch fresh data
      slots2 = AppointmentCache.doctor_available_slots(@doctor.id, @date)

      # Should work correctly even after expiration
      assert slots2.is_a?(Array), "Should return array even after cache expiration"
    end
  end

  # Test 4: RED - Should handle cache miss gracefully
  test "should handle cache miss gracefully" do
    # Ensure cache is empty
    cache_key = "doctor:#{@doctor.id}:slots:#{@date}"
    Rails.cache.delete(cache_key)

    # Should fetch and calculate even with cache miss
    assert_nothing_raised do
      slots = AppointmentCache.doctor_available_slots(@doctor.id, @date)
      assert slots.is_a?(Array), "Should return array on cache miss"
      assert slots.any?, "Should return available slots"
    end

    # Cache should be populated after the call
    assert Rails.cache.exist?(cache_key), "Cache should be populated after fetch"
  end

  # Test 5: RED - Should use cache for repeated queries
  test "should use cache for repeated queries" do
    cache_key = "doctor:#{@doctor.id}:slots:#{@date}"

    # First call - should hit database
    queries_first = track_queries do
      AppointmentCache.doctor_available_slots(@doctor.id, @date)
    end

    assert queries_first.count > 0, "First call should execute database queries"
    assert Rails.cache.exist?(cache_key), "Cache should be populated"

    # Subsequent calls - should not hit database
    5.times do
      queries_cached = track_queries do
        AppointmentCache.doctor_available_slots(@doctor.id, @date)
      end

      assert_equal 0, queries_cached.count, "Cached calls should not execute database queries"
    end
  end

  # Test 6: GREEN - Cache should reduce query time by >65%
  test "cache should reduce query time by >65%" do
    # Measure uncached query time
    Rails.cache.clear

    uncached_times = []
    3.times do
      Rails.cache.clear
      start_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      AppointmentCache.doctor_available_slots(@doctor.id, @date)
      end_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      uncached_times << (end_time - start_time)
    end
    avg_uncached_time = uncached_times.sum / uncached_times.size

    # Measure cached query time (ensure cache is warm)
    AppointmentCache.doctor_available_slots(@doctor.id, @date)

    cached_times = []
    10.times do
      start_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      AppointmentCache.doctor_available_slots(@doctor.id, @date)
      end_time = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      cached_times << (end_time - start_time)
    end
    avg_cached_time = cached_times.sum / cached_times.size

    # Calculate performance improvement
    improvement = ((avg_uncached_time - avg_cached_time) / avg_uncached_time * 100).round(2)

    assert improvement > 65,
           "Cache should improve performance by >65%, got #{improvement}% " \
           "(uncached: #{(avg_uncached_time * 1000).round(2)}ms, cached: #{(avg_cached_time * 1000).round(2)}ms)"
  end

  # Test 7: RED - Should cache patient appointment history
  test "should cache patient appointment history" do
    # First call should cache
    history1 = AppointmentCache.patient_history(@patient.id)

    # Second call should use cache
    queries = track_queries do
      history2 = AppointmentCache.patient_history(@patient.id)
      assert_equal history1.count, history2.count, "Cached history should match"
    end

    assert_equal 0, queries.count, "Should use cache without queries"
  end

  # Test 8: RED - Should invalidate patient cache on appointment change
  test "should invalidate patient cache on appointment change" do
    # Cache patient history
    history_before = AppointmentCache.patient_history(@patient.id)

    cache_key = "patient:#{@patient.id}:history"
    assert Rails.cache.exist?(cache_key), "Patient cache should exist"

    # Create new appointment for patient
    create(:appointment,
           doctor: @doctor,
           patient: @patient,
           start_time: 2.days.from_now.change(hour: 10),
           end_time: 2.days.from_now.change(hour: 11))

    # Cache should be invalidated
    assert_not Rails.cache.exist?(cache_key), "Patient cache should be invalidated"
  end

  # Test 9: RED - Should handle concurrent cache access
  test "should handle concurrent cache access" do
    threads = []
    results = []
    mutex = Mutex.new

    # Simulate multiple concurrent requests
    10.times do
      threads << Thread.new do
        slots = AppointmentCache.doctor_available_slots(@doctor.id, @date)
        mutex.synchronize { results << slots }
      end
    end

    threads.each(&:join)

    # All results should be identical (cached)
    assert_equal 10, results.size
    assert results.all? { |r| r == results.first }, "All concurrent requests should return same cached data"
  end

  # Test 10: RED - Should have different cache keys for different dates
  test "should have different cache keys for different dates" do
    date1 = Date.tomorrow
    date2 = Date.tomorrow + 1.day

    slots1 = AppointmentCache.doctor_available_slots(@doctor.id, date1)
    slots2 = AppointmentCache.doctor_available_slots(@doctor.id, date2)

    # Both should be cached separately
    cache_key1 = "doctor:#{@doctor.id}:slots:#{date1}"
    cache_key2 = "doctor:#{@doctor.id}:slots:#{date2}"

    assert Rails.cache.exist?(cache_key1), "Date 1 cache should exist"
    assert Rails.cache.exist?(cache_key2), "Date 2 cache should exist"

    # Should be different unless by coincidence same slots available
    # (not testing equality, just that they can be cached separately)
  end

  # Test 11: RED - Should invalidate only affected date caches
  test "should invalidate only affected date caches" do
    date1 = Date.tomorrow
    date2 = Date.tomorrow + 1.day

    # Cache both dates
    AppointmentCache.doctor_available_slots(@doctor.id, date1)
    AppointmentCache.doctor_available_slots(@doctor.id, date2)

    cache_key1 = "doctor:#{@doctor.id}:slots:#{date1}"
    cache_key2 = "doctor:#{@doctor.id}:slots:#{date2}"

    assert Rails.cache.exist?(cache_key1), "Date 1 should be cached"
    assert Rails.cache.exist?(cache_key2), "Date 2 should be cached"

    # Create appointment only on date1
    create(:appointment,
           doctor: @doctor,
           patient: @patient,
           start_time: date1.to_time.change(hour: 15),
           end_time: date1.to_time.change(hour: 16))

    # Only date1 cache should be invalidated
    assert_not Rails.cache.exist?(cache_key1), "Date 1 cache should be invalidated"
    assert Rails.cache.exist?(cache_key2), "Date 2 cache should still exist"
  end

  # Test 12: RED - Should support cache invalidation on appointment destruction
  test "should support cache invalidation on appointment destruction" do
    appointment = @appointments.first
    date = appointment.start_time.to_date

    # Cache the slots
    AppointmentCache.doctor_available_slots(@doctor.id, date)
    cache_key = "doctor:#{@doctor.id}:slots:#{date}"

    assert Rails.cache.exist?(cache_key), "Cache should exist"

    # Destroy appointment
    appointment.destroy

    # Cache should be invalidated
    assert_not Rails.cache.exist?(cache_key), "Cache should be invalidated after appointment destruction"
  end

  private

  # Helper method to track SQL queries
  def track_queries(&block)
    queries = []

    subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |name, start, finish, id, payload|
      unless payload[:name]&.include?("SCHEMA") ||
             payload[:sql].include?("BEGIN") ||
             payload[:sql].include?("COMMIT") ||
             payload[:sql].include?("SAVEPOINT")
        queries << payload[:sql]
      end
    end

    block.call

    ActiveSupport::Notifications.unsubscribe(subscriber)
    queries
  end

  # Test 13: GREEN - Should track cache statistics
  test "should track cache statistics" do
    AppointmentCache.reset_stats

    # Make some cached and uncached calls
    3.times { AppointmentCache.doctor_available_slots(@doctor.id, @date) }

    stats = AppointmentCache.cache_stats

    assert_equal 1, stats[:misses], "Should have 1 cache miss (first call)"
    assert_equal 2, stats[:hits], "Should have 2 cache hits (subsequent calls)"
    assert_equal 3, stats[:total], "Total should be 3"
    assert_equal 66.67, stats[:hit_rate], "Hit rate should be 66.67%"
  end

  # Test 14: GREEN - Should reset cache statistics
  test "should reset cache statistics" do
    AppointmentCache.doctor_available_slots(@doctor.id, @date)
    AppointmentCache.doctor_available_slots(@doctor.id, @date)

    stats_before = AppointmentCache.cache_stats
    assert stats_before[:total] > 0, "Should have some stats"

    AppointmentCache.reset_stats

    stats_after = AppointmentCache.cache_stats
    assert_equal 0, stats_after[:total], "Stats should be reset to 0"
    assert_equal 0, stats_after[:hits], "Hits should be 0"
    assert_equal 0, stats_after[:misses], "Misses should be 0"
  end

  # Test 15: GREEN - Should warm cache for doctor schedule
  test "should warm cache for doctor schedule" do
    Rails.cache.clear

    # Warm cache for 3 days
    AppointmentCache.warm_cache_for_doctor(@doctor.id, days_ahead: 3)

    # Verify caches exist for next 3 days
    3.times do |i|
      date = Date.today + i.days
      cache_key = "doctor:#{@doctor.id}:slots:#{date}"
      assert Rails.cache.exist?(cache_key), "Cache should exist for day #{i}"
    end
  end

  # Test 16: GREEN - Should clear all caches
  test "should clear all caches" do
    # Create some cached data
    AppointmentCache.doctor_available_slots(@doctor.id, @date)
    AppointmentCache.patient_history(@patient.id)

    cache_key1 = "doctor:#{@doctor.id}:slots:#{@date}"
    cache_key2 = "patient:#{@patient.id}:history"

    assert Rails.cache.exist?(cache_key1), "Doctor cache should exist"
    assert Rails.cache.exist?(cache_key2), "Patient cache should exist"

    # Clear all caches
    AppointmentCache.clear_all_caches

    assert_not Rails.cache.exist?(cache_key1), "Doctor cache should be cleared"
    assert_not Rails.cache.exist?(cache_key2), "Patient cache should be cleared"

    stats = AppointmentCache.cache_stats
    assert_equal 0, stats[:total], "Stats should be reset"
  end

  # Test 17: GREEN - Integration test: complete caching workflow
  test "should demonstrate complete caching workflow" do
    AppointmentCache.reset_stats
    Rails.cache.clear

    # Step 1: First request - cache miss, should hit database
    queries_first = track_queries do
      slots = AppointmentCache.doctor_available_slots(@doctor.id, @date)
      assert slots.is_a?(Array), "Should return available slots"
      assert slots.any?, "Should have some available slots"
    end
    assert queries_first.count > 0, "First request should hit database"

    stats_after_first = AppointmentCache.cache_stats
    assert_equal 1, stats_after_first[:misses], "Should have 1 cache miss"
    assert_equal 0, stats_after_first[:hits], "Should have 0 cache hits"

    # Step 2: Second request - cache hit, no database queries
    queries_second = track_queries do
      cached_slots = AppointmentCache.doctor_available_slots(@doctor.id, @date)
      assert cached_slots.is_a?(Array), "Should return cached slots"
    end
    assert_equal 0, queries_second.count, "Second request should use cache"

    stats_after_second = AppointmentCache.cache_stats
    assert_equal 1, stats_after_second[:hits], "Should have 1 cache hit now"

    # Step 3: Create new appointment - should invalidate cache
    new_appointment = create(:appointment,
                            doctor: @doctor,
                            patient: @patient,
                            start_time: @date.to_time.change(hour: 16),
                            end_time: @date.to_time.change(hour: 17))

    cache_key = "doctor:#{@doctor.id}:slots:#{@date}"
    assert_not Rails.cache.exist?(cache_key), "Cache should be invalidated after appointment creation"

    # Step 4: Next request after invalidation - cache miss again, fresh data
    queries_after_invalidation = track_queries do
      fresh_slots = AppointmentCache.doctor_available_slots(@doctor.id, @date)
      assert fresh_slots.is_a?(Array), "Should return fresh slots"
    end
    assert queries_after_invalidation.count > 0, "Should hit database after cache invalidation"

    # Step 5: Verify cache is populated again
    assert Rails.cache.exist?(cache_key), "Cache should be repopulated"

    # Step 6: Final verification with cache hit
    queries_final = track_queries do
      AppointmentCache.doctor_available_slots(@doctor.id, @date)
    end
    assert_equal 0, queries_final.count, "Should use cache again"

    # Verify overall statistics
    final_stats = AppointmentCache.cache_stats
    assert final_stats[:total] >= 4, "Should have tracked multiple requests"
    assert final_stats[:hits] >= 2, "Should have multiple cache hits"
    assert final_stats[:misses] >= 2, "Should have multiple cache misses (first + after invalidation)"
  end
end
