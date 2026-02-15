# Concern for handling API errors consistently across controllers
module ApiErrorHandling
  extend ActiveSupport::Concern

  included do
    # Handle JSON parsing errors
    rescue_from ActionDispatch::Http::Parameters::ParseError do |exception|
      render_bad_request('Invalid JSON format')
    end

    # Handle parameter missing errors
    rescue_from ActionController::ParameterMissing do |exception|
      render_bad_request("Missing required parameter: #{exception.param}")
    end

    # Handle invalid datetime format errors
    rescue_from ArgumentError do |exception|
      if exception.message.include?('invalid date') || exception.message.include?('time')
        render_bad_request('Invalid datetime format. Please use ISO 8601 format (e.g., 2026-03-15T14:30:00Z)')
      else
        raise
      end
    end

    # Handle record not found errors (for future GET/PUT/DELETE endpoints)
    rescue_from ActiveRecord::RecordNotFound do |exception|
      render_not_found("Record not found")
    end
  end

  private

  # Render 400 Bad Request error
  def render_bad_request(message)
    render json: ErrorResponseSerializer.serialize_error(message), status: :bad_request
  end

  # Render 404 Not Found error
  def render_not_found(message)
    render json: ErrorResponseSerializer.serialize_error(message), status: :not_found
  end

  # Render 409 Conflict error
  def render_conflict(errors)
    render json: ErrorResponseSerializer.serialize_validation_errors(errors), status: :conflict
  end

  # Render 422 Unprocessable Entity error
  def render_unprocessable_entity(errors)
    render json: ErrorResponseSerializer.serialize_validation_errors(errors), status: :unprocessable_entity
  end

  # Render error response with appropriate status code based on error type
  def render_validation_errors(errors)
    status = ErrorResponseSerializer.status_for_errors(errors)
    render json: ErrorResponseSerializer.serialize_validation_errors(errors), status: status
  end
end
