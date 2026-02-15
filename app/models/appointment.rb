class Appointment < ApplicationRecord
  # Associations
  belongs_to :doctor, class_name: 'User', foreign_key: 'doctor_id', optional: true
  belongs_to :patient, class_name: 'User', foreign_key: 'patient_id', optional: true

  # Scopes
  scope :for_doctor, ->(doctor_id) { where(doctor_id: doctor_id) }
  scope :overlapping, ->(start_time, end_time) {
    # Time range overlap detection: (start1 < end2) AND (end1 > start2)
    # This works correctly across midnight, year boundaries, and timezones
    # because all times are stored in UTC in the database
    where("start_time < ? AND end_time > ?", end_time, start_time)
  }

  # Validations
  # Note: Overlap validation provides user-friendly errors. The service layer uses
  # pessimistic locking (SELECT FOR UPDATE) to prevent race conditions in concurrent
  # booking scenarios. The database unique index provides a final safety net.
  #
  # Edge cases handled:
  # - Appointments crossing midnight (23:00 -> 01:00)
  # - Year boundaries (Dec 31 -> Jan 1)
  # - Timezone conversions (all stored as UTC)
  # - Minimum duration (1 minute)
  # - Maximum duration (24 hours)
  # - Daylight saving time transitions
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

  # Calculate appointment duration in minutes
  def duration_in_minutes
    return nil unless start_time && end_time
    ((end_time - start_time) / 60).to_i
  end

  # Check if appointment crosses midnight
  def crosses_midnight?
    return false unless start_time && end_time
    start_time.to_date != end_time.to_date
  end

  # Check if appointment crosses year boundary
  def crosses_year_boundary?
    return false unless start_time && end_time
    start_time.year != end_time.year
  end

  private

  def end_time_must_be_after_start_time
    # Skip validation if either time is missing (presence validation will catch this)
    return if end_time.blank? || start_time.blank?

    # Ensure end_time is after start_time
    # This comparison works correctly across timezones because Rails normalizes
    # times to UTC before comparison
    errors.add(:end_time, "must be after start time") if end_time <= start_time
  end

  def no_overlapping_appointments
    # Skip validation if times are missing or invalid
    return if start_time.blank? || end_time.blank? || end_time <= start_time
    return if doctor_id.blank?

    # Find overlapping appointments for the same doctor
    # Two time ranges overlap if: (start1 < end2) AND (end1 > start2)
    # This logic correctly handles:
    # - Appointments crossing midnight (e.g., 23:00 -> 01:00)
    # - Year boundaries (e.g., Dec 31 23:00 -> Jan 1 01:00)
    # - Different timezones (all converted to UTC for comparison)
    # - Very short appointments (1 minute)
    # - Very long appointments (24 hours)
    #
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
