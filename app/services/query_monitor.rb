# frozen_string_literal: true

# QueryMonitor service tracks database query performance and index usage
# to help identify optimization opportunities and slow queries.
#
# Features:
# - Track index usage for queries
# - Identify slow queries
# - Monitor sequential scans
# - Provide index recommendations
# - Export monitoring data
#
# == Usage Examples
#
# === Enable Monitoring
#
#   QueryMonitor.enable_logging
#   # Your queries here
#   stats = QueryMonitor.stats
#   QueryMonitor.disable_logging
#
# === Get Statistics
#
#   stats = QueryMonitor.stats
#   # => {
#   #   total_queries: 150,
#   #   queries_with_index: 120,
#   #   queries_without_index: 30,
#   #   slow_queries: 5,
#   #   sequential_scans: 10,
#   #   average_duration: 2.5
#   # }
#
# === Check Index Hit Rate
#
#   hit_rate = QueryMonitor.index_hit_rate
#   # => 80.0 (percentage)
#
# === Get Index Usage Report
#
#   report = QueryMonitor.index_usage_report
#   # => {
#   #   used_indexes: ['index_appointments_on_doctor_id', ...],
#   #   unused_indexes: ['index_appointments_on_status']
#   # }
#
# === Get Recommendations
#
#   recommendations = QueryMonitor.index_recommendations
#   # => ["Consider adding index on appointments.end_time", ...]
#
class QueryMonitor
  # Slow query threshold in milliseconds
  @@slow_query_threshold = 100.0

  # Statistics tracking
  @@stats = {
    total_queries: 0,
    queries_with_index: 0,
    queries_without_index: 0,
    slow_queries: 0,
    sequential_scans: 0,
    total_duration: 0.0
  }

  # Query patterns tracking
  @@query_patterns = Hash.new(0)

  # Index usage tracking
  @@index_usage = Hash.new(0)

  # Logging enabled flag
  @@logging_enabled = false

  # Subscription handle
  @@subscription = nil

  class << self
    attr_accessor :slow_query_threshold

    # Enable query monitoring
    def enable_logging
      return if @@logging_enabled

      @@logging_enabled = true

      @@subscription = ActiveSupport::Notifications.subscribe('sql.active_record') do |*args|
        next unless @@logging_enabled

        event = ActiveSupport::Notifications::Event.new(*args)
        process_query(event)
      end
    end

    # Disable query monitoring
    def disable_logging
      if @@subscription
        ActiveSupport::Notifications.unsubscribe(@@subscription)
        @@subscription = nil
      end
      @@logging_enabled = false
    end

    # Check if a query uses an index
    #
    # @param payload [Hash] The SQL event payload
    # @return [Boolean] True if query likely uses an index
    def uses_index?(payload)
      sql = payload[:sql]
      return false unless sql

      # Skip non-SELECT queries
      return true unless sql =~ /SELECT/i

      # In SQLite, we can use EXPLAIN QUERY PLAN to check index usage
      # For production PostgreSQL/MySQL, you'd parse EXPLAIN output

      # Simple heuristics for common index usage patterns
      # These are indicators that an index is likely being used:

      # 1. Query has WHERE clause with indexed column
      return true if sql =~ /WHERE.*doctor_id/i
      return true if sql =~ /WHERE.*patient_id/i
      return true if sql =~ /WHERE.*start_time/i

      # 2. Query uses ORDER BY on indexed column with LIMIT
      return true if sql =~ /ORDER BY.*start_time.*LIMIT/i

      # 3. Query uses indexed column in JOIN
      return true if sql =~ /JOIN.*ON.*\.(doctor_id|patient_id|id)/i

      # 4. Query on primary key
      return true if sql =~ /WHERE.*"?\w+"?\.?"?id"?\s*=/i

      # 5. Query uses IN clause on indexed column
      return true if sql =~ /WHERE.*doctor_id.*IN/i
      return true if sql =~ /WHERE.*patient_id.*IN/i

      # If none of the above, likely a sequential scan
      false
    end

    # Get current statistics
    #
    # @return [Hash] Query statistics
    def stats
      stats_copy = @@stats.dup

      if stats_copy[:total_queries] > 0
        stats_copy[:average_duration] = (stats_copy[:total_duration] / stats_copy[:total_queries]).round(2)
      else
        stats_copy[:average_duration] = 0.0
      end

      stats_copy
    end

    # Calculate index hit rate
    #
    # @return [Float] Percentage of queries using indexes
    def index_hit_rate
      return 0.0 if @@stats[:total_queries] == 0

      (@@stats[:queries_with_index].to_f / @@stats[:total_queries] * 100).round(2)
    end

    # Get index usage report
    #
    # @return [Hash] Report of used and potentially unused indexes
    def index_usage_report
      all_indexes = get_all_indexes
      used_indexes = @@index_usage.keys

      {
        used_indexes: used_indexes,
        unused_indexes: all_indexes - used_indexes,
        usage_counts: @@index_usage
      }
    end

    # Get query patterns
    #
    # @return [Hash] Hash of query patterns and their counts
    def query_patterns
      @@query_patterns.sort_by { |_pattern, count| -count }.to_h
    end

    # Get index recommendations
    #
    # @return [Array<String>] List of recommendations
    def index_recommendations
      recommendations = []

      # Analyze queries without indexes
      @@query_patterns.each do |pattern, count|
        next if count < 3 # Only recommend for frequent queries

        # Check for common patterns that could benefit from indexes
        if pattern =~ /WHERE.*end_time/i
          recommendations << "Consider adding index on appointments(end_time) - used #{count} times"
        end

        if pattern =~ /ORDER BY.*updated_at/i
          recommendations << "Consider adding index on appointments(updated_at) - used #{count} times"
        end

        if pattern =~ /WHERE.*created_at/i
          recommendations << "Consider adding index on appointments(created_at) - used #{count} times"
        end
      end

      # Recommend composite indexes for common query patterns
      if @@query_patterns.any? { |p, _| p =~ /doctor_id.*start_time/i }
        recommendations << "Composite index on (doctor_id, start_time) is already in use - good!"
      end

      recommendations.uniq
    end

    # Export statistics for external analysis
    #
    # @return [Hash] Exportable statistics data
    def export_stats
      {
        timestamp: Time.current,
        stats: stats,
        query_patterns: query_patterns.take(10),
        index_usage: index_usage_report,
        recommendations: index_recommendations,
        slow_query_threshold: @@slow_query_threshold
      }
    end

    # Reset all statistics
    def reset_stats
      @@stats = {
        total_queries: 0,
        queries_with_index: 0,
        queries_without_index: 0,
        slow_queries: 0,
        sequential_scans: 0,
        total_duration: 0.0
      }
      @@query_patterns.clear
      @@index_usage.clear
    end

    private

    # Process a query event
    def process_query(event)
      sql = event.payload[:sql]
      duration = event.duration

      # Skip schema queries and non-SELECT queries for index checking
      return if sql.include?('sqlite_master') || sql.include?('SCHEMA')
      return if sql =~ /^(BEGIN|COMMIT|SAVEPOINT|RELEASE)/

      # Track total queries
      @@stats[:total_queries] += 1
      @@stats[:total_duration] += duration

      # Check if query is slow
      if duration > @@slow_query_threshold
        @@stats[:slow_queries] += 1
        Rails.logger.warn "Slow Query (#{duration.round(2)}ms): #{sql}" if Rails.env.development?
      end

      # Track index usage for SELECT queries
      if sql =~ /SELECT/i
        if uses_index?(event.payload)
          @@stats[:queries_with_index] += 1
          track_index_usage(sql)
        else
          @@stats[:queries_without_index] += 1
          @@stats[:sequential_scans] += 1
          Rails.logger.warn "Query without index: #{sql}" if Rails.env.development? && duration > 10
        end

        # Track query pattern
        pattern = normalize_query_pattern(sql)
        @@query_patterns[pattern] += 1
      end
    end

    # Normalize SQL query to a pattern for tracking
    def normalize_query_pattern(sql)
      # Remove specific values to create a pattern
      pattern = sql.gsub(/\d+/, '?')
      pattern = pattern.gsub(/'[^']*'/, '?')
      pattern = pattern.gsub(/"[^"]*"/, '?')

      # Keep only the essential structure
      pattern = pattern.split.take(10).join(' ')
      pattern
    end

    # Track which index was used
    def track_index_usage(sql)
      # Extract table and column references to infer index usage
      if sql =~ /WHERE.*doctor_id/i
        @@index_usage['index_appointments_on_doctor_id'] += 1
      end

      if sql =~ /WHERE.*patient_id/i
        @@index_usage['index_appointments_on_patient_id'] += 1
      end

      if sql =~ /WHERE.*start_time/i || sql =~ /ORDER BY.*start_time/i
        @@index_usage['index_appointments_on_start_time'] += 1
      end

      if sql =~ /WHERE.*doctor_id.*start_time/i
        @@index_usage['index_appointments_on_doctor_id_and_start_time'] += 1
      end
    end

    # Get all available indexes from the database
    def get_all_indexes
      # For SQLite
      indexes = []

      if defined?(ActiveRecord::Base)
        connection = ActiveRecord::Base.connection

        # Get indexes for appointments table
        if connection.respond_to?(:indexes)
          connection.indexes('appointments').each do |index|
            indexes << index.name
          end
        end
      end

      indexes
    end
  end
end
