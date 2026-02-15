# Serializer for consistent error response formatting across the API
class ErrorResponseSerializer
  # Serialize validation errors from ActiveModel::Errors
  #
  # @param errors [ActiveModel::Errors] Validation errors from model
  # @return [Hash] Formatted error response
  def self.serialize_validation_errors(errors)
    {
      errors: errors.messages
    }
  end

  # Serialize a single error message
  #
  # @param message [String] Error message
  # @return [Hash] Formatted error response
  def self.serialize_error(message)
    {
      error: message
    }
  end

  # Determine if errors are conflict-related (overlaps, duplicates)
  #
  # @param errors [ActiveModel::Errors] Validation errors
  # @return [Boolean] True if conflict error
  def self.conflict_error?(errors)
    return false unless errors[:base]

    errors[:base].any? do |msg|
      msg.include?('overlaps') ||
      msg.include?('already booked') ||
      msg.include?('conflict')
    end
  end

  # Get appropriate HTTP status code for errors
  #
  # @param errors [ActiveModel::Errors] Validation errors
  # @return [Symbol] HTTP status code symbol (:conflict, :unprocessable_entity, etc.)
  def self.status_for_errors(errors)
    if conflict_error?(errors)
      :conflict # 409
    else
      :unprocessable_entity # 422
    end
  end
end
