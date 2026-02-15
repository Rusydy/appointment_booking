# Race Condition Prevention Strategy

## Overview

The appointment booking system implements a multi-layered defense strategy to prevent double-booking in concurrent scenarios. This document explains the approach and reasoning behind each layer.

## The Problem

When multiple users try to book the same doctor at the same time, without proper safeguards, both requests could:
1. Check for conflicts (finding none)
2. Create their appointments
3. Result in double-booking

This is a classic race condition that occurs in concurrent systems.

## Our Solution: Defense in Depth

We implement three layers of protection:

### Layer 1: Application-Level Validation (User-Friendly)
**Location:** `app/models/appointment.rb` - `no_overlapping_appointments` validation

**Purpose:** Provide immediate, user-friendly feedback

**How it works:**
- Before saving, checks for overlapping appointments in the database
- Returns clear error message: "This time slot overlaps with an existing appointment"
- Catches most conflicts under normal load

**Limitation:** Not race-condition safe on its own (check-then-act pattern)

### Layer 2: Pessimistic Locking (Race Condition Prevention)
**Location:** `app/services/appointment_creator.rb` - `lock_doctor_schedule` method

**Purpose:** Serialize concurrent booking attempts at the database level

**How it works:**
```ruby
# Acquires exclusive lock on potentially overlapping appointments
Appointment.for_doctor(doctor_id)
           .overlapping(start_time, end_time)
           .lock  # SELECT ... FOR UPDATE
           .load
```

**Key Features:**
- Uses `SELECT FOR UPDATE` (pessimistic locking)
- Locks only the specific doctor's overlapping time slots
- Concurrent requests wait in queue rather than racing
- First request completes, subsequent requests see the conflict

**Performance Optimization:**
- Scoped to single doctor (not global lock)
- Scoped to overlapping time window only
- Different doctors can book simultaneously
- Non-overlapping slots for same doctor don't block each other

### Layer 3: Database Unique Constraint (Safety Net)
**Location:** `db/migrate/..._add_unique_index_to_appointments.rb`

**Purpose:** Absolute guarantee against double-booking

**How it works:**
```ruby
add_index :appointments, [:doctor_id, :start_time], unique: true
```

**Why needed:**
- Final failsafe if logic bugs exist
- Database-level guarantee
- Protects against direct SQL inserts
- Returns `ActiveRecord::RecordNotUnique` error

## Transaction Isolation

All booking operations run within database transactions:

```ruby
ActiveRecord::Base.transaction do
  # Acquire locks
  # Validate
  # Save
end
```

This ensures atomicity - either the entire booking succeeds or it all rolls back.

## Deadlock Handling

Under very high concurrency, deadlocks can theoretically occur. We handle them gracefully:

```ruby
rescue ActiveRecord::Deadlocked => e
  Result.failure(base: ["Unable to complete booking due to high demand. Please try again."])
end
```

## Testing Strategy

Our test suite includes:

1. **Concurrent booking tests** - Multiple threads trying to book same slot
2. **Different doctor tests** - Verify locks don't interfere across doctors
3. **Deadlock simulation** - Ensure graceful handling
4. **Back-to-back bookings** - Verify proper time boundary handling

## Performance Characteristics

- **Lock Duration:** Milliseconds (only during save operation)
- **Lock Scope:** Minimal (single doctor, overlapping time window only)
- **Throughput:** High (parallel bookings for different doctors/times)
- **Latency:** Low (lock acquisition is fast with proper indexes)

## Best Practices Followed

1. ✅ **Narrow lock scope** - Lock only what's needed
2. ✅ **Short lock duration** - Release quickly
3. ✅ **Fail gracefully** - Return errors, don't crash
4. ✅ **Multiple layers** - Defense in depth
5. ✅ **Well-tested** - Comprehensive concurrent test coverage

## Trade-offs

### Why Not Optimistic Locking?
- Optimistic locking would cause frequent retry failures under high load
- Pessimistic locking provides better user experience (wait, then success/fail)

### Why Not Larger Locks?
- Could lock entire appointments table (simpler but poor performance)
- Our approach balances safety with concurrency

### Why Not Just Database Constraint?
- Database constraint gives cryptic errors
- Application validation provides better UX
- Locking prevents wasted validation work

## Monitoring Recommendations

In production, monitor:
- Lock wait times
- Deadlock frequency (should be near zero)
- Failed booking attempts
- Average transaction duration

## Future Optimizations

If needed under extreme load:
- Implement queue-based booking system
- Add Redis-based distributed locking
- Partition by time zones or regions
- Implement slot reservation system

---

**Last Updated:** Ticket 2.6 - Race Condition Prevention
**Status:** ✅ Implemented and Tested