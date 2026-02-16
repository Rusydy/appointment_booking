# Query Monitoring System

## Overview

Tracks database query performance and index usage to identify optimization opportunities.

## Features

- ✅ Track index usage
- ✅ Detect slow queries (>100ms default)
- ✅ Identify sequential scans
- ✅ Provide index recommendations
- ✅ Export monitoring data

## Quick Start

### In Console

```ruby
# Enable monitoring
QueryMonitor.enable_logging

# Run your queries
Appointment.where(doctor_id: 123).to_a

# View stats
QueryMonitor.stats
# => {
#   total_queries: 150,
#   queries_with_index: 120,
#   queries_without_index: 30,
#   slow_queries: 5,
#   average_duration: 2.5
# }

# Check index hit rate
QueryMonitor.index_hit_rate
# => 80.0 (percentage)

# Get recommendations
QueryMonitor.index_recommendations
# => ["Consider adding index on appointments(end_time) - used 15 times"]
```

### Using Rake Tasks

```bash
# View statistics
rails query_monitor:stats

# Generate full report
rails query_monitor:report

# Get recommendations
rails query_monitor:recommendations

# Export to JSON
rails query_monitor:export
```

## Key Methods

| Method | Description |
|--------|-------------|
| `enable_logging` | Start tracking queries |
| `disable_logging` | Stop tracking |
| `stats` | Get statistics hash |
| `index_hit_rate` | Percentage of queries using indexes |
| `index_usage_report` | List used/unused indexes |
| `index_recommendations` | Get optimization suggestions |
| `query_patterns` | See frequently executed queries |
| `export_stats` | Export data to hash/JSON |
| `reset_stats` | Clear all statistics |

## Auto-Enabled in Development

Monitoring is automatically enabled in development via `config/initializers/query_monitoring.rb`.

Statistics are printed when the app shuts down.

## Understanding Results

### Index Hit Rate
- **80%+** = Excellent ✅
- **60-80%** = Good
- **40-60%** = Needs improvement
- **<40%** = Poor - review indexes ⚠️

### Sample Output

```
================================================================================
Query Monitoring Statistics
================================================================================

Query Performance:
  Total Queries: 150
  Average Duration: 2.5ms
  Slow Queries: 5

Index Usage:
  Index Hit Rate: 80.0%
  Queries with Index: 120
  Queries without Index: 30

Used Indexes:
  ✓ index_appointments_on_doctor_id (45 queries)
  ✓ index_appointments_on_patient_id (23 queries)

Unused Indexes:
  ⚠ index_appointments_on_status - Consider removing

Recommendations:
  1. Consider adding index on appointments(end_time) - used 15 times
================================================================================
```

## Configuration

```ruby
# Set slow query threshold (milliseconds)
QueryMonitor.slow_query_threshold = 100.0
```

## Testing

```bash
# Run monitoring tests
rails test test/monitoring/index_usage_test.rb
```

## Files

- `app/services/query_monitor.rb` - Core service
- `config/initializers/query_monitoring.rb` - Auto-enable in dev
- `lib/tasks/query_monitoring.rake` - Rake tasks
- `test/monitoring/index_usage_test.rb` - Tests

## Production Note

⚠️ **Not for production** - Use APM tools like New Relic, DataDog, or Scout APM instead.

QueryMonitor is designed for development and staging environments only.
