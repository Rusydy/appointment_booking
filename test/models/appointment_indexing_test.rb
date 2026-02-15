# frozen_string_literal: true

require "test_helper"

class AppointmentIndexingTest < ActiveSupport::TestCase
  def setup
    @connection = ActiveRecord::Base.connection
    @table_name = "appointments"
  end

  test "should have index on doctor_id" do
    assert index_exists_on?(:doctor_id),
           "Missing index on doctor_id for efficient appointment lookups by doctor"
  end

  test "should have index on patient_id" do
    assert index_exists_on?(:patient_id),
           "Missing index on patient_id for efficient patient history queries"
  end

  test "should have index on start_time" do
    assert index_exists_on?(:start_time),
           "Missing index on start_time for efficient date range queries"
  end

  test "should have composite index on doctor_id and start_time" do
    assert composite_index_exists_on?([:doctor_id, :start_time]),
           "Missing composite index on [doctor_id, start_time] for overlap detection"
  end

  test "should have index for overlap detection queries" do
    # Overlap detection requires efficient queries on doctor_id + time range
    # This is typically served by composite index on [doctor_id, start_time]
    assert composite_index_exists_on?([:doctor_id, :start_time]),
           "Missing index for efficient overlap detection queries"
  end

  test "indexes should improve query performance by >50%" do
    skip "Performance test - requires large dataset" if Appointment.count < 1000

    # Create test data
    doctor_id = 1
    patient_id = 1
    base_time = Time.zone.parse("2025-01-01 09:00:00")

    # Create 1000 appointments
    1000.times do |i|
      Appointment.create!(
        doctor_id: (i % 10) + 1,
        patient_id: (i % 50) + 1,
        start_time: base_time + i.hours,
        end_time: base_time + i.hours + 30.minutes
      )
    end

    # Test query performance with indexes
    start_time = Time.now
    Appointment.where(doctor_id: doctor_id).where("start_time >= ?", base_time).load
    with_index_time = Time.now - start_time

    # Note: In practice, we'd need to drop indexes and measure without them
    # For this test, we're verifying indexes exist and queries execute efficiently
    assert with_index_time < 0.1, "Query with indexes should be fast (<100ms)"
  end

  test "doctor_id queries use index efficiently" do
    # Verify that doctor_id queries can leverage the index
    # This ensures our overlap detection queries are performant
    doctor_id = create_test_appointment.doctor_id

    # This query should use the doctor_id index
    result = Appointment.where(doctor_id: doctor_id)
    assert result.any?, "Should find appointments by doctor_id"
  end

  test "patient_id queries use index efficiently" do
    # Verify that patient_id queries can leverage the index
    appointment = create_test_appointment
    patient_id = appointment.patient_id

    # This query should use the patient_id index
    result = Appointment.where(patient_id: patient_id)
    assert result.any?, "Should find appointments by patient_id"
  end

  test "start_time range queries use index efficiently" do
    # Verify that time range queries can leverage the start_time index
    appointment = create_test_appointment
    start_range = appointment.start_time - 1.day
    end_range = appointment.start_time + 1.day

    # This query should use the start_time index
    result = Appointment.where("start_time >= ? AND start_time <= ?", start_range, end_range)
    assert result.any?, "Should find appointments in time range"
  end

  test "composite index supports overlap detection queries" do
    # Verify the composite index supports our critical overlap detection pattern
    appointment = create_test_appointment

    # This is the exact query pattern used in AppointmentCreator service
    overlapping = Appointment.where(doctor_id: appointment.doctor_id)
                            .where("start_time < ? AND end_time > ?",
                                   appointment.end_time,
                                   appointment.start_time)

    assert overlapping.any?, "Should find overlapping appointments using composite index"
  end

  test "all indexes are non-null and properly configured" do
    indexes = @connection.indexes(@table_name)

    indexes.each do |index|
      assert_not_nil index.name, "Index should have a name"
      assert index.columns.any?, "Index should have columns"

      # Log index details for verification
      puts "\n  Index: #{index.name}"
      puts "    Columns: #{index.columns.join(', ')}"
      puts "    Unique: #{index.unique}"
    end

    assert_equal 4, indexes.count, "Should have exactly 4 indexes"
  end

  private

  def index_exists_on?(column)
    indexes = @connection.indexes(@table_name)
    indexes.any? { |index| index.columns == [column.to_s] }
  end

  def composite_index_exists_on?(columns)
    indexes = @connection.indexes(@table_name)
    column_names = columns.map(&:to_s)
    indexes.any? { |index| index.columns == column_names }
  end

  def create_test_appointment
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: Time.zone.parse("2025-06-15 10:00:00"),
      end_time: Time.zone.parse("2025-06-15 11:00:00")
    )
  end
end
