# Appointments API Documentation

## Overview

The Appointments API allows you to create and manage appointment bookings. All endpoints return JSON and require proper Content-Type headers.

**Base URL:** `/appointments`

---

## Create Appointment

Creates a new appointment with automatic race condition prevention and overlap detection.

### HTTP Request

```http
POST /appointments
```

### Headers

```
Content-Type: application/json
```

### Request Body

| Field                    | Type              | Required | Description            |
| ------------------------ | ----------------- | -------- | ---------------------- |
| `appointment.doctor_id`  | integer           | Yes      | ID of the doctor       |
| `appointment.patient_id` | integer           | Yes      | ID of the patient      |
| `appointment.start_time` | string (ISO 8601) | Yes      | Appointment start time |
| `appointment.end_time`   | string (ISO 8601) | Yes      | Appointment end time   |

### Example Request

```json
{
    "appointment": {
        "doctor_id": 1,
        "patient_id": 2,
        "start_time": "2026-03-15T14:30:00Z",
        "end_time": "2026-03-15T15:30:00Z"
    }
}
```

### Timezone Support

The API accepts ISO 8601 formatted datetime strings with timezone information:

```json
{
    "appointment": {
        "doctor_id": 1,
        "patient_id": 2,
        "start_time": "2026-03-15T14:30:00+07:00",
        "end_time": "2026-03-15T15:30:00+07:00"
    }
}
```

### Success Response

**Status Code:** `201 Created`

**Response Body:**

```json
{
    "id": 1,
    "doctor_id": 1,
    "patient_id": 2,
    "start_time": "2026-03-15T14:30:00.000Z",
    "end_time": "2026-03-15T15:30:00.000Z",
    "created_at": "2026-03-14T10:20:30.000Z",
    "updated_at": "2026-03-14T10:20:30.000Z"
}
```

### Error Responses

#### Validation Error

**Status Code:** `422 Unprocessable Entity`

**Response Body:**

```json
{
    "errors": {
        "doctor_id": ["can't be blank"],
        "patient_id": ["can't be blank"],
        "start_time": ["can't be blank"],
        "end_time": ["can't be blank"]
    }
}
```

#### Overlapping Appointment

**Status Code:** `422 Unprocessable Entity`

**Response Body:**

```json
{
    "errors": {
        "base": ["This time slot overlaps with an existing appointment"]
    }
}
```

#### Invalid Time Range

**Status Code:** `422 Unprocessable Entity`

**Response Body:**

```json
{
    "errors": {
        "end_time": ["must be after start time"]
    }
}
```

---

## Business Rules

### Appointment Constraints

1. **Required Fields:** All fields (doctor_id, patient_id, start_time, end_time) are mandatory
2. **Time Validation:** `end_time` must be after `start_time`
3. **No Overlaps:** A doctor cannot have overlapping appointments
4. **Same Time, Different Doctors:** Multiple doctors can have appointments at the same time
5. **Back-to-Back Allowed:** Appointments can start exactly when another ends (no gap required)

### Concurrency Protection

The API implements pessimistic locking to prevent race conditions:

- Multiple concurrent requests for the same time slot are serialized
- Only one booking succeeds; others receive validation errors
- Different doctors' bookings are processed in parallel

---

## Examples

### cURL Examples

#### Create Appointment

```bash
curl -X POST http://localhost:3000/appointments \
  -H "Content-Type: application/json" \
  -d '{
    "appointment": {
      "doctor_id": 1,
      "patient_id": 2,
      "start_time": "2026-03-15T14:30:00Z",
      "end_time": "2026-03-15T15:30:00Z"
    }
  }'
```

#### Create Appointment with Timezone

```bash
curl -X POST http://localhost:3000/appointments \
  -H "Content-Type: application/json" \
  -d '{
    "appointment": {
      "doctor_id": 1,
      "patient_id": 2,
      "start_time": "2026-03-15T14:30:00+07:00",
      "end_time": "2026-03-15T15:30:00+07:00"
    }
  }'
```

### JavaScript (Fetch API) Example

```javascript
const appointment = {
    appointment: {
        doctor_id: 1,
        patient_id: 2,
        start_time: new Date(Date.now() + 86400000).toISOString(), // Tomorrow
        end_time: new Date(Date.now() + 90000000).toISOString(), // Tomorrow + 1 hour
    },
};

fetch("http://localhost:3000/appointments", {
    method: "POST",
    headers: {
        "Content-Type": "application/json",
    },
    body: JSON.stringify(appointment),
})
    .then((response) => response.json())
    .then((data) => {
        if (data.id) {
            console.log("Appointment created:", data);
        } else {
            console.error("Validation errors:", data.errors);
        }
    });
```

### Ruby Example

```ruby
require 'net/http'
require 'json'

uri = URI('http://localhost:3000/appointments')
http = Net::HTTP.new(uri.host, uri.port)

request = Net::HTTP::Post.new(uri.path, 'Content-Type' => 'application/json')
request.body = {
  appointment: {
    doctor_id: 1,
    patient_id: 2,
    start_time: 1.day.from_now.iso8601,
    end_time: (1.day.from_now + 1.hour).iso8601
  }
}.to_json

response = http.request(request)
result = JSON.parse(response.body)

if response.code == '201'
  puts "Appointment created: #{result['id']}"
else
  puts "Errors: #{result['errors']}"
end
```

---

## Performance & Reliability

### Race Condition Prevention

The system uses a three-layer defense strategy:

1. **Application Validation** - User-friendly error messages
2. **Pessimistic Locking** - Database-level serialization (SELECT FOR UPDATE)
3. **Unique Constraint** - Final safety net at database level

### Expected Response Times

- **Normal Load:** < 100ms
- **High Concurrency:** < 500ms (includes lock wait time)
- **Deadlock Retry:** Returns error immediately with retry message

### Rate Limiting

Currently no rate limiting is implemented. Consider implementing rate limiting in production.

---

## Testing

Run the test suite:

```bash
# All tests
rails test

# Controller tests only
rails test test/controllers/appointments_controller_test.rb

# Race condition tests
rails test test/services/appointment_creator_test.rb
```

---

## Future Enhancements

Planned features:

- GET /appointments (list appointments)
- GET /appointments/:id (show appointment)
- PUT /appointments/:id (update appointment)
- DELETE /appointments/:id (cancel appointment)
- GET /appointments?doctor_id=1&date=2026-03-15 (filter by doctor and date)

---

**Version:** 1.0  
**Last Updated:** Ticket 2.7 - API Endpoint: Create Appointment  
**Status:** ✅ Production Ready
