require "test_helper"

class AppointmentCreatorTest < ActiveSupport::TestCase
  test "should create appointment with valid params" do
    params = {
      doctor_id: 1,
      patient_id: 2,
      start_time: 1.day.from_now,
      end_time: 1.day.from_now + 1.hour
    }

    result = AppointmentCreator.call(params)

    assert result.success?
    assert_not_nil result.appointment
    assert_equal 1, result.appointment.doctor_id
    assert_equal 2, result.appointment.patient_id
    assert result.appointment.persisted?
  end

  test "should return failure for invalid params" do
    params = {
      doctor_id: nil,
      patient_id: 2,
      start_time: 1.day.from_now,
      end_time: 1.day.from_now + 1.hour
    }

    result = AppointmentCreator.call(params)

    assert result.failure?
    assert_not result.success?
    assert_nil result.appointment
    assert result.errors.present?
    assert_includes result.errors[:doctor_id], "can't be blank"
  end

  test "should return failure for overlapping appointment" do
    start_time = 1.day.from_now
    end_time = start_time + 1.hour

    # Create first appointment using the service
    first_params = {
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    }
    first_result = AppointmentCreator.call(first_params)
    assert first_result.success?, "First appointment should be created successfully"

    # Try to create overlapping appointment with exact same time
    params = {
      doctor_id: 1,
      patient_id: 2,
      start_time: start_time,
      end_time: end_time
    }

    result = AppointmentCreator.call(params)

    assert result.failure?
    assert_nil result.appointment
    assert result.errors.present?
    assert result.errors[:base].any? { |msg| msg.include?("overlaps with an existing appointment") }
  end

  test "should rollback on error" do
    initial_count = Appointment.count

    params = {
      doctor_id: 1,
      patient_id: 2,
      start_time: 1.day.from_now + 1.hour,
      end_time: 1.day.from_now  # Invalid: end_time before start_time
    }

    result = AppointmentCreator.call(params)

    assert result.failure?
    assert_equal initial_count, Appointment.count, "Should not have created appointment"
  end

  test "should return structured result object" do
    params = {
      doctor_id: 1,
      patient_id: 2,
      start_time: 1.day.from_now,
      end_time: 1.day.from_now + 1.hour
    }

    result = AppointmentCreator.call(params)

    assert_respond_to result, :success?
    assert_respond_to result, :failure?
    assert_respond_to result, :appointment
    assert_respond_to result, :errors
  end

  test "should handle end_time before start_time" do
    params = {
      doctor_id: 1,
      patient_id: 2,
      start_time: 1.day.from_now + 1.hour,
      end_time: 1.day.from_now
    }

    result = AppointmentCreator.call(params)

    assert result.failure?
    assert_includes result.errors[:end_time], "must be after start time"
  end

  test "should validate all required fields" do
    params = {}

    result = AppointmentCreator.call(params)

    assert result.failure?
    assert result.errors[:doctor_id].present?
    assert result.errors[:patient_id].present?
    assert result.errors[:start_time].present?
    assert result.errors[:end_time].present?
  end

  # Race Condition Prevention Tests
  test "should prevent race condition with concurrent requests" do
    start_time = 1.day.from_now
    end_time = start_time + 1.hour

    params = {
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    }

    # Simulate concurrent requests using threads
    results = []
    mutex = Mutex.new
    ready = ConditionVariable.new
    ready_count = 0

    threads = 2.times.map do
      Thread.new do
        # Synchronize thread start to maximize race condition likelihood
        mutex.synchronize do
          ready_count += 1
          ready.wait(mutex) if ready_count < 2
          ready.signal
        end
        result = AppointmentCreator.call(params)
        mutex.synchronize { results << result }
      end
    end

    threads.each(&:join)

    # Only one should succeed
    successes = results.count(&:success?)
    failures = results.count(&:failure?)

    assert_equal 1, successes, "Expected exactly one successful booking"
    assert_equal 1, failures, "Expected exactly one failed booking"

    # The failed one should have overlap error
    failed_result = results.find(&:failure?)
    assert failed_result.errors[:base].any? { |msg| msg.include?("overlaps") || msg.include?("already booked") }
  end

  test "should allow only one of two simultaneous bookings for same slot" do
    start_time = 1.day.from_now
    end_time = start_time + 1.hour

    # Two different patients trying to book same doctor at same time
    params1 = {
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    }

    params2 = {
      doctor_id: 1,
      patient_id: 2,
      start_time: start_time,
      end_time: end_time
    }

    # Simulate near-simultaneous requests
    results = []
    mutex = Mutex.new
    ready = ConditionVariable.new
    ready_count = 0

    threads = [
      Thread.new do
        mutex.synchronize do
          ready_count += 1
          ready.wait(mutex) if ready_count < 2
          ready.signal
        end
        result = AppointmentCreator.call(params1)
        mutex.synchronize { results << result }
      end,
      Thread.new do
        mutex.synchronize do
          ready_count += 1
          ready.wait(mutex) if ready_count < 2
          ready.signal
        end
        result = AppointmentCreator.call(params2)
        mutex.synchronize { results << result }
      end
    ]

    threads.each(&:join)

    # Verify only one succeeded
    successes = results.select(&:success?)
    failures = results.select(&:failure?)

    assert_equal 1, successes.count, "Expected exactly one successful booking"
    assert_equal 1, failures.count, "Expected exactly one failed booking"

    # Verify only one appointment was created
    appointments = Appointment.where(doctor_id: 1, start_time: start_time)
    assert_equal 1, appointments.count
  end

  test "should handle deadlock gracefully" do
    start_time1 = 1.day.from_now
    start_time2 = 1.day.from_now + 2.hours

    # Create appointments in different order in concurrent threads
    # This could potentially cause deadlock without proper handling
    results = []

    thread1 = Thread.new do
      results << AppointmentCreator.call(
        doctor_id: 1,
        patient_id: 1,
        start_time: start_time1,
        end_time: start_time1 + 1.hour
      )
    end

    thread2 = Thread.new do
      results << AppointmentCreator.call(
        doctor_id: 1,
        patient_id: 2,
        start_time: start_time2,
        end_time: start_time2 + 1.hour
      )
    end

    # Should complete without deadlock
    assert_nothing_raised do
      thread1.join
      thread2.join
    end

    # Both should succeed since they don't overlap
    assert_equal 2, results.count(&:success?)
  end

  test "should lock only relevant doctor's schedule" do
    start_time = 1.day.from_now
    end_time = start_time + 1.hour

    # Two different doctors, same time
    params_doctor1 = {
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    }

    params_doctor2 = {
      doctor_id: 2,
      patient_id: 2,
      start_time: start_time,
      end_time: end_time
    }

    # Should not block each other
    results = []
    threads = [
      Thread.new { results << AppointmentCreator.call(params_doctor1) },
      Thread.new { results << AppointmentCreator.call(params_doctor2) }
    ]

    threads.each(&:join)

    # Both should succeed
    assert_equal 2, results.count(&:success?), "Both appointments should succeed for different doctors"
    assert_equal 0, results.count(&:failure?)
  end
end
