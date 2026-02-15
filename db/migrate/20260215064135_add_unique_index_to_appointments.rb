class AddUniqueIndexToAppointments < ActiveRecord::Migration[8.1]
  def change
    add_index :appointments, [:doctor_id, :start_time], unique: true, name: 'index_appointments_on_doctor_id_and_start_time'
  end
end
