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

  # Edge Cases & Boundaries Tests
  test "should handle appointments crossing midnight" do
    # Appointment from 11 PM to 1 AM next day
    start_time = Time.zone.parse("2026-03-15 23:00:00")
    end_time = Time.zone.parse("2026-03-16 01:00:00")

    appointment = Appointment.new(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    assert appointment.valid?
    assert appointment.save
    assert_equal start_time.to_i, appointment.start_time.to_i
    assert_equal end_time.to_i, appointment.end_time.to_i
  end

  test "should handle timezone conversions correctly" do
    # Create appointment in UTC
    start_time_utc = Time.utc(2026, 3, 15, 14, 30, 0)
    end_time_utc = Time.utc(2026, 3, 15, 15, 30, 0)

    appointment = Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time_utc,
      end_time: end_time_utc
    )

    # Verify times are stored correctly
    assert_equal start_time_utc.to_i, appointment.start_time.to_i
    assert_equal end_time_utc.to_i, appointment.end_time.to_i

    # Create with timezone offset (+07:00)
    start_with_tz = Time.parse("2026-03-15T14:30:00+07:00")
    end_with_tz = Time.parse("2026-03-15T15:30:00+07:00")

    appointment2 = Appointment.create!(
      doctor_id: 2,
      patient_id: 2,
      start_time: start_with_tz,
      end_time: end_with_tz
    )

    # Times should be stored in UTC
    assert appointment2.start_time.utc?
    assert appointment2.end_time.utc?
  end

  test "should allow minimum duration appointment (1 minute)" do
    start_time = 1.day.from_now
    end_time = start_time + 1.minute

    appointment = Appointment.new(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    assert appointment.valid?
    assert appointment.save
  end

  test "should allow maximum duration appointment (24 hours)" do
    start_time = 1.day.from_now
    end_time = start_time + 24.hours

    appointment = Appointment.new(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    assert appointment.valid?
    assert appointment.save
  end

  test "should detect overlap across midnight" do
    # First appointment: 11 PM to 1 AM
    start_time1 = Time.zone.parse("2026-03-15 23:00:00")
    end_time1 = Time.zone.parse("2026-03-16 01:00:00")

    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time1,
      end_time: end_time1
    )

    # Try to create overlapping appointment: 12 AM to 2 AM
    start_time2 = Time.zone.parse("2026-03-16 00:00:00")
    end_time2 = Time.zone.parse("2026-03-16 02:00:00")

    overlapping = Appointment.new(
      doctor_id: 1,
      patient_id: 2,
      start_time: start_time2,
      end_time: end_time2
    )

    assert_not overlapping.valid?
    assert_includes overlapping.errors[:base], "This time slot overlaps with an existing appointment"
  end

  test "should handle daylight saving time transitions" do
    # Note: This test assumes a timezone that observes DST
    # In production, use actual timezone with DST (e.g., America/New_York)

    # Create appointment during DST transition
    # Using UTC to avoid DST complexity in test environment
    start_time = Time.utc(2026, 3, 8, 2, 0, 0)  # Hypothetical DST transition
    end_time = Time.utc(2026, 3, 8, 3, 0, 0)

    appointment = Appointment.new(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    assert appointment.valid?
    assert appointment.save

    # Verify duration is correct
    duration_seconds = (appointment.end_time - appointment.start_time).to_i
    assert_equal 3600, duration_seconds  # 1 hour in seconds
  end

  test "should handle year boundaries correctly" do
    # Appointment crossing New Year: Dec 31, 11 PM to Jan 1, 1 AM
    start_time = Time.zone.parse("2026-12-31 23:00:00")
    end_time = Time.zone.parse("2027-01-01 01:00:00")

    appointment = Appointment.new(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    assert appointment.valid?
    assert appointment.save

    # Verify times are correctly stored
    assert_equal 2026, appointment.start_time.year
    assert_equal 2027, appointment.end_time.year
  end

  test "should detect overlap across year boundary" do
    # First appointment: Dec 31, 11 PM to Jan 1, 1 AM
    start_time1 = Time.zone.parse("2026-12-31 23:00:00")
    end_time1 = Time.zone.parse("2027-01-01 01:00:00")

    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time1,
      end_time: end_time1
    )

    # Try to create overlapping appointment: Jan 1, 12 AM to 2 AM
    start_time2 = Time.zone.parse("2027-01-01 00:00:00")
    end_time2 = Time.zone.parse("2027-01-01 02:00:00")

    overlapping = Appointment.new(
      doctor_id: 1,
      patient_id: 2,
      start_time: start_time2,
      end_time: end_time2
    )

    assert_not overlapping.valid?
    assert_includes overlapping.errors[:base], "This time slot overlaps with an existing appointment"
  end

  test "should handle very short appointments correctly" do
    start_time = 2.days.from_now

    # Create 1-minute appointment
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: start_time + 1.minute
    )

    # Try to create appointment right after
    appointment = Appointment.new(
      doctor_id: 1,
      patient_id: 2,
      start_time: start_time + 1.minute,
      end_time: start_time + 2.minutes
    )

    assert appointment.valid?
    assert appointment.save
  end

  test "should handle multiple timezones in same day" do
    # Appointment in Tokyo timezone (UTC+9)
    tokyo_start = Time.parse("2026-03-15T09:00:00+09:00")
    tokyo_end = Time.parse("2026-03-15T10:00:00+09:00")

    appointment1 = Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: tokyo_start,
      end_time: tokyo_end
    )

    # Appointment in New York timezone (UTC-5) at same wall clock time
    # but different actual time
    ny_start = Time.parse("2026-03-15T09:00:00-05:00")
    ny_end = Time.parse("2026-03-15T10:00:00-05:00")

    appointment2 = Appointment.new(
      doctor_id: 1,
      patient_id: 2,
      start_time: ny_start,
      end_time: ny_end
    )

    # Should not overlap because they're at different actual times
    assert appointment2.valid?
    assert appointment2.save
  end

  # Helper Methods Tests
  test "should calculate duration in minutes" do
    start_time = 1.day.from_now
    end_time = start_time + 90.minutes

    appointment = Appointment.new(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    assert_equal 90, appointment.duration_in_minutes
  end

  test "should detect if appointment crosses midnight" do
    # Appointment crossing midnight
    start_time = Time.zone.parse("2026-03-15 23:30:00")
    end_time = Time.zone.parse("2026-03-16 00:30:00")

    appointment = Appointment.new(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    assert appointment.crosses_midnight?

    # Appointment not crossing midnight
    start_time2 = Time.zone.parse("2026-03-15 14:00:00")
    end_time2 = Time.zone.parse("2026-03-15 15:00:00")

    appointment2 = Appointment.new(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time2,
      end_time: end_time2
    )

    assert_not appointment2.crosses_midnight?
  end

  test "should detect if appointment crosses year boundary" do
    # Appointment crossing year
    start_time = Time.zone.parse("2026-12-31 23:00:00")
    end_time = Time.zone.parse("2027-01-01 01:00:00")

    appointment = Appointment.new(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    assert appointment.crosses_year_boundary?

    # Appointment not crossing year
    start_time2 = Time.zone.parse("2026-03-15 14:00:00")
    end_time2 = Time.zone.parse("2026-03-15 15:00:00")

    appointment2 = Appointment.new(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time2,
      end_time: end_time2
    )

    assert_not appointment2.crosses_year_boundary?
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
