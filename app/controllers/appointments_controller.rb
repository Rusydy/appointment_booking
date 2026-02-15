class AppointmentsController < ApplicationController
  include ApiErrorHandling

  # POST /appointments
  # Creates a new appointment with race condition protection
  #
  # Request body:
  #   {
  #     "appointment": {
  #       "doctor_id": 1,
  #       "patient_id": 2,
  #       "start_time": "2026-03-15T14:30:00Z",
  #       "end_time": "2026-03-15T15:30:00Z"
  #     }
  #   }
  #
  # Success response (201):
  #   Returns appointment JSON with id, timestamps, etc.
  #
  # Failure response (422/409/400):
  #   Returns { "errors": { "field": ["error message"] } }
  def create
    validate_datetime_params!

    result = AppointmentCreator.call(appointment_params)

    if result.success?
      render json: result.appointment, status: :created
    else
      render_validation_errors(result.errors)
    end
  end

  private

  # Strong parameters for appointment creation
  # Accepts: doctor_id, patient_id, start_time (ISO8601), end_time (ISO8601)
  def appointment_params
    params.require(:appointment).permit(:doctor_id, :patient_id, :start_time, :end_time)
  end

  # Validate datetime parameters before processing
  def validate_datetime_params!
    return unless params[:appointment]

    [:start_time, :end_time].each do |field|
      value = params[:appointment][field]
      next if value.blank?

      begin
        Time.parse(value.to_s)
      rescue ArgumentError
        raise ArgumentError, "Invalid datetime format for #{field}"
      end
    end
  end
end
