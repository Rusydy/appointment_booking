class HealthController < ApplicationController
  # Skip any authentication (if added later)
  skip_before_action :authenticate_user!, raise: false

  def index
    health_data = {
      status: 'ok',
      timestamp: Time.current.iso8601,
      database: database_status,
      environment: Rails.env,
      rails_version: Rails.version,
      ruby_version: RUBY_VERSION
    }

    render json: health_data, status: :ok
  rescue StandardError => e
    render json: {
      status: 'error',
      message: e.message,
      timestamp: Time.current.iso8601
    }, status: :service_unavailable
  end

  private

  def database_status
    ActiveRecord::Base.connection.execute('SELECT 1')
    {
      status: 'connected',
      adapter: ActiveRecord::Base.connection.adapter_name
    }
  rescue StandardError => e
    {
      status: 'disconnected',
      error: e.message
    }
  end
end
