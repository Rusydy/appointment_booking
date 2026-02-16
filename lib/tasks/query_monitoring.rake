# frozen_string_literal: true

namespace :query_monitor do
  desc "Display query monitoring statistics"
  task stats: :environment do
    puts "\n" + "="*80
    puts "Query Monitoring Statistics"
    puts "="*80

    stats = QueryMonitor.stats

    if stats[:total_queries] == 0
      puts "\nNo queries tracked yet. Enable monitoring with:"
      puts "  QueryMonitor.enable_logging"
      puts "\nThen run your queries and check stats again."
    else
      puts "\nQuery Performance:"
      puts "  Total Queries: #{stats[:total_queries]}"
      puts "  Average Duration: #{stats[:average_duration]}ms"
      puts "  Slow Queries (>#{QueryMonitor.slow_query_threshold}ms): #{stats[:slow_queries]}"

      puts "\nIndex Usage:"
      puts "  Queries with Index: #{stats[:queries_with_index]} (#{QueryMonitor.index_hit_rate}%)"
      puts "  Queries without Index: #{stats[:queries_without_index]}"
      puts "  Sequential Scans: #{stats[:sequential_scans]}"

      usage_report = QueryMonitor.index_usage_report
      if usage_report[:used_indexes].any?
        puts "\nUsed Indexes:"
        usage_report[:used_indexes].each do |index|
          count = usage_report[:usage_counts][index] || 0
          puts "  ✓ #{index} (used #{count} times)"
        end
      end

      if usage_report[:unused_indexes].any?
        puts "\nPotentially Unused Indexes:"
        usage_report[:unused_indexes].each do |index|
          puts "  ⚠ #{index}"
        end
      end
    end

    puts "="*80 + "\n"
  end

  desc "Display index usage recommendations"
  task recommendations: :environment do
    puts "\n" + "="*80
    puts "Index Recommendations"
    puts "="*80

    recommendations = QueryMonitor.index_recommendations

    if recommendations.empty?
      puts "\nNo recommendations available."
      puts "Run some queries first with monitoring enabled:"
      puts "  QueryMonitor.enable_logging"
    else
      puts "\nBased on query patterns, consider these optimizations:\n\n"
      recommendations.each_with_index do |rec, i|
        puts "#{i + 1}. #{rec}"
      end
    end

    puts "\n" + "="*80 + "\n"
  end

  desc "Display query patterns"
  task patterns: :environment do
    puts "\n" + "="*80
    puts "Query Patterns (Top 10)"
    puts "="*80

    patterns = QueryMonitor.query_patterns.take(10)

    if patterns.empty?
      puts "\nNo query patterns tracked yet."
    else
      puts "\n"
      patterns.each_with_index do |(pattern, count), i|
        puts "#{i + 1}. [#{count}x] #{pattern}"
      end
    end

    puts "\n" + "="*80 + "\n"
  end

  desc "Export monitoring data to JSON file"
  task export: :environment do
    filename = "query_monitoring_#{Time.current.strftime('%Y%m%d_%H%M%S')}.json"
    filepath = Rails.root.join('tmp', filename)

    export_data = QueryMonitor.export_stats

    File.write(filepath, JSON.pretty_generate(export_data))

    puts "\n✓ Exported query monitoring data to: #{filepath}"
    puts "  Total queries tracked: #{export_data[:stats][:total_queries]}"
    puts "  Index hit rate: #{QueryMonitor.index_hit_rate}%\n\n"
  end

  desc "Reset query monitoring statistics"
  task reset: :environment do
    QueryMonitor.reset_stats
    puts "\n✓ Query monitoring statistics reset.\n\n"
  end

  desc "Enable query monitoring"
  task enable: :environment do
    QueryMonitor.enable_logging
    puts "\n✓ Query monitoring enabled."
    puts "  Slow query threshold: #{QueryMonitor.slow_query_threshold}ms"
    puts "\nTo view stats, run:"
    puts "  rails query_monitor:stats\n\n"
  end

  desc "Disable query monitoring"
  task disable: :environment do
    QueryMonitor.disable_logging
    puts "\n✓ Query monitoring disabled.\n\n"
  end

  desc "Run a comprehensive index usage report"
  task report: :environment do
    puts "\n" + "="*80
    puts "Comprehensive Query Monitoring Report"
    puts "Generated: #{Time.current.strftime('%Y-%m-%d %H:%M:%S')}"
    puts "="*80

    # Enable monitoring if not already enabled
    was_enabled = QueryMonitor.stats[:total_queries] > 0
    QueryMonitor.enable_logging unless was_enabled

    unless was_enabled
      puts "\nGenerating fresh data by running sample queries..."

      # Run sample queries to generate data
      Appointment.all.to_a
      Appointment.where(doctor_id: 1).to_a
      Appointment.where(patient_id: 1).to_a
      Appointment.where("start_time > ?", Time.current).to_a
      Appointment.includes(:doctor, :patient).limit(10).to_a
    end

    # Display comprehensive report
    stats = QueryMonitor.stats

    puts "\n1. QUERY PERFORMANCE"
    puts "-"*80
    puts "Total Queries: #{stats[:total_queries]}"
    puts "Average Duration: #{stats[:average_duration]}ms"
    puts "Slow Queries: #{stats[:slow_queries]}"

    puts "\n2. INDEX USAGE"
    puts "-"*80
    puts "Index Hit Rate: #{QueryMonitor.index_hit_rate}%"
    puts "Queries with Index: #{stats[:queries_with_index]}"
    puts "Queries without Index: #{stats[:queries_without_index]}"
    puts "Sequential Scans: #{stats[:sequential_scans]}"

    usage_report = QueryMonitor.index_usage_report

    puts "\n3. INDEX INVENTORY"
    puts "-"*80
    if usage_report[:used_indexes].any?
      puts "Used Indexes (#{usage_report[:used_indexes].count}):"
      usage_report[:used_indexes].each do |index|
        count = usage_report[:usage_counts][index] || 0
        puts "  ✓ #{index} (#{count} queries)"
      end
    end

    if usage_report[:unused_indexes].any?
      puts "\nUnused Indexes (#{usage_report[:unused_indexes].count}):"
      usage_report[:unused_indexes].each do |index|
        puts "  ⚠ #{index} - Consider removing if truly unused"
      end
    end

    puts "\n4. QUERY PATTERNS"
    puts "-"*80
    patterns = QueryMonitor.query_patterns.take(5)
    if patterns.any?
      patterns.each_with_index do |(pattern, count), i|
        puts "#{i + 1}. [#{count}x] #{pattern}"
      end
    else
      puts "No patterns tracked yet."
    end

    puts "\n5. RECOMMENDATIONS"
    puts "-"*80
    recommendations = QueryMonitor.index_recommendations
    if recommendations.any?
      recommendations.each_with_index do |rec, i|
        puts "#{i + 1}. #{rec}"
      end
    else
      puts "No specific recommendations at this time."
      puts "Current indexes appear to be well-utilized."
    end

    puts "\n6. EXPORT OPTIONS"
    puts "-"*80
    puts "To export this data to JSON:"
    puts "  rails query_monitor:export"

    puts "\n" + "="*80 + "\n"
  end
end
