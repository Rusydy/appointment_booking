# frozen_string_literal: true

class AddIndexesToAppointments < ActiveRecord::Migration[8.1]
  def change
    # Index for querying appointments by doctor
    # Used for: finding all appointments for a specific doctor
    add_index :appointments, :doctor_id unless index_exists?(:appointments, :doctor_id)

    # Index for querying appointments by patient
    # Used for: retrieving patient appointment history
    add_index :appointments, :patient_id unless index_exists?(:appointments, :patient_id)

    # Index for date range queries
    # Used for: finding appointments within a specific time range
    add_index :appointments, :start_time unless index_exists?(:appointments, :start_time)

    # Note: Composite index on [doctor_id, start_time] already exists
    # from previous migration - used for overlap detection queries
  end
end
