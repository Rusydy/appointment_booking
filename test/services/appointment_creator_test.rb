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
end
