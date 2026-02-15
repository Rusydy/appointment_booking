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
end
