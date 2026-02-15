require "test_helper"

class AppointmentsControllerTest < ActionDispatch::IntegrationTest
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

  test "should return 422 for overlapping appointment" do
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

    assert_response :unprocessable_entity

    json_response = JSON.parse(response.body)
    assert json_response['errors']['base'].any? { |msg| msg.include?('overlaps') }
  end

  test "should follow REST conventions" do
    # Verify route exists
    assert_routing({ path: '/appointments', method: :post }, { controller: 'appointments', action: 'create' })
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
end
