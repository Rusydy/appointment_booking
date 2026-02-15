class AppointmentsController < ApplicationController
  include ApiErrorHandling

  # GET /appointments
  # Lists appointments with pagination and filtering
  #
  # Query parameters:
  #   - page: Page number (default: 1)
  #   - per_page: Items per page (default: 20, max: 100)
  #   - doctor_id: Filter by doctor ID
  #   - patient_id: Filter by patient ID
  #   - from: Filter by start_time >= from (ISO8601)
  #   - to: Filter by start_time <= to (ISO8601)
  #
  # Response:
  #   {
  #     "data": [...appointments...],
  #     "pagination": {
  #       "current_page": 1,
  #       "total_pages": 5,
  #       "total_count": 100,
  #       "per_page": 20,
  #       "next_page": 2,
  #       "prev_page": null,
  #       "has_more": true
  #     }
  #   }
  def index
    appointments = Appointment.all
    appointments = apply_filters(appointments)
    appointments = appointments.order(start_time: :asc)

    # Pagination with Pagy
    page = [params[:page].to_i, 1].max
    per_page = calculate_per_page

    # Pagy pagination - manually apply limit/offset
    # Pass both items and limit for correct page calculation
    pagy = Pagy.new(count: appointments.count, page: page, items: per_page, limit: per_page)
    records = appointments.offset(pagy.offset).limit(per_page)

    render json: {
      data: records,
      pagination: pagination_metadata(pagy)
    }
  end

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

  # Apply filters to appointment query
  def apply_filters(scope)
    scope = scope.where(doctor_id: params[:doctor_id]) if params[:doctor_id].present?
    scope = scope.where(patient_id: params[:patient_id]) if params[:patient_id].present?

    if params[:from].present?
      begin
        from_time = Time.parse(params[:from])
        scope = scope.where("start_time >= ?", from_time)
      rescue ArgumentError
        # Invalid date format, skip filter
      end
    end

    if params[:to].present?
      begin
        to_time = Time.parse(params[:to])
        scope = scope.where("start_time <= ?", to_time)
      rescue ArgumentError
        # Invalid date format, skip filter
      end
    end

    scope
  end

  # Calculate per_page with limits
  def calculate_per_page
    per_page = params[:per_page].to_i

    # If invalid or not provided, use default (20)
    return 20 if per_page <= 0

    # Enforce maximum (100)
    per_page = [per_page, 100].min

    # Also set max_items for Pagy to enforce the limit
    per_page
  end

  # Build pagination metadata from Pagy object
  def pagination_metadata(pagy)
    {
      current_page: pagy.page,
      total_pages: pagy.pages,
      total_count: pagy.count,
      per_page: pagy.vars[:items],
      next_page: pagy.next,
      prev_page: pagy.prev,
      has_more: pagy.next.present?
    }
  end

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
