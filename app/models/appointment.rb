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

  # Override save to handle database constraint violations gracefully
  def save(**options)
    super
  rescue ActiveRecord::RecordNotUnique => e
    add_duplicate_booking_error(e)
    false
  end

  # Override save! to handle database constraint violations gracefully
  def save!(**options)
    super
  rescue ActiveRecord::RecordNotUnique => e
    add_duplicate_booking_error(e)
    raise ActiveRecord::RecordInvalid.new(self)
  end

  private

  def end_time_must_be_after_start_time
    # Skip validation if either time is missing (presence validation will catch this)
    return if end_time.blank? || start_time.blank?

    # Ensure end_time is after start_time
    errors.add(:end_time, "must be after start time") if end_time <= start_time
  end

  def add_duplicate_booking_error(exception)
    if exception.message.match?(/doctor_id_and_start_time|UNIQUE constraint failed/)
      errors.add(:base, "This time slot is already booked for this doctor")
    else
      errors.add(:base, "This time slot is already booked")
    end
  end
end
