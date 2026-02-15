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
      @appointment = Appointment.new(@params)

      if @appointment.save
        Result.success(@appointment)
      else
        Result.failure(@appointment.errors)
      end
    end
  rescue ActiveRecord::RecordInvalid => e
    Result.failure(e.record.errors)
  rescue StandardError => e
    Result.failure(base: [e.message])
  end

  # Custom Result class that extends ServiceResult with appointment accessor
  class Result < ServiceResult::Result
    def appointment
      data
    end
  end
end
