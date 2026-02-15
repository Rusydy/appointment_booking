class AppointmentsController < ApplicationController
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
  # Failure response (422):
  #   Returns { "errors": { "field": ["error message"] } }
  def create
    result = AppointmentCreator.call(appointment_params)

    if result.success?
      render json: result.appointment, status: :created
    else
      render json: { errors: result.errors }, status: :unprocessable_entity
    end
  end

  private

  # Strong parameters for appointment creation
  # Accepts: doctor_id, patient_id, start_time (ISO8601), end_time (ISO8601)
  def appointment_params
    params.require(:appointment).permit(:doctor_id, :patient_id, :start_time, :end_time)
  end
end
