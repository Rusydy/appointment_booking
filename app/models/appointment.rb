class Appointment < ApplicationRecord
  # Associations
  belongs_to :doctor, class_name: 'User', foreign_key: 'doctor_id', optional: true
  belongs_to :patient, class_name: 'User', foreign_key: 'patient_id', optional: true

  # Validations
  validates :doctor_id, presence: true
  validates :patient_id, presence: true
  validates :start_time, presence: true
  validates :end_time, presence: true
end
