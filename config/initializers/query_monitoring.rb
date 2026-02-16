# frozen_string_literal: true

# Query Monitoring Initializer
# Automatically monitors database queries in development environment
# to help identify performance issues and missing indexes.
#
# Features:
# - Logs slow queries (>100ms by default)
# - Warns about queries not using indexes
# - Tracks query patterns
# - Provides index usage statistics
#
# To view statistics in development console:
#   QueryMonitor.stats
#   QueryMonitor.index_hit_rate
#   QueryMonitor.index_recommendations
#
# To export data:
#   QueryMonitor.export_stats

if Rails.env.development?
  Rails.application.config.after_initialize do
    # Enable query monitoring in development
    QueryMonitor.enable_logging

    # Set slow query threshold (in milliseconds)
    QueryMonitor.slow_query_threshold = 100.0

    Rails.logger.info "✓ Query Monitoring enabled (slow query threshold: #{QueryMonitor.slow_query_threshold}ms)"

    # Optional: Print statistics on shutdown
    at_exit do
      if QueryMonitor.stats[:total_queries] > 0
        puts "\n" + "="*80
        puts "Query Monitoring Statistics"
        puts "="*80

        stats = QueryMonitor.stats
        puts "Total Queries: #{stats[:total_queries]}"
        puts "Queries with Index: #{stats[:queries_with_index]}"
        puts "Queries without Index: #{stats[:queries_without_index]}"
        puts "Slow Queries: #{stats[:slow_queries]}"
        puts "Sequential Scans: #{stats[:sequential_scans]}"
        puts "Average Duration: #{stats[:average_duration]}ms"
        puts "Index Hit Rate: #{QueryMonitor.index_hit_rate}%"

        recommendations = QueryMonitor.index_recommendations
        if recommendations.any?
          puts "\nIndex Recommendations:"
          recommendations.each { |rec| puts "  - #{rec}" }
        end

        puts "="*80 + "\n"
      end
    end
  end
end

# In test environment, monitoring is controlled manually in tests
# In production, monitoring should be done via APM tools like New Relic, DataDog, etc.
# For production monitoring, consider:
# - Using database-specific EXPLAIN ANALYZE
# - Setting up query performance tracking in your APM
# - Enabling slow query logs in your database
# - Using tools like pg_stat_statements (PostgreSQL)
