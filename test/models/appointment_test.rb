require "test_helper"

class AppointmentTest < ActiveSupport::TestCase
  test "should create valid appointment" do
    appointment = Appointment.new(
      doctor_id: 1,
      patient_id: 1,
      start_time: Time.current,
      end_time: Time.current + 1.hour
    )

    assert appointment.save
    assert_not_nil appointment.id
  end

  test "should have required fields" do
    appointment = Appointment.new

    assert_not appointment.valid?
    assert_includes appointment.errors[:doctor_id], "can't be blank"
    assert_includes appointment.errors[:patient_id], "can't be blank"
    assert_includes appointment.errors[:start_time], "can't be blank"
    assert_includes appointment.errors[:end_time], "can't be blank"
  end

  test "should belong to doctor" do
    assert_respond_to Appointment.new, :doctor
  end

  test "should belong to patient" do
    assert_respond_to Appointment.new, :patient
  end

  test "should have timestamps" do
    appointment = Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: Time.current,
      end_time: Time.current + 1.hour
    )

    assert_not_nil appointment.created_at
    assert_not_nil appointment.updated_at
  end

  test "should require doctor_id" do
    appointment = Appointment.new(
      patient_id: 1,
      start_time: Time.current,
      end_time: Time.current + 1.hour
    )

    assert_not appointment.valid?
    assert_includes appointment.errors[:doctor_id], "can't be blank"
  end

  test "should require patient_id" do
    appointment = Appointment.new(
      doctor_id: 1,
      start_time: Time.current,
      end_time: Time.current + 1.hour
    )

    assert_not appointment.valid?
    assert_includes appointment.errors[:patient_id], "can't be blank"
  end

  test "should require start_time" do
    appointment = Appointment.new(
      doctor_id: 1,
      patient_id: 1,
      end_time: Time.current + 1.hour
    )

    assert_not appointment.valid?
    assert_includes appointment.errors[:start_time], "can't be blank"
  end

  test "should require end_time" do
    appointment = Appointment.new(
      doctor_id: 1,
      patient_id: 1,
      start_time: Time.current
    )

    assert_not appointment.valid?
    assert_includes appointment.errors[:end_time], "can't be blank"
  end

  test "should validate end_time is after start_time" do
    appointment = Appointment.new(
      doctor_id: 1,
      patient_id: 1,
      start_time: Time.current + 1.hour,
      end_time: Time.current
    )

    assert_not appointment.valid?
    assert_includes appointment.errors[:end_time], "must be after start time"
  end

  test "should validate end_time is not equal to start_time" do
    same_time = Time.current
    appointment = Appointment.new(
      doctor_id: 1,
      patient_id: 1,
      start_time: same_time,
      end_time: same_time
    )

    assert_not appointment.valid?
    assert_includes appointment.errors[:end_time], "must be after start time"
  end

  test "should return meaningful validation errors" do
    appointment = Appointment.new

    assert_not appointment.valid?
    assert_equal 4, appointment.errors.count
    assert appointment.errors[:doctor_id].present?
    assert appointment.errors[:patient_id].present?
    assert appointment.errors[:start_time].present?
    assert appointment.errors[:end_time].present?
  end

  # Overlap Detection Tests
  test "should not allow exact time overlap for same doctor" do
    start_time = 1.day.from_now
    end_time = start_time + 1.hour

    # Create first appointment
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    # Try to create exact overlap
    overlapping = Appointment.new(
      doctor_id: 1,
      patient_id: 2,
      start_time: start_time,
      end_time: end_time
    )

    assert_not overlapping.valid?
    assert_includes overlapping.errors[:base], "This time slot overlaps with an existing appointment"
  end

  test "should not allow partial overlap (new starts during existing)" do
    start_time = 1.day.from_now
    end_time = start_time + 2.hours

    # Create first appointment
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    # Try to create appointment that starts during existing
    overlapping = Appointment.new(
      doctor_id: 1,
      patient_id: 2,
      start_time: start_time + 1.hour,
      end_time: end_time + 1.hour
    )

    assert_not overlapping.valid?
    assert_includes overlapping.errors[:base], "This time slot overlaps with an existing appointment"
  end

  test "should not allow partial overlap (new ends during existing)" do
    start_time = 1.day.from_now
    end_time = start_time + 2.hours

    # Create first appointment
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    # Try to create appointment that ends during existing
    overlapping = Appointment.new(
      doctor_id: 1,
      patient_id: 2,
      start_time: start_time - 1.hour,
      end_time: start_time + 1.hour
    )

    assert_not overlapping.valid?
    assert_includes overlapping.errors[:base], "This time slot overlaps with an existing appointment"
  end

  test "should not allow contained appointment (new inside existing)" do
    start_time = 1.day.from_now
    end_time = start_time + 3.hours

    # Create first appointment
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    # Try to create appointment inside existing
    overlapping = Appointment.new(
      doctor_id: 1,
      patient_id: 2,
      start_time: start_time + 1.hour,
      end_time: end_time - 1.hour
    )

    assert_not overlapping.valid?
    assert_includes overlapping.errors[:base], "This time slot overlaps with an existing appointment"
  end

  test "should not allow surrounding appointment (new contains existing)" do
    start_time = 1.day.from_now
    end_time = start_time + 1.hour

    # Create first appointment
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    # Try to create appointment that surrounds existing
    overlapping = Appointment.new(
      doctor_id: 1,
      patient_id: 2,
      start_time: start_time - 1.hour,
      end_time: end_time + 1.hour
    )

    assert_not overlapping.valid?
    assert_includes overlapping.errors[:base], "This time slot overlaps with an existing appointment"
  end

  test "should allow same time for different doctors" do
    start_time = 1.day.from_now
    end_time = start_time + 1.hour

    # Create first appointment for doctor 1
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    # Create appointment for doctor 2 at same time
    appointment = Appointment.new(
      doctor_id: 2,
      patient_id: 2,
      start_time: start_time,
      end_time: end_time
    )

    assert appointment.valid?
    assert appointment.save
  end

  test "should allow back-to-back appointments (no gap required)" do
    start_time = 1.day.from_now
    end_time = start_time + 1.hour

    # Create first appointment
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    # Create back-to-back appointment (starts when first ends)
    appointment = Appointment.new(
      doctor_id: 1,
      patient_id: 2,
      start_time: end_time,
      end_time: end_time + 1.hour
    )

    assert appointment.valid?
    assert appointment.save
  end

  test "should allow overlapping appointments for same patient with different doctors" do
    start_time = 1.day.from_now
    end_time = start_time + 1.hour

    # Create first appointment with doctor 1
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    # Create overlapping appointment for same patient with doctor 2
    appointment = Appointment.new(
      doctor_id: 2,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    assert appointment.valid?
    assert appointment.save
  end

  test "should find overlapping appointments using scope" do
    start_time = 1.day.from_now
    end_time = start_time + 2.hours

    # Create appointment
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    # Test overlapping scope
    overlapping = Appointment.overlapping(start_time + 1.hour, end_time + 1.hour)
    assert_equal 1, overlapping.count

    # Test for_doctor scope
    doctor_appointments = Appointment.for_doctor(1)
    assert_equal 1, doctor_appointments.count

    # Test non-overlapping
    non_overlapping = Appointment.overlapping(end_time, end_time + 1.hour)
    assert_equal 0, non_overlapping.count
  end

  test "should have database index on doctor_id and time" do
    # Check if index exists on doctor_id, start_time
    indexes = ActiveRecord::Base.connection.indexes(:appointments)

    doctor_time_index = indexes.find do |index|
      index.columns.include?('doctor_id') && index.columns.include?('start_time')
    end

    assert_not_nil doctor_time_index, "Expected index on doctor_id and start_time"
    assert doctor_time_index.unique, "Expected unique index on doctor_id and start_time"
  end

  test "database should prevent duplicate time slots" do
    start_time = Time.current
    end_time = start_time + 1.hour

    # Create first appointment
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    # Attempt to create duplicate appointment with same doctor and time
    # Using insert_all which bypasses ActiveRecord callbacks/validations
    exception = assert_raises(ActiveRecord::RecordNotUnique) do
      Appointment.insert_all!([{
        doctor_id: 1,
        patient_id: 2,
        start_time: start_time,
        end_time: end_time,
        created_at: Time.current,
        updated_at: Time.current
      }])
    end

    assert_match(/doctor_id_and_start_time|UNIQUE constraint failed/, exception.message)
  end

  test "should handle database constraint violation gracefully" do
    start_time = Time.current
    end_time = start_time + 1.hour

    # Create first appointment
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    # Attempt to create duplicate
    duplicate = Appointment.new(
      doctor_id: 1,
      patient_id: 2,
      start_time: start_time,
      end_time: end_time
    )

    # Should return false instead of raising exception
    result = duplicate.save

    assert_not result
    assert duplicate.errors[:base].present?
    assert_includes duplicate.errors[:base].first, "overlaps with an existing appointment"
  end
end
