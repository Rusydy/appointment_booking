class Appointment < ApplicationRecord
  # Associations
  belongs_to :doctor, class_name: 'User', foreign_key: 'doctor_id', optional: true
  belongs_to :patient, class_name: 'User', foreign_key: 'patient_id', optional: true

  # Scopes
  scope :for_doctor, ->(doctor_id) { where(doctor_id: doctor_id) }
  scope :overlapping, ->(start_time, end_time) {
    where("start_time < ? AND end_time > ?", end_time, start_time)
  }

  # Validations
  # Note: Overlap validation provides user-friendly errors. The service layer uses
  # pessimistic locking (SELECT FOR UPDATE) to prevent race conditions in concurrent
  # booking scenarios. The database unique index provides a final safety net.
  validates :doctor_id, presence: true
  validates :patient_id, presence: true
  validates :start_time, presence: true
  validates :end_time, presence: true
  validate :end_time_must_be_after_start_time
  validate :no_overlapping_appointments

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

  def no_overlapping_appointments
    # Skip validation if times are missing or invalid
    return if start_time.blank? || end_time.blank? || end_time <= start_time
    return if doctor_id.blank?

    # Find overlapping appointments for the same doctor
    # Two time ranges overlap if: (start1 < end2) AND (end1 > start2)
    # Using scopes for better performance and reusability
    overlapping = Appointment.for_doctor(doctor_id)
                            .overlapping(start_time, end_time)
                            .where.not(id: id) # Exclude current record when updating
                            .limit(1) # We only need to know if any exists

    if overlapping.exists?
      errors.add(:base, "This time slot overlaps with an existing appointment")
    end
  end

  def add_duplicate_booking_error(exception)
    if exception.message.match?(/doctor_id_and_start_time|UNIQUE constraint failed/)
      errors.add(:base, "This time slot is already booked for this doctor")
    else
      errors.add(:base, "This time slot is already booked")
    end
  end
end
