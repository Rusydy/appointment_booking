require "test_helper"

class AppointmentsControllerTest < ActionDispatch::IntegrationTest
  # Disable parallel testing to avoid test isolation issues
  parallelize(workers: 1)
  test "should create appointment with valid params" do
    params = {
      appointment: {
        doctor_id: 1,
        patient_id: 2,
        start_time: 1.day.from_now.iso8601,
        end_time: (1.day.from_now + 1.hour).iso8601
      }
    }

    assert_difference('Appointment.count', 1) do
      post appointments_url, params: params, as: :json
    end

    assert_response :created
  end

  test "should return 201 created status" do
    params = {
      appointment: {
        doctor_id: 1,
        patient_id: 2,
        start_time: 1.day.from_now.iso8601,
        end_time: (1.day.from_now + 1.hour).iso8601
      }
    }

    post appointments_url, params: params, as: :json

    assert_response :created
    assert_equal 201, response.status
  end

  test "should return appointment JSON" do
    params = {
      appointment: {
        doctor_id: 1,
        patient_id: 2,
        start_time: 1.day.from_now.iso8601,
        end_time: (1.day.from_now + 1.hour).iso8601
      }
    }

    post appointments_url, params: params, as: :json

    assert_response :created

    json_response = JSON.parse(response.body)
    assert_equal 1, json_response['doctor_id']
    assert_equal 2, json_response['patient_id']
    assert_not_nil json_response['id']
    assert_not_nil json_response['start_time']
    assert_not_nil json_response['end_time']
    assert_not_nil json_response['created_at']
    assert_not_nil json_response['updated_at']
  end

  test "should accept ISO 8601 datetime format" do
    start_time = "2026-03-15T14:30:00Z"
    end_time = "2026-03-15T15:30:00Z"

    params = {
      appointment: {
        doctor_id: 1,
        patient_id: 2,
        start_time: start_time,
        end_time: end_time
      }
    }

    post appointments_url, params: params, as: :json

    assert_response :created

    json_response = JSON.parse(response.body)
    assert_equal Time.parse(start_time).iso8601, Time.parse(json_response['start_time']).iso8601
    assert_equal Time.parse(end_time).iso8601, Time.parse(json_response['end_time']).iso8601
  end

  test "should accept timezone-aware datetime" do
    # Test with different timezone
    start_time = "2026-03-15T14:30:00+07:00"
    end_time = "2026-03-15T15:30:00+07:00"

    params = {
      appointment: {
        doctor_id: 1,
        patient_id: 2,
        start_time: start_time,
        end_time: end_time
      }
    }

    post appointments_url, params: params, as: :json

    assert_response :created

    json_response = JSON.parse(response.body)
    assert_not_nil json_response['start_time']
    assert_not_nil json_response['end_time']

    # Verify the times are correctly parsed and stored
    assert Time.parse(json_response['start_time']).is_a?(Time)
    assert Time.parse(json_response['end_time']).is_a?(Time)
  end

  test "should return 422 for invalid params" do
    params = {
      appointment: {
        doctor_id: nil,
        patient_id: 2,
        start_time: 1.day.from_now.iso8601,
        end_time: (1.day.from_now + 1.hour).iso8601
      }
    }

    assert_no_difference('Appointment.count') do
      post appointments_url, params: params, as: :json
    end

    assert_response :unprocessable_entity
  end

  test "should return validation errors in JSON" do
    params = {
      appointment: {
        doctor_id: nil,
        patient_id: nil,
        start_time: nil,
        end_time: nil
      }
    }

    post appointments_url, params: params, as: :json

    assert_response :unprocessable_entity

    json_response = JSON.parse(response.body)
    assert json_response.key?('errors')
    assert json_response['errors'].key?('doctor_id')
    assert json_response['errors'].key?('patient_id')
    assert json_response['errors'].key?('start_time')
    assert json_response['errors'].key?('end_time')
  end

  test "should return 409 conflict for overlapping appointment" do
    start_time = 2.days.from_now
    end_time = start_time + 1.hour

    # Create first appointment
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    # Try to create overlapping appointment
    params = {
      appointment: {
        doctor_id: 1,
        patient_id: 2,
        start_time: start_time.iso8601,
        end_time: end_time.iso8601
      }
    }

    assert_no_difference('Appointment.count') do
      post appointments_url, params: params, as: :json
    end

    assert_response :conflict
    assert_equal 409, response.status

    json_response = JSON.parse(response.body)
    assert json_response['errors']['base'].any? { |msg| msg.include?('overlaps') }
  end

  test "should follow REST conventions" do
    # Verify route exists
    assert_routing({ path: '/appointments', method: :post }, { controller: 'appointments', action: 'create' })
  end

  # Error Response Handling Tests
  test "should return 422 for missing required fields" do
    params = {
      appointment: {
        doctor_id: nil,
        patient_id: nil,
        start_time: nil,
        end_time: nil
      }
    }

    post appointments_url, params: params, as: :json

    assert_response :unprocessable_entity
    assert_equal 422, response.status

    json_response = JSON.parse(response.body)
    assert json_response.key?('errors')
    assert json_response['errors'].is_a?(Hash)
  end

  test "should return 409 for overlapping appointment" do
    start_time = 3.days.from_now
    end_time = start_time + 1.hour

    # Create first appointment
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    # Try to create overlapping appointment
    params = {
      appointment: {
        doctor_id: 1,
        patient_id: 2,
        start_time: start_time.iso8601,
        end_time: end_time.iso8601
      }
    }

    post appointments_url, params: params, as: :json

    assert_response :conflict
    assert_equal 409, response.status

    json_response = JSON.parse(response.body)
    assert json_response.key?('errors')
    assert json_response['errors']['base'].any? { |msg| msg.include?('overlaps') }
  end

  test "should return 400 for invalid datetime format" do
    params = {
      appointment: {
        doctor_id: 1,
        patient_id: 2,
        start_time: "invalid-date",
        end_time: "also-invalid"
      }
    }

    post appointments_url, params: params, as: :json

    assert_response :bad_request
    assert_equal 400, response.status

    json_response = JSON.parse(response.body)
    assert json_response.key?('error')
    assert_includes json_response['error'], 'Invalid datetime format'
  end

  test "should return structured error response" do
    params = {
      appointment: {
        doctor_id: nil,
        patient_id: 2,
        start_time: 1.day.from_now.iso8601,
        end_time: (1.day.from_now + 1.hour).iso8601
      }
    }

    post appointments_url, params: params, as: :json

    assert_response :unprocessable_entity

    json_response = JSON.parse(response.body)

    # Verify structure
    assert json_response.key?('errors'), "Response should have 'errors' key"
    assert json_response['errors'].is_a?(Hash), "Errors should be a hash"
    assert json_response['errors'].key?('doctor_id'), "Should include doctor_id error"

    # Verify no success data in error response
    assert_not json_response.key?('id'), "Error response should not include 'id'"
    assert_not json_response.key?('created_at'), "Error response should not include timestamps"
  end

  test "should include error details in response body" do
    params = {
      appointment: {
        doctor_id: 1,
        patient_id: 2,
        start_time: 1.day.from_now.iso8601,
        end_time: 1.day.from_now.iso8601  # Same as start_time (invalid)
      }
    }

    post appointments_url, params: params, as: :json

    assert_response :unprocessable_entity

    json_response = JSON.parse(response.body)
    assert json_response['errors'].key?('end_time')
    assert json_response['errors']['end_time'].any? { |msg| msg.include?('must be after start time') }

    # Error messages should be actionable
    assert json_response['errors']['end_time'].first.is_a?(String)
    assert json_response['errors']['end_time'].first.length > 0
  end

  test "should return 400 for malformed JSON" do
    post appointments_url,
      params: "this is not json",
      headers: { 'CONTENT_TYPE' => 'application/json' }

    assert_response :bad_request
    assert_equal 400, response.status
  end

  test "should distinguish between validation and conflict errors" do
    start_time = 4.days.from_now
    end_time = start_time + 1.hour

    # Create first appointment
    Appointment.create!(
      doctor_id: 1,
      patient_id: 1,
      start_time: start_time,
      end_time: end_time
    )

    # Validation error (missing field)
    params = {
      appointment: {
        doctor_id: nil,
        patient_id: 2,
        start_time: start_time.iso8601,
        end_time: end_time.iso8601
      }
    }

    post appointments_url, params: params, as: :json
    assert_response :unprocessable_entity
    assert_equal 422, response.status

    # Conflict error (overlap)
    params = {
      appointment: {
        doctor_id: 1,
        patient_id: 2,
        start_time: start_time.iso8601,
        end_time: end_time.iso8601
      }
    }

    post appointments_url, params: params, as: :json
    assert_response :conflict
    assert_equal 409, response.status
  end

  test "should return clear error messages" do
    params = {
      appointment: {
        doctor_id: nil,
        patient_id: nil,
        start_time: nil,
        end_time: nil
      }
    }

    post appointments_url, params: params, as: :json

    json_response = JSON.parse(response.body)

    # Each error should be clear and actionable
    json_response['errors'].each do |field, messages|
      messages.each do |message|
        assert message.is_a?(String), "Error message should be a string"
        assert message.length > 0, "Error message should not be empty"
        assert_not message.include?('nil'), "Error message should not mention 'nil'"
      end
    end
  end

  test "should return proper JSON structure" do
    params = {
      appointment: {
        doctor_id: 1,
        patient_id: 2,
        start_time: 1.day.from_now.iso8601,
        end_time: (1.day.from_now + 1.hour).iso8601
      }
    }

    post appointments_url, params: params, as: :json

    assert_response :created
    assert_equal 'application/json; charset=utf-8', response.content_type

    json_response = JSON.parse(response.body)

    # Verify all expected fields are present
    expected_fields = ['id', 'doctor_id', 'patient_id', 'start_time', 'end_time', 'created_at', 'updated_at']
    expected_fields.each do |field|
      assert json_response.key?(field), "Expected response to include '#{field}'"
    end

    # Verify no errors key in successful response
    assert_not json_response.key?('errors'), "Successful response should not include 'errors' key"
  end

  test "should accept nested appointment params" do
    params = {
      appointment: {
        doctor_id: 1,
        patient_id: 2,
        start_time: 1.day.from_now.iso8601,
        end_time: (1.day.from_now + 1.hour).iso8601
      }
    }

    post appointments_url, params: params, as: :json

    assert_response :created

    appointment = Appointment.last
    assert_equal 1, appointment.doctor_id
    assert_equal 2, appointment.patient_id
  end

  # ===========================================================================
  # PAGINATION TESTS
  # ===========================================================================

  test "should list appointments with GET /appointments" do
    # Create some appointments
    5.times do |i|
      Appointment.create!(
        doctor_id: 1,
        patient_id: 1,
        start_time: (i + 1).days.from_now,
        end_time: (i + 1).days.from_now + 1.hour
      )
    end

    get appointments_url, as: :json

    assert_response :success
  end

  test "should paginate appointments with default page size" do
    # Create 25 appointments
    25.times do |i|
      Appointment.create!(
        doctor_id: 1,
        patient_id: 1,
        start_time: (i + 1).hours.from_now,
        end_time: (i + 1).hours.from_now + 30.minutes
      )
    end

    get appointments_url, as: :json

    assert_response :success

    json_response = JSON.parse(response.body)
    assert json_response.key?('data')
    assert json_response.key?('pagination')

    # Default page size is 20
    assert_equal 20, json_response['data'].length
  end

  test "should return pagination metadata" do
    # Create 25 appointments
    25.times do |i|
      Appointment.create!(
        doctor_id: 1,
        patient_id: 1,
        start_time: (i + 1).hours.from_now,
        end_time: (i + 1).hours.from_now + 30.minutes
      )
    end

    get appointments_url, as: :json

    assert_response :success

    json_response = JSON.parse(response.body)
    pagination = json_response['pagination']

    assert_not_nil pagination
    assert_equal 1, pagination['current_page']
    assert_equal 2, pagination['total_pages']
    assert_equal 25, pagination['total_count']
    assert_equal 20, pagination['per_page']
    assert_equal 2, pagination['next_page']
    assert_nil pagination['prev_page']
  end

  test "should respect custom page size parameter" do
    # Create 30 appointments for a specific doctor
    test_doctor_id = 8888
    30.times do |i|
      Appointment.create!(
        doctor_id: test_doctor_id,
        patient_id: 1,
        start_time: (i + 1).hours.from_now,
        end_time: (i + 1).hours.from_now + 30.minutes
      )
    end

    get appointments_path(doctor_id: test_doctor_id, per_page: 10), as: :json

    assert_response :success

    json_response = JSON.parse(response.body)
    assert_equal 10, json_response['data'].length
    assert_equal 10, json_response['pagination']['per_page']
    assert_equal 30, json_response['pagination']['total_count']
    assert_equal 3, json_response['pagination']['total_pages']
  end

  test "should enforce maximum page size limit" do
    # Create 150 appointments
    150.times do |i|
      Appointment.create!(
        doctor_id: (i % 10) + 1,
        patient_id: 1,
        start_time: (i + 1).hours.from_now,
        end_time: (i + 1).hours.from_now + 30.minutes
      )
    end

    # Request 200 per page, should be capped at 100
    get appointments_path(per_page: 200), as: :json

    assert_response :success

    json_response = JSON.parse(response.body)
    assert_equal 100, json_response['data'].length
    assert_equal 100, json_response['pagination']['per_page']
  end

  test "should handle empty result set" do
    # Filter for non-existent doctor to get empty results
    get appointments_path(doctor_id: 99999), as: :json

    assert_response :success

    json_response = JSON.parse(response.body)
    assert_empty json_response['data'], "Should return empty array for non-existent doctor"
    assert_equal 0, json_response['pagination']['total_count']
    assert json_response['pagination']['total_pages'] >= 0, "Total pages should be 0 or more"
    assert_nil json_response['pagination']['next_page']
    assert_nil json_response['pagination']['prev_page']
  end

  test "should handle last page correctly" do
    # Create 25 appointments
    25.times do |i|
      Appointment.create!(
        doctor_id: 1,
        patient_id: 1,
        start_time: (i + 1).hours.from_now,
        end_time: (i + 1).hours.from_now + 30.minutes
      )
    end

    # Request page 2 (last page)
    get appointments_path(page: 2), as: :json

    assert_response :success

    json_response = JSON.parse(response.body)
    assert_equal 5, json_response['data'].length  # Remaining 5 records
    assert_equal 2, json_response['pagination']['current_page']
    assert_equal 2, json_response['pagination']['total_pages']
    assert_nil json_response['pagination']['next_page']
    assert_equal 1, json_response['pagination']['prev_page']
  end

  test "should handle page beyond available records" do
    # Create 10 appointments
    10.times do |i|
      Appointment.create!(
        doctor_id: 1,
        patient_id: 1,
        start_time: (i + 1).hours.from_now,
        end_time: (i + 1).hours.from_now + 30.minutes
      )
    end

    # Request page 5 (doesn't exist)
    get appointments_path(page: 5), as: :json

    assert_response :success

    json_response = JSON.parse(response.body)
    assert_equal [], json_response['data']
  end

  test "should return correct total count" do
    # Create exactly 42 appointments
    42.times do |i|
      Appointment.create!(
        doctor_id: (i % 5) + 1,
        patient_id: (i % 10) + 1,
        start_time: (i + 1).hours.from_now,
        end_time: (i + 1).hours.from_now + 30.minutes
      )
    end

    get appointments_url, as: :json

    assert_response :success

    json_response = JSON.parse(response.body)
    assert_equal 42, json_response['pagination']['total_count']
  end

  test "should support filtering by doctor_id with pagination" do
    # Create appointments for different doctors
    10.times do |i|
      Appointment.create!(
        doctor_id: 1,
        patient_id: 1,
        start_time: (i + 1).hours.from_now,
        end_time: (i + 1).hours.from_now + 30.minutes
      )
    end

    10.times do |i|
      Appointment.create!(
        doctor_id: 2,
        patient_id: 1,
        start_time: (i + 100).hours.from_now,
        end_time: (i + 100).hours.from_now + 30.minutes
      )
    end

    get appointments_path(doctor_id: 1), as: :json

    assert_response :success

    json_response = JSON.parse(response.body)
    assert_equal 10, json_response['pagination']['total_count']
    assert json_response['data'].all? { |apt| apt['doctor_id'] == 1 }
  end

  test "should support filtering by patient_id with pagination" do
    # Create appointments for different patients
    15.times do |i|
      Appointment.create!(
        doctor_id: 1,
        patient_id: 1,
        start_time: (i + 1).hours.from_now,
        end_time: (i + 1).hours.from_now + 30.minutes
      )
    end

    15.times do |i|
      Appointment.create!(
        doctor_id: 1,
        patient_id: 2,
        start_time: (i + 100).hours.from_now,
        end_time: (i + 100).hours.from_now + 30.minutes
      )
    end

    get appointments_path(patient_id: 2), as: :json

    assert_response :success

    json_response = JSON.parse(response.body)
    assert_equal 15, json_response['pagination']['total_count']
    assert json_response['data'].all? { |apt| apt['patient_id'] == 2 }
  end

  test "should support date range filtering with pagination" do
    base_time = 10.days.from_now

    # Create appointments across different time periods
    20.times do |i|
      Appointment.create!(
        doctor_id: 1,
        patient_id: 1,
        start_time: base_time + i.days,
        end_time: base_time + i.days + 1.hour
      )
    end

    # Filter for first week only
    from_date = base_time.beginning_of_day
    to_date = (base_time + 7.days).end_of_day

    get appointments_path(from: from_date.iso8601, to: to_date.iso8601), as: :json

    assert_response :success

    json_response = JSON.parse(response.body)
    assert_operator json_response['pagination']['total_count'], :<=, 8
  end

  test "should order appointments by start_time ascending" do
    times = [3.days.from_now, 1.day.from_now, 2.days.from_now]

    times.each_with_index do |time, i|
      Appointment.create!(
        doctor_id: 1,
        patient_id: 1,
        start_time: time,
        end_time: time + 1.hour
      )
    end

    get appointments_url, as: :json

    assert_response :success

    json_response = JSON.parse(response.body)
    start_times = json_response['data'].map { |a| Time.parse(a['start_time']) }

    # Should be ordered ascending
    assert_equal start_times.sort, start_times
  end

  test "should handle invalid page parameter gracefully" do
    10.times do |i|
      Appointment.create!(
        doctor_id: 1,
        patient_id: 1,
        start_time: (i + 1).hours.from_now,
        end_time: (i + 1).hours.from_now + 30.minutes
      )
    end

    get appointments_path(page: 0), as: :json

    assert_response :success
    # Should default to page 1
    json_response = JSON.parse(response.body)
    assert_equal 1, json_response['pagination']['current_page']
  end

  test "should handle negative page parameter gracefully" do
    10.times do |i|
      Appointment.create!(
        doctor_id: 1,
        patient_id: 1,
        start_time: (i + 1).hours.from_now,
        end_time: (i + 1).hours.from_now + 30.minutes
      )
    end

    get appointments_path(page: -1), as: :json

    assert_response :success
    # Should default to page 1
    json_response = JSON.parse(response.body)
    assert_equal 1, json_response['pagination']['current_page']
  end

  test "should handle invalid per_page parameter gracefully" do
    10.times do |i|
      Appointment.create!(
        doctor_id: 1,
        patient_id: 1,
        start_time: (i + 1).hours.from_now,
        end_time: (i + 1).hours.from_now + 30.minutes
      )
    end

    get appointments_path(per_page: -5), as: :json

    assert_response :success
    # Should default to 20
    json_response = JSON.parse(response.body)
    assert_equal 20, json_response['pagination']['per_page']
  end

  test "pagination should work with combined filters" do
    # Create diverse dataset
    30.times do |i|
      Appointment.create!(
        doctor_id: (i % 3) + 1,
        patient_id: (i % 5) + 1,
        start_time: (i + 1).hours.from_now,
        end_time: (i + 1).hours.from_now + 30.minutes
      )
    end

    # Filter by doctor and paginate
    get appointments_path(doctor_id: 1, per_page: 5, page: 2), as: :json

    assert_response :success

    json_response = JSON.parse(response.body)
    assert_equal 2, json_response['pagination']['current_page']
    assert_equal 5, json_response['pagination']['per_page']
    assert json_response['data'].all? { |apt| apt['doctor_id'] == 1 }
  end

  test "should include has_more field in pagination metadata" do
    25.times do |i|
      Appointment.create!(
        doctor_id: 1,
        patient_id: 1,
        start_time: (i + 1).hours.from_now,
        end_time: (i + 1).hours.from_now + 30.minutes
      )
    end

    # Page 1
    get appointments_path(page: 1), as: :json
    json_response = JSON.parse(response.body)
    assert_equal true, json_response['pagination']['has_more']

    # Page 2 (last page)
    get appointments_path(page: 2), as: :json
    json_response = JSON.parse(response.body)
    assert_equal false, json_response['pagination']['has_more']
  end
end
