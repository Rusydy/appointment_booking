class AppointmentCreator
  def self.call(params)
    new(params).call
  end

  def initialize(params)
    @params = params
    @appointment = nil
  end

  def call
    ActiveRecord::Base.transaction do
      # Acquire pessimistic lock on doctor's schedule to prevent race conditions
      # This ensures only one thread can book a time slot at a time for a specific doctor
      lock_doctor_schedule

      @appointment = Appointment.new(@params)

      if @appointment.save
        Result.success(@appointment)
      else
        Result.failure(@appointment.errors)
      end
    end
  rescue ActiveRecord::RecordInvalid => e
    Result.failure(e.record.errors)
  rescue ActiveRecord::Deadlocked => e
    # Handle deadlock gracefully - this can occur under very high concurrency
    Result.failure(base: ["Unable to complete booking due to high demand. Please try again."])
  rescue StandardError => e
    Result.failure(base: [e.message])
  end

  private

  def lock_doctor_schedule
    # Skip locking if essential parameters are missing
    return unless @params[:doctor_id] && @params[:start_time] && @params[:end_time]

    # Use pessimistic locking (SELECT FOR UPDATE) to prevent concurrent double-bookings
    # This locks only potentially overlapping appointments for the specific doctor
    # ensuring that concurrent requests are serialized at the database level
    #
    # Performance note: The lock is scoped to:
    # 1. Only the specific doctor (not all doctors)
    # 2. Only appointments that could overlap with the requested time slot
    # 3. This minimizes lock contention and allows concurrent bookings for different doctors
    Appointment.for_doctor(@params[:doctor_id])
               .overlapping(@params[:start_time], @params[:end_time])
               .lock
               .load # Force query execution to acquire locks immediately
  end

  # Custom Result class that extends ServiceResult with appointment accessor
  class Result < ServiceResult::Result
    def appointment
      data
    end
  end
end
