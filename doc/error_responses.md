# Error Response Documentation

## Overview

The Appointment Booking API uses standard HTTP status codes and returns consistent JSON error responses. All error responses follow a predictable structure to make error handling straightforward for API consumers.

---

## Error Response Structure

### Validation Errors (422, 409)

```json
{
    "errors": {
        "field_name": ["error message 1", "error message 2"],
        "another_field": ["error message"]
    }
}
```

### General Errors (400, 404, 500)

```json
{
    "error": "Human-readable error message"
}
```

---

## HTTP Status Codes

| Status Code | Name                  | When Used                                                            |
| ----------- | --------------------- | -------------------------------------------------------------------- |
| 400         | Bad Request           | Malformed JSON, invalid datetime format, missing required parameters |
| 404         | Not Found             | Requested resource doesn't exist (future endpoints)                  |
| 409         | Conflict              | Overlapping appointments, duplicate bookings                         |
| 422         | Unprocessable Entity  | Validation errors (missing fields, invalid data)                     |
| 500         | Internal Server Error | Unexpected server errors                                             |

---

## Error Scenarios

### 1. Missing Required Fields (422)

**Request:**

```json
{
    "appointment": {
        "doctor_id": null,
        "patient_id": null
    }
}
```

**Response:**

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

**Status Code:** `422 Unprocessable Entity`

---

### 2. Overlapping Appointment (409)

**Scenario:** Trying to book a doctor who already has an appointment at that time.

**Request:**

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

**Response:**

```json
{
    "errors": {
        "base": ["This time slot overlaps with an existing appointment"]
    }
}
```

**Status Code:** `409 Conflict`

**Why 409?** Conflict status code indicates that the request cannot be completed due to a conflict with the current state of the resource (the doctor's schedule).

---

### 3. Invalid Time Range (422)

**Scenario:** End time is before or equal to start time.

**Request:**

```json
{
    "appointment": {
        "doctor_id": 1,
        "patient_id": 2,
        "start_time": "2026-03-15T15:30:00Z",
        "end_time": "2026-03-15T14:30:00Z"
    }
}
```

**Response:**

```json
{
    "errors": {
        "end_time": ["must be after start time"]
    }
}
```

**Status Code:** `422 Unprocessable Entity`

---

### 4. Invalid Datetime Format (400)

**Scenario:** Datetime string is not in ISO 8601 format.

**Request:**

```json
{
    "appointment": {
        "doctor_id": 1,
        "patient_id": 2,
        "start_time": "invalid-date",
        "end_time": "also-invalid"
    }
}
```

**Response:**

```json
{
    "error": "Invalid datetime format. Please use ISO 8601 format (e.g., 2026-03-15T14:30:00Z)"
}
```

**Status Code:** `400 Bad Request`

---

### 5. Malformed JSON (400)

**Scenario:** Request body contains invalid JSON syntax.

**Request:**

```
{ this is not valid JSON }
```

**Response:**

```json
{
    "error": "Invalid JSON format"
}
```

**Status Code:** `400 Bad Request`

---

### 6. Missing Required Parameter (400)

**Scenario:** The `appointment` parameter is missing entirely.

**Request:**

```json
{
    "doctor_id": 1,
    "patient_id": 2
}
```

**Response:**

```json
{
    "error": "Missing required parameter: appointment"
}
```

**Status Code:** `400 Bad Request`

---

### 7. Database Constraint Violation (409)

**Scenario:** Extremely rare - concurrent request bypasses validation and hits database constraint.

**Response:**

```json
{
    "errors": {
        "base": ["This time slot is already booked for this doctor"]
    }
}
```

**Status Code:** `409 Conflict`

**Note:** This is a failsafe. The pessimistic locking should prevent this in normal operation.

---

## Error Message Guidelines

### For Clients

1. **Always check the status code first** - It tells you the category of error
2. **Parse the JSON response** - Error details are in the `errors` or `error` field
3. **Display user-friendly messages** - Use the error messages provided or map them to your own
4. **Retry 409 errors** - Conflicts may succeed on retry (with user confirmation)
5. **Don't retry 400/422 errors** - These require fixing the request

### Examples

**Handling Validation Errors (422):**

```javascript
if (response.status === 422) {
    const data = await response.json();
    Object.entries(data.errors).forEach(([field, messages]) => {
        console.error(`${field}: ${messages.join(", ")}`);
    });
}
```

**Handling Conflicts (409):**

```javascript
if (response.status === 409) {
    const data = await response.json();
    alert("This time slot is already booked. Please choose another time.");
}
```

**Handling Bad Requests (400):**

```javascript
if (response.status === 400) {
    const data = await response.json();
    alert(`Request error: ${data.error}`);
}
```

---

## Distinguishing Between Error Types

### When to use 422 vs 409?

**422 (Unprocessable Entity):**

- Missing required fields
- Invalid data format (after parsing)
- Business rule violations (end_time before start_time)
- Single-resource validation failures

**409 (Conflict):**

- Overlapping appointments (resource conflict)
- Duplicate bookings
- Race condition conflicts
- Multi-resource state conflicts

### Key Difference

- **422**: The data itself is invalid or incomplete
- **409**: The data is valid, but conflicts with existing resources

---

## Error Prevention Best Practices

### For API Consumers

1. **Validate on client-side first**
    - Check required fields before sending
    - Validate datetime formats
    - Ensure end_time > start_time

2. **Use proper datetime handling**
    - Always use ISO 8601 format
    - Include timezone information
    - Use standard libraries (moment.js, date-fns, etc.)

3. **Handle race conditions gracefully**
    - Show friendly messages for 409 errors
    - Allow users to choose alternate times
    - Consider implementing optimistic UI updates

4. **Implement retry logic carefully**
    - Retry 5xx errors (server errors)
    - Consider retrying 409 (conflicts) with user intervention
    - Don't retry 4xx errors (client errors) without changes

---

## Testing Error Scenarios

### cURL Examples

**Test validation error:**

```bash
curl -X POST http://localhost:3000/appointments \
  -H "Content-Type: application/json" \
  -d '{"appointment":{"doctor_id":null}}'
```

**Test overlap conflict:**

```bash
# First, create an appointment
curl -X POST http://localhost:3000/appointments \
  -H "Content-Type: application/json" \
  -d '{
    "appointment": {
      "doctor_id": 1,
      "patient_id": 1,
      "start_time": "2026-03-15T14:30:00Z",
      "end_time": "2026-03-15T15:30:00Z"
    }
  }'

# Then, try to create an overlapping one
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

**Test invalid datetime:**

```bash
curl -X POST http://localhost:3000/appointments \
  -H "Content-Type: application/json" \
  -d '{
    "appointment": {
      "doctor_id": 1,
      "patient_id": 2,
      "start_time": "invalid-date",
      "end_time": "also-invalid"
    }
  }'
```

**Test malformed JSON:**

```bash
curl -X POST http://localhost:3000/appointments \
  -H "Content-Type: application/json" \
  -d '{ this is not json }'
```

---

## Implementation Details

### Error Handling Architecture

The API uses a three-layer error handling approach:

1. **Controller Concern** (`ApiErrorHandling`)
    - Catches framework-level errors
    - Handles JSON parsing errors
    - Normalizes error responses

2. **Service Layer** (`AppointmentCreator`)
    - Validates business logic
    - Returns structured Result objects
    - Catches database errors

3. **Model Layer** (`Appointment`)
    - ActiveModel validations
    - Custom validators
    - Database constraint enforcement

### Error Serialization

All errors are formatted through `ErrorResponseSerializer` to ensure consistency:

- **Validation errors** → `{ errors: { field: [messages] } }`
- **General errors** → `{ error: "message" }`
- **Status codes** → Determined by error type

---

## Future Enhancements

Planned improvements:

- [ ] Error codes for programmatic handling
- [ ] Internationalization (i18n) support
- [ ] More detailed error context
- [ ] Error logging and monitoring
- [ ] Rate limiting error responses

---

**Version:** 1.0  
**Last Updated:** Ticket 2.8 - Error Response Handling  
**Status:** ✅ Production Ready
