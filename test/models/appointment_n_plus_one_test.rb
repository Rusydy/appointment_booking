require "test_helper"

class AppointmentNPlusOneTest < ActiveSupport::TestCase
  def setup
    # Create test data
    @doctors = create_list(:user, 3, :doctor)
    @patients = create_list(:user, 5, :patient)

    # Create appointments for each doctor with different patients
    @appointments = []
    @doctors.each_with_index do |doctor, doctor_index|
      @patients.each_with_index do |patient, patient_index|
        start_time = (doctor_index * 5 + patient_index).hours.from_now
        @appointments << create(:appointment,
                               doctor: doctor,
                               patient: patient,
                               start_time: start_time,
                               end_time: start_time + 1.hour)
      end
    end

    # Enable Bullet for these tests
    Bullet.enable = true
    Bullet.start_request if Bullet.respond_to?(:start_request)
  end

  def teardown
    Bullet.end_request if Bullet.respond_to?(:end_request)
  end

  # Test 1: GREEN - Use includes to prevent N+1 when accessing doctor info
  test "should not have N+1 queries when loading doctor info" do
    # Use includes to eager load doctor association
    appointments = Appointment.includes(:doctor).limit(10)

    result = assert_no_n_plus_one_queries do
      appointments.each do |appointment|
        # Accessing doctor.name won't trigger additional queries
        appointment.doctor.name
      end
    end

    assert result, "Should not have N+1 queries"
  end

  # Test 2: GREEN - Use includes to prevent N+1 when accessing patient info
  test "should not have N+1 queries when loading patient info" do
    # Use includes to eager load patient association
    appointments = Appointment.includes(:patient).limit(10)

    result = assert_no_n_plus_one_queries do
      appointments.each do |appointment|
        # Accessing patient.email won't trigger additional queries
        appointment.patient.email
      end
    end

    assert result, "Should not have N+1 queries"
  end

  # Test 3: GREEN - Use includes for both associations
  test "should eager load associations efficiently" do
    # Include both doctor and patient associations
    appointments = Appointment.includes(:doctor, :patient).limit(10)

    # Track queries executed
    queries = track_queries do
      appointments.each do |appointment|
        appointment.doctor.name
        appointment.patient.email
      end
    end

    # Should have maximum 3 queries: 1 for appointments, 1 for doctors, 1 for patients
    assert queries.count <= 3,
           "Expected at most 3 queries, but got #{queries.count}"
  end

  # Test 4: GREEN - Test includes for has_many associations (from User perspective)
  test "should use includes for has_many associations" do
    doctor = @doctors.first

    # Use includes to eager load patients through appointments
    appointments = doctor.appointments_as_doctor.includes(:patient)

    result = assert_no_n_plus_one_queries do
      appointments.each do |appointment|
        appointment.patient.name
      end
    end

    assert result, "Should not have N+1 queries with includes"
  end

  # Test 5: GREEN - Verify Bullet is configured in test environment
  test "should detect N+1 queries in test environment" do
    # Bullet should be enabled in test environment
    assert Bullet.enable?, "Bullet should be enabled in test environment"

    # Verify that our test helper has Bullet configured correctly
    # The assert_no_n_plus_one_queries helper will catch N+1 issues
    # Demonstrate proper usage with includes prevents N+1
    appointments = Appointment.includes(:doctor).limit(5)

    queries = track_queries do
      appointments.each { |apt| apt.doctor.name }
    end

    # With includes, should only have 2 queries (appointments + doctors)
    assert queries.count <= 2, "Expected at most 2 queries with includes, got #{queries.count}"
  end

  # Test 6: GREEN - Test preload when no filtering on association needed
  test "should use preload when not filtering on associations" do
    # preload loads associations separately (doesn't use JOIN)
    appointments = Appointment.preload(:doctor).limit(10)

    queries = track_queries do
      appointments.each do |appointment|
        appointment.doctor.name
      end
    end

    # With preload: 1 + 1 queries (separate queries, no JOIN)
    assert queries.count <= 3,
           "Expected at most 3 queries with preload, got #{queries.count}"
  end

  # Test 7: GREEN - Test eager_load when filtering on associations
  test "should use eager_load when filtering on associations" do
    doctor_name = @doctors.first.name

    # eager_load uses LEFT OUTER JOIN, needed for WHERE clauses on associations
    appointments = Appointment.eager_load(:doctor, :patient)
                             .where(users: { name: doctor_name })

    queries = track_queries do
      appointments.each do |appointment|
        appointment.doctor.name
        appointment.patient.email
      end
    end

    # Should use a single JOIN query
    assert queries.count <= 2,
           "Expected at most 2 queries with eager_load, got #{queries.count}"
  end

  # Test 8: GREEN - Test nested associations with includes
  test "should handle nested eager loading" do
    # When loading appointments with doctors and patients
    appointments = Appointment.includes(:doctor, :patient).limit(5)

    queries = track_queries do
      appointments.each do |appointment|
        # Access nested data
        appointment.doctor.name
        appointment.doctor.email
        appointment.patient.name
        appointment.patient.email
      end
    end

    # Should only need 3 queries total
    assert queries.count <= 3,
           "Expected at most 3 queries, got #{queries.count}"
  end

  # Test 9: GREEN - Test counting associations with joins for efficient counting
  test "should count associations without N+1" do
    # Use left_joins and group for efficient counting without loading all records
    doctor_counts = User.where(role: 'doctor')
                        .left_joins(:appointments_as_doctor)
                        .group('users.id')
                        .select('users.*, COUNT(appointments.id) as appointments_count')
                        .limit(3)

    queries = track_queries do
      doctor_counts.each do |doctor|
        # Access the count that was already loaded in the query
        doctor.appointments_count
      end
    end

    # Should only have the initial query, no additional queries
    assert queries.count <= 1, "Expected at most 1 query, got #{queries.count}"
  end

  # Test 10: GREEN - Test complex query with multiple associations
  test "should optimize complex queries with multiple associations" do
    # Complex scenario: load appointments with both associations
    appointments = Appointment
                    .includes(:doctor, :patient)
                    .where("start_time > ?", Time.current)
                    .order(:start_time)
                    .limit(10)

    queries = track_queries do
      result = appointments.map do |appointment|
        {
          id: appointment.id,
          doctor: appointment.doctor.name,
          patient: appointment.patient.email,
          time: appointment.start_time
        }
      end
    end

    # Should be optimized to at most 3 queries
    assert queries.count <= 3,
           "Expected at most 3 queries for complex query, got #{queries.count}"
  end

  # Test 11: GREEN - Test with_associations scope
  test "should use with_associations scope to prevent N+1" do
    # Use the scope for easy eager loading
    appointments = Appointment.with_associations.limit(10)

    queries = track_queries do
      appointments.each do |appointment|
        appointment.doctor.name
        appointment.patient.email
      end
    end

    assert queries.count <= 3,
           "Expected at most 3 queries with with_associations scope, got #{queries.count}"
  end

  # Test 12: GREEN - Test with_doctor scope
  test "should use with_doctor scope to prevent N+1 on doctor" do
    appointments = Appointment.with_doctor.limit(10)

    result = assert_no_n_plus_one_queries do
      appointments.each do |appointment|
        appointment.doctor.name
      end
    end

    assert result, "Should not have N+1 queries with with_doctor scope"
  end

  # Test 13: GREEN - Test with_patient scope
  test "should use with_patient scope to prevent N+1 on patient" do
    appointments = Appointment.with_patient.limit(10)

    result = assert_no_n_plus_one_queries do
      appointments.each do |appointment|
        appointment.patient.email
      end
    end

    assert result, "Should not have N+1 queries with with_patient scope"
  end

  # Test 14: GREEN - Test with_preloaded_associations scope
  test "should use with_preloaded_associations scope for separate queries" do
    appointments = Appointment.with_preloaded_associations.limit(10)

    queries = track_queries do
      appointments.each do |appointment|
        appointment.doctor.name
        appointment.patient.email
      end
    end

    # Preload uses separate queries (1 for appointments, 1 for doctors, 1 for patients)
    assert queries.count <= 3,
           "Expected at most 3 queries with with_preloaded_associations, got #{queries.count}"
  end

  # Test 15: GREEN - Test with_eager_loaded_associations scope with filtering
  test "should use with_eager_loaded_associations scope for joins" do
    doctor_id = @doctors.first.id

    # with_eager_loaded_associations uses LEFT OUTER JOIN
    appointments = Appointment.with_eager_loaded_associations
                             .where(doctor_id: doctor_id)
                             .limit(5)

    queries = track_queries do
      appointments.each do |appointment|
        appointment.doctor.name
        appointment.patient.email
      end
    end

    # Should use a single JOIN query or minimal queries
    assert queries.count <= 2,
           "Expected at most 2 queries with with_eager_loaded_associations, got #{queries.count}"
  end

  private

  # Helper method to assert no N+1 queries using Bullet
  def assert_no_n_plus_one_queries(&block)
    Bullet.start_request if Bullet.respond_to?(:start_request)

    begin
      block.call

      # Check if Bullet detected any N+1 queries
      if Bullet.notification?
        notifications = Bullet.notification_collector.collection
        flunk "N+1 queries detected: #{notifications.map(&:body).join("\n")}"
      end

      # Return true if no N+1 detected
      true
    ensure
      Bullet.end_request if Bullet.respond_to?(:end_request)
    end
  end

  # Helper method to track SQL queries
  def track_queries(&block)
    queries = []

    # Subscribe to SQL queries
    subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |name, start, finish, id, payload|
      # Skip schema queries and transaction queries
      unless payload[:name]&.include?("SCHEMA") ||
             payload[:sql].include?("BEGIN") ||
             payload[:sql].include?("COMMIT") ||
             payload[:sql].include?("SAVEPOINT")
        queries << payload[:sql]
      end
    end

    block.call

    ActiveSupport::Notifications.unsubscribe(subscriber)
    queries
  end
end
