class Appointment < ApplicationRecord
  # Associations
  belongs_to :doctor, class_name: 'User', foreign_key: 'doctor_id', optional: true
  belongs_to :patient, class_name: 'User', foreign_key: 'patient_id', optional: true

  # Validations
  validates :doctor_id, presence: true
  validates :patient_id, presence: true
  validates :start_time, presence: true
  validates :end_time, presence: true
  validate :end_time_must_be_after_start_time

  private

  def end_time_must_be_after_start_time
    # Skip validation if either time is missing (presence validation will catch this)
    return if end_time.blank? || start_time.blank?

    # Ensure end_time is after start_time
    errors.add(:end_time, "must be after start time") if end_time <= start_time
  end
end
