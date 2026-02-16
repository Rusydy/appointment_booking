class Appointment < ApplicationRecord
  # Associations
  belongs_to :doctor, class_name: 'User', foreign_key: 'doctor_id', optional: true
  belongs_to :patient, class_name: 'User', foreign_key: 'patient_id', optional: true

  # Cache invalidation callbacks
  after_create :invalidate_cache
  after_update :invalidate_cache
  after_destroy :invalidate_cache

  # Scopes
  scope :for_doctor, ->(doctor_id) { where(doctor_id: doctor_id) }
  scope :for_patient, ->(patient_id) { where(patient_id: patient_id) }
  scope :overlapping, ->(start_time, end_time) {
    # Time range overlap detection: (start1 < end2) AND (end1 > start2)
    # This works correctly across midnight, year boundaries, and timezones
    # because all times are stored in UTC in the database
    where("start_time < ? AND end_time > ?", end_time, start_time)
  }
  scope :in_date_range, ->(start_date, end_date) {
    where("start_time >= ? AND start_time <= ?", start_date, end_date)
  }
  scope :upcoming, -> { where("start_time > ?", Time.current).order(:start_time) }
  scope :past, -> { where("start_time < ?", Time.current).order(start_time: :desc) }
  scope :today, -> {
    where("DATE(start_time) = ?", Date.current)
  }

  # Eager loading scopes - prevent N+1 queries
  # Use includes for standard loading (uses separate queries)
  scope :with_doctor, -> { includes(:doctor) }
  scope :with_patient, -> { includes(:patient) }
  scope :with_associations, -> { includes(:doctor, :patient) }

  # Use preload when you know you won't filter on the association
  scope :with_preloaded_doctor, -> { preload(:doctor) }
  scope :with_preloaded_patient, -> { preload(:patient) }
  scope :with_preloaded_associations, -> { preload(:doctor, :patient) }

  # Use eager_load when you need to filter on associations (uses LEFT OUTER JOIN)
  scope :with_eager_loaded_associations, -> { eager_load(:doctor, :patient) }

  # Optimized query methods
  # See doc/query_optimization_patterns.md for detailed documentation

  # Get only IDs efficiently (uses pluck instead of loading full objects)
  def self.ids_only
    pluck(:id)
  end

  # Check for existence efficiently (uses EXISTS instead of COUNT)
  def self.any_overlapping?(doctor_id, start_time, end_time)
    for_doctor(doctor_id).overlapping(start_time, end_time).exists?
  end

  # Get appointment statistics efficiently (uses database aggregations)
  def self.statistics_for_doctor(doctor_id)
    scope = where(doctor_id: doctor_id)
    {
      total_count: scope.count,
      earliest_appointment: scope.minimum(:start_time),
      latest_appointment: scope.maximum(:start_time),
      average_duration_minutes: scope.average("(julianday(end_time) - julianday(start_time)) * 24 * 60")&.to_f
    }
  end

  # Get appointments per doctor efficiently (uses GROUP BY)
  def self.count_by_doctor
    group(:doctor_id).count
  end

  # Get appointments per patient efficiently
  def self.count_by_patient
    group(:patient_id).count
  end

  # Batch process appointments efficiently (uses find_each)
  def self.process_in_batches(batch_size: 1000, &block)
    find_each(batch_size: batch_size, &block)
  end

  # Get minimal appointment data for lists (uses select)
  def self.list_view
    select(:id, :doctor_id, :patient_id, :start_time, :end_time)
  end

  # Get appointments with only times (for calendar views)
  def self.calendar_view
    select(:id, :start_time, :end_time)
  end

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

  # Invalidate caches when appointment changes
  def invalidate_cache
    AppointmentCache.invalidate_appointment_caches(self)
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
